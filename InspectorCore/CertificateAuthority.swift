import Crypto
import Foundation
import NIOSSL
import SwiftASN1
import X509

/// The local root certificate authority.
///
/// Created once on first launch and stored in Application Support, so every device that trusted it keeps
/// working across launches. It signs a short-lived certificate for each host the proxy decrypts.
public final class CertificateAuthority: @unchecked Sendable {

    public static let commonName = "Pigeon Root CA"

    public let certificate: Certificate
    private let privateKey: P256.Signing.PrivateKey

    /// One key is shared by every host certificate: generating a key per host would slow down each new connection.
    private let leafKey = P256.Signing.PrivateKey()
    private let leafNIOKey: NIOSSLPrivateKey

    private let lock = NSLock()
    private var contextCache: [String: NIOSSLContext] = [:]

    /// The certificate in PEM form, as written to `certificateURL`.
    public let pem: String
    /// The certificate in DER form, as embedded in a configuration profile.
    public let der: [UInt8]
    /// Where the PEM file lives on disk (used by `simctl` and `security`).
    public let certificateURL: URL
    /// The private key's PEM file, readable only by this user. Used to sign profiles for `devicectl`.
    public let keyURL: URL

    /// Loads the authority from `directory`, creating it there if it does not exist yet.
    public init(directory: URL) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let keyURL = directory.appendingPathComponent("ca-key.pem")
        let certURL = directory.appendingPathComponent("ca-cert.pem")

        if let keyPEM = try? String(contentsOf: keyURL, encoding: .utf8),
           let certPEM = try? String(contentsOf: certURL, encoding: .utf8) {
            privateKey = try P256.Signing.PrivateKey(pemRepresentation: keyPEM)
            certificate = try Certificate(pemEncoded: certPEM)
        } else {
            let key = P256.Signing.PrivateKey()
            let cert = try Self.makeRootCertificate(key: key)
            try key.pemRepresentation.write(to: keyURL, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: keyURL.path)
            try cert.serializeAsPEM().pemString.write(to: certURL, atomically: true, encoding: .utf8)
            privateKey = key
            certificate = cert
        }

        pem = try certificate.serializeAsPEM().pemString
        var serializer = DER.Serializer()
        try serializer.serialize(certificate)
        der = serializer.serializedBytes
        certificateURL = certURL
        self.keyURL = keyURL
        leafNIOKey = try NIOSSLPrivateKey(bytes: Array(leafKey.pemRepresentation.utf8), format: .pem)
    }

    /// A TLS server context presenting a certificate for `host`, signed by this authority. Cached per host.
    public func serverContext(for host: String) throws -> NIOSSLContext {
        let host = host.lowercased()
        lock.lock()
        defer { lock.unlock() }
        if let cached = contextCache[host] { return cached }

        let leaf = try makeLeafCertificate(host: host)
        var serializer = DER.Serializer()
        try serializer.serialize(leaf)
        let nioLeaf = try NIOSSLCertificate(bytes: serializer.serializedBytes, format: .der)

        var configuration = TLSConfiguration.makeServerConfiguration(
            certificateChain: [.certificate(nioLeaf)],
            privateKey: .privateKey(leafNIOKey)
        )
        // HTTP/1.1 only for now: clients fall back to it, and it keeps the proxy simple.
        configuration.applicationProtocols = ["http/1.1"]
        let context = try NIOSSLContext(configuration: configuration)
        contextCache[host] = context
        return context
    }

    // MARK: - Certificate building

    private static func makeRootCertificate(key: P256.Signing.PrivateKey) throws -> Certificate {
        let host = Host.current().localizedName ?? "Mac"
        let name = try DistinguishedName {
            CommonName("\(commonName) (\(host))")
            OrganizationName("Pigeon")
        }
        let publicKey = Certificate.PublicKey(key.publicKey)
        let now = Date()
        return try Certificate(
            version: .v3,
            serialNumber: Certificate.SerialNumber(),
            publicKey: publicKey,
            notValidBefore: now.addingTimeInterval(-86_400),
            notValidAfter: now.addingTimeInterval(10 * 365 * 86_400),
            issuer: name,
            subject: name,
            signatureAlgorithm: .ecdsaWithSHA256,
            extensions: try Certificate.Extensions {
                Critical(BasicConstraints.isCertificateAuthority(maxPathLength: 0))
                Critical(KeyUsage(keyCertSign: true, cRLSign: true))
                SubjectKeyIdentifier(hash: publicKey)
            },
            issuerPrivateKey: Certificate.PrivateKey(key)
        )
    }

    private func makeLeafCertificate(host: String) throws -> Certificate {
        let subject = try DistinguishedName {
            CommonName(host)
            OrganizationName("Pigeon")
        }
        let altName: GeneralName
        if let ipBytes = Self.ipAddressBytes(host) {
            altName = .ipAddress(ASN1OctetString(contentBytes: ipBytes[...]))
        } else {
            altName = .dnsName(host)
        }
        let issuerKeyID = SubjectKeyIdentifier(hash: certificate.publicKey).keyIdentifier
        let now = Date()
        return try Certificate(
            version: .v3,
            serialNumber: Certificate.SerialNumber(),
            publicKey: Certificate.PublicKey(leafKey.publicKey),
            notValidBefore: now.addingTimeInterval(-86_400),
            // Apple rejects TLS server certificates valid for more than 825 days, even from a user-trusted root.
            notValidAfter: now.addingTimeInterval(365 * 86_400),
            issuer: certificate.subject,
            subject: subject,
            signatureAlgorithm: .ecdsaWithSHA256,
            extensions: try Certificate.Extensions {
                Critical(BasicConstraints.notCertificateAuthority)
                Critical(KeyUsage(digitalSignature: true))
                try ExtendedKeyUsage([.serverAuth])
                SubjectAlternativeNames([altName])
                AuthorityKeyIdentifier(keyIdentifier: issuerKeyID)
            },
            issuerPrivateKey: Certificate.PrivateKey(privateKey)
        )
    }

    /// The raw bytes of `host` if it is an IPv4 or IPv6 literal, otherwise nil.
    static func ipAddressBytes(_ host: String) -> [UInt8]? {
        let trimmed = host.trimmingCharacters(in: CharacterSet(charactersIn: "[]"))
        var v4 = in_addr()
        if inet_pton(AF_INET, trimmed, &v4) == 1 {
            return withUnsafeBytes(of: &v4) { Array($0) }
        }
        var v6 = in6_addr()
        if inet_pton(AF_INET6, trimmed, &v6) == 1 {
            return withUnsafeBytes(of: &v6) { Array($0) }
        }
        return nil
    }
}
