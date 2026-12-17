import Foundation
import Security

/// Trusting the root certificate on this Mac, and storing the Wi-Fi password.
public enum MacTrust {

    /// True if this Mac already trusts the certificate for TLS.
    public static func isTrusted(certificateDER: [UInt8]) -> Bool {
        guard let certificate = SecCertificateCreateWithData(nil, Data(certificateDER) as CFData) else { return false }
        var trust: SecTrust?
        guard SecTrustCreateWithCertificates(certificate, SecPolicyCreateSSL(true, nil), &trust) == errSecSuccess,
              let trust else { return false }
        return SecTrustEvaluateWithError(trust, nil)
    }

    /// Adds the certificate to the login keychain and marks it trusted. macOS asks for the user's password.
    /// Blocking while the prompt is up: call it off the main thread.
    public static func trust(certificateDER: [UInt8]) throws {
        guard let certificate = SecCertificateCreateWithData(nil, Data(certificateDER) as CFData) else {
            throw NSError(domain: NSOSStatusErrorDomain, code: Int(errSecParam))
        }
        let addStatus = SecItemAdd([kSecClass: kSecClassCertificate, kSecValueRef: certificate] as CFDictionary, nil)
        guard addStatus == errSecSuccess || addStatus == errSecDuplicateItem else {
            throw NSError(domain: NSOSStatusErrorDomain, code: Int(addStatus))
        }
        // nil settings mean "always trust" for every policy.
        let trustStatus = SecTrustSettingsSetTrustSettings(certificate, .user, nil)
        guard trustStatus == errSecSuccess else {
            throw NSError(domain: NSOSStatusErrorDomain, code: Int(trustStatus),
                          userInfo: [NSLocalizedDescriptionKey: SecCopyErrorMessageString(trustStatus, nil) as String? ?? "Trust was not granted."])
        }
    }
}

/// Wi-Fi passwords, one per network name, in a file only this user can read (`wifi-passwords.json` in
/// Pigeon's Application Support folder, next to the certificate's private key).
///
/// Not the Keychain: Pigeon is signed ad hoc, so every build, and every version a teammate installs, looks
/// like a different app to the Keychain, and macOS asked for the user's password at each launch to let it
/// read its own item. The password also goes into the profile that devices download over the local network,
/// so the Keychain protected little.
public struct WiFiPasswordStore: Sendable {
    public let fileURL: URL
    private let migrateFromKeychain: Bool
    private static let legacyService = "NetworkInspector.WiFiPassword"

    /// With `migrateFromKeychain`, the first load reads a password an older Pigeon kept in the Keychain:
    /// macOS asks for the user's password that one time, then never again.
    public init(directory: URL, migrateFromKeychain: Bool = true) {
        fileURL = directory.appendingPathComponent("wifi-passwords.json")
        self.migrateFromKeychain = migrateFromKeychain
    }

    public func load(ssid: String) -> String {
        guard !ssid.isEmpty else { return "" }
        if let saved = read() { return saved[ssid] ?? "" }
        // No file yet: this is the first launch of a Pigeon that keeps the password in a file.
        let migrated = migrateFromKeychain ? Self.legacyKeychainPassword(ssid: ssid) : ""
        write(migrated.isEmpty ? [:] : [ssid: migrated])
        return migrated
    }

    public func save(_ password: String, ssid: String) {
        guard !ssid.isEmpty else { return }
        var saved = read() ?? [:]
        guard saved[ssid] != (password.isEmpty ? nil : password) else { return }
        saved[ssid] = password.isEmpty ? nil : password
        write(saved)
    }

    private func read() -> [String: String]? {
        guard let data = try? Data(contentsOf: fileURL) else { return nil }
        return (try? JSONDecoder().decode([String: String].self, from: data)) ?? [:]
    }

    private func write(_ passwords: [String: String]) {
        guard let data = try? JSONEncoder().encode(passwords) else { return }
        try? FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: fileURL, options: .atomic)
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: fileURL.path)
    }

    private static func legacyKeychainPassword(ssid: String) -> String {
        var result: CFTypeRef?
        let query: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: legacyService,
            kSecAttrAccount: ssid,
            kSecReturnData: true,
            kSecMatchLimit: kSecMatchLimitOne
        ]
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return "" }
        return String(decoding: data, as: UTF8.self)
    }
}
