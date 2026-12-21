import CryptoKit
import Foundation
import Security

/// A JSON Web Token (a signed JWS in compact form) taken apart, as on jwt.io: the header and payload
/// decoded, each claim explained, the time limits checked, and the signature checked against a key.
public struct JWT: Sendable, Equatable {
    public enum Part: String, Sendable, CaseIterable {
        case header, payload, signature
    }

    public enum DecodeError: Error, Equatable, Sendable, LocalizedError {
        case empty
        case wrongPartCount(Int)
        /// Five parts: a JWE. Its payload is encrypted, so it can't be read without the key.
        case encrypted
        case badBase64(Part)
        case badJSON(Part)

        public var errorDescription: String? {
            switch self {
            case .empty: "Paste a token to decode it."
            case .wrongPartCount(let count):
                "A JWT has three parts separated by dots (header.payload.signature); this has \(count)."
            case .encrypted: "This is an encrypted token (JWE): its payload can't be read without the key."
            case .badBase64(let part): "The \(part.rawValue) is not valid base64url."
            case .badJSON(let part): "The \(part.rawValue) is not a JSON object."
            }
        }
    }

    /// The token as decoded: spaces, a `Bearer ` prefix and surrounding quotes removed.
    public let token: String
    public let headerSegment: String
    public let payloadSegment: String
    public let signatureSegment: String
    public let headerData: Data
    public let payloadData: Data
    public let signature: Data
    /// Header parameters, in the order of the token.
    public let headerFields: [Claim]
    /// Payload claims, in the order of the token. Empty when the payload is not a JSON object.
    public let claims: [Claim]
    public let algorithm: String?
    public let type: String?
    public let keyID: String?

    /// The header, pretty-printed.
    public var headerJSON: String { Self.pretty(headerData) }
    /// The payload, pretty-printed, or as text when it is not JSON.
    public var payloadJSON: String { Self.pretty(payloadData) }

    public static func decode(_ input: String) throws(DecodeError) -> JWT {
        let token = normalize(input)
        guard !token.isEmpty else { throw .empty }
        let parts = token.split(separator: ".", omittingEmptySubsequences: false).map(String.init)
        if parts.count == 5 { throw .encrypted }
        guard parts.count == 3 else { throw .wrongPartCount(parts.count) }

        guard let headerData = Base64URL.decode(parts[0]) else { throw .badBase64(.header) }
        guard let header = (try? JSONSerialization.jsonObject(with: headerData)) as? [String: Any] else {
            throw .badJSON(.header)
        }
        guard let payloadData = Base64URL.decode(parts[1]) else { throw .badBase64(.payload) }
        guard let signature = Base64URL.decode(parts[2]) else { throw .badBase64(.signature) }

        // An unsecured or detached-payload JWS may carry anything; a JWT's payload is a JSON object.
        let payload = (try? JSONSerialization.jsonObject(with: payloadData)) as? [String: Any]
        if payload == nil, (header["cty"] as? String)?.uppercased() != "JWT", header["b64"] == nil {
            throw .badJSON(.payload)
        }

        return JWT(
            token: token, headerSegment: parts[0], payloadSegment: parts[1], signatureSegment: parts[2],
            headerData: headerData, payloadData: payloadData, signature: signature,
            headerFields: Claim.fields(of: header, order: keyOrder(headerData), names: Claim.headerNames),
            claims: payload.map { Claim.fields(of: $0, order: keyOrder(payloadData), names: Claim.claimNames) } ?? [],
            algorithm: header["alg"] as? String, type: header["typ"] as? String, keyID: header["kid"] as? String)
    }

    /// Strips what usually comes with a copied token: spaces and line breaks, `Bearer `, quotes.
    public static func normalize(_ input: String) -> String {
        var text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.lowercased().hasPrefix("bearer ") { text = String(text.dropFirst(7)) }
        text = text.trimmingCharacters(in: CharacterSet(charactersIn: "\"' \t\r\n"))
        return text.filter { !$0.isWhitespace }
    }

    // MARK: Claims

    /// One header parameter or payload claim, with its registered meaning.
    public struct Claim: Sendable, Equatable, Identifiable {
        public var id: String { name }
        public let name: String
        /// The value as JSON: `"text"`, `42`, `true`, `["a","b"]`.
        public let value: String
        /// The value when it is a plain string, for copying.
        public let stringValue: String?
        /// For time claims (`exp`, `iat`, `nbf`, `auth_time`…): the moment the number stands for.
        public let date: Date?
        /// What the name means, from the IANA JWT registry and OpenID Connect.
        public let meaning: String?

        static let timeClaims: Set<String> = ["exp", "nbf", "iat", "auth_time", "updated_at", "rat"]

        static func fields(of object: [String: Any], order: [String], names: [String: String]) -> [Claim] {
            let ordered = order.filter { object[$0] != nil } + object.keys.filter { !order.contains($0) }.sorted()
            var seen = Set<String>()
            return ordered.compactMap { name in
                guard seen.insert(name).inserted, let value = object[name] else { return nil }
                var date: Date?
                if timeClaims.contains(name), let number = value as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID() {
                    date = JWT.date(fromNumericDate: number.doubleValue)
                }
                return Claim(name: name, value: JWT.jsonFragment(value), stringValue: value as? String,
                             date: date, meaning: names[name])
            }
        }

        static let headerNames: [String: String] = [
            "alg": "Algorithm used to sign the token",
            "typ": "Type of token",
            "cty": "Content type of the payload",
            "kid": "Key ID: which key signed the token",
            "jku": "URL of the JSON Web Key Set holding the key",
            "jwk": "The public key, as a JSON Web Key",
            "x5u": "URL of the X.509 certificate chain",
            "x5c": "X.509 certificate chain",
            "x5t": "SHA-1 thumbprint of the X.509 certificate",
            "x5t#S256": "SHA-256 thumbprint of the X.509 certificate",
            "crit": "Extensions the reader must understand",
            "enc": "Encryption algorithm",
            "zip": "Compression algorithm",
            "b64": "Whether the payload is base64url-encoded",
        ]

        static let claimNames: [String: String] = [
            "iss": "Issuer: who created and signed the token",
            "sub": "Subject: whom the token is about",
            "aud": "Audience: who the token is meant for",
            "exp": "Expiration time: not accepted after this",
            "nbf": "Not before: not accepted before this",
            "iat": "Issued at: when the token was created",
            "jti": "JWT ID: a unique identifier for the token",
            "azp": "Authorized party: the client the token was issued to",
            "nonce": "Value that ties the token to a client session",
            "auth_time": "When the user authenticated",
            "at_hash": "Access token hash",
            "c_hash": "Authorization code hash",
            "acr": "Authentication context class",
            "amr": "Authentication methods used",
            "sid": "Session ID",
            "scope": "Scopes granted",
            "scp": "Scopes granted",
            "client_id": "Client the token was issued to",
            "cid": "Client the token was issued to",
            "uid": "User ID",
            "roles": "Roles of the subject",
            "groups": "Groups of the subject",
            "entitlements": "Entitlements of the subject",
            "name": "Full name",
            "given_name": "Given (first) name",
            "family_name": "Family (last) name",
            "middle_name": "Middle name",
            "nickname": "Casual name",
            "preferred_username": "Preferred username",
            "profile": "Profile page URL",
            "picture": "Profile picture URL",
            "website": "Web page or blog URL",
            "email": "Email address",
            "email_verified": "Whether the email address was verified",
            "gender": "Gender",
            "birthdate": "Birthday",
            "zoneinfo": "Time zone",
            "locale": "Locale",
            "phone_number": "Phone number",
            "phone_number_verified": "Whether the phone number was verified",
            "address": "Postal address",
            "updated_at": "When the user's information was last updated",
            "cnf": "Confirmation: the key the holder must prove",
            "tid": "Tenant ID",
            "oid": "Object ID of the user",
            "ver": "Token version",
            "act": "Actor: who acts on behalf of the subject",
            "may_act": "Who may act on behalf of the subject",
            "events": "Security events",
            "toe": "Time of event",
            "txn": "Transaction ID",
            "rat": "Requested at",
            "sip_from_tag": "SIP From tag",
            "orig": "Originating identity",
            "dest": "Destination identity",
            "mky": "Media key fingerprint",
        ]
    }

    public func claim(_ name: String) -> Claim? { claims.first { $0.name == name } }

    // MARK: Time limits

    public enum Validity: Equatable, Sendable {
        /// Has no `exp` or `nbf`.
        case noLimit
        /// Inside its window; `until` is the `exp`, if any.
        case valid(until: Date?)
        case expired(Date)
        case notYetValid(Date)
    }

    public func validity(at now: Date = Date()) -> Validity {
        let expiry = claim("exp")?.date
        let notBefore = claim("nbf")?.date
        if let expiry, now >= expiry { return .expired(expiry) }
        if let notBefore, now < notBefore { return .notYetValid(notBefore) }
        if expiry == nil, notBefore == nil { return .noLimit }
        return .valid(until: expiry)
    }

    /// Seconds since 1970 (RFC 7519's NumericDate). Some servers send milliseconds; those are recognised too.
    static func date(fromNumericDate value: Double) -> Date {
        Date(timeIntervalSince1970: value > 100_000_000_000 ? value / 1000 : value)
    }

    // MARK: Helpers

    static func pretty(_ data: Data) -> String {
        guard let object = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]),
              let pretty = try? JSONSerialization.data(withJSONObject: object,
                                                       options: [.prettyPrinted, .withoutEscapingSlashes, .fragmentsAllowed])
        else { return String(decoding: data, as: UTF8.self) }
        return Self.preservingOrder(data, fallback: String(decoding: pretty, as: UTF8.self))
    }

    /// JSONSerialization forgets key order; for a flat object, re-print it in the token's order so the
    /// decoded header reads `alg` then `typ`, as it was written.
    private static func preservingOrder(_ data: Data, fallback: String) -> String {
        guard let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return fallback }
        let order = keyOrder(data)
        guard Set(order) == Set(object.keys), order.count == object.count else { return fallback }
        let lines = order.map { key -> String in
            let value = jsonFragment(object[key]!, pretty: true).replacingOccurrences(of: "\n", with: "\n  ")
            return "  \(jsonFragment(key)): \(value)"
        }
        return lines.isEmpty ? "{}" : "{\n" + lines.joined(separator: ",\n") + "\n}"
    }

    static func jsonFragment(_ value: Any, pretty: Bool = false) -> String {
        var options: JSONSerialization.WritingOptions = [.fragmentsAllowed, .withoutEscapingSlashes, .sortedKeys]
        if pretty { options.insert(.prettyPrinted) }
        guard let data = try? JSONSerialization.data(withJSONObject: value, options: options) else {
            return String(describing: value)
        }
        return String(decoding: data, as: UTF8.self)
    }

    /// The top-level keys of a JSON object, in the order they appear.
    static func keyOrder(_ data: Data) -> [String] {
        let bytes = [UInt8](data)
        var keys: [String] = []
        var depth = 0
        var index = 0
        var expectingKey = false
        while index < bytes.count {
            let byte = bytes[index]
            switch byte {
            case UInt8(ascii: "{"), UInt8(ascii: "["):
                depth += 1
                expectingKey = byte == UInt8(ascii: "{") && depth == 1
            case UInt8(ascii: "}"), UInt8(ascii: "]"):
                depth -= 1
            case UInt8(ascii: ","):
                expectingKey = depth == 1
            case UInt8(ascii: "\""):
                var end = index + 1
                while end < bytes.count, bytes[end] != UInt8(ascii: "\"") {
                    end += bytes[end] == UInt8(ascii: "\\") ? 2 : 1
                }
                if expectingKey, depth == 1, end <= bytes.count {
                    let raw = Data(bytes[index...min(end, bytes.count - 1)])
                    if let key = try? JSONSerialization.jsonObject(with: raw, options: [.fragmentsAllowed]) as? String {
                        keys.append(key)
                    }
                    expectingKey = false
                }
                index = end
            default:
                break
            }
            index += 1
        }
        return keys
    }
}

// MARK: - Base64url

public enum Base64URL {
    public static func decode(_ text: String) -> Data? {
        guard text.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" || $0 == "=") })
        else { return nil }
        var base64 = text.replacingOccurrences(of: "=", with: "")
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        guard base64.count % 4 != 1 else { return nil }
        base64 += String(repeating: "=", count: (4 - base64.count % 4) % 4)
        return Data(base64Encoded: base64)
    }

    public static func encode(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}

// MARK: - Signature

extension JWT {
    public enum Verification: Equatable, Sendable {
        case verified
        case invalid
        /// `alg` is `none`: there is no signature to check.
        case unsigned
        /// No secret or key entered yet.
        case needsKey
        case unsupported(String)
        case keyError(String)
    }

    /// The algorithm family, which decides what kind of key checks the signature.
    public enum KeyKind: Sendable, Equatable {
        case secret, rsa, ec, eddsa, none, unknown
    }

    public var keyKind: KeyKind {
        switch algorithm?.uppercased() {
        case "HS256", "HS384", "HS512": .secret
        case "RS256", "RS384", "RS512", "PS256", "PS384", "PS512": .rsa
        case "ES256", "ES384", "ES512", "ES256K": .ec
        case "EDDSA", "ED25519": .eddsa
        case "NONE": .none
        default: .unknown
        }
    }

    private var signingInput: Data { Data("\(headerSegment).\(payloadSegment)".utf8) }

    /// Checks an HMAC (`HS256`, `HS384`, `HS512`) signature with the shared secret.
    public func verify(secret: Data) -> Verification {
        guard keyKind == .secret else { return verify(publicKey: "") }
        guard !secret.isEmpty else { return .needsKey }
        let key = SymmetricKey(data: secret)
        let input = signingInput
        let valid = switch algorithm?.uppercased() {
        case "HS384": HMAC<SHA384>.isValidAuthenticationCode(signature, authenticating: input, using: key)
        case "HS512": HMAC<SHA512>.isValidAuthenticationCode(signature, authenticating: input, using: key)
        default: HMAC<SHA256>.isValidAuthenticationCode(signature, authenticating: input, using: key)
        }
        return valid ? .verified : .invalid
    }

    /// Checks an RSA, ECDSA or EdDSA signature with a public key: PEM (`PUBLIC KEY`, `RSA PUBLIC KEY` or
    /// `CERTIFICATE`), a JWK, or a JWK Set (the key whose `kid` matches the token's is used).
    public func verify(publicKey text: String) -> Verification {
        switch keyKind {
        case .none: return signature.isEmpty ? .unsigned : .invalid
        case .unknown: return .unsupported("Pigeon can't check \(algorithm.map { "“\($0)”" } ?? "this") signature.")
        case .secret: return .keyError("This token is signed with a shared secret, not a public key.")
        case .rsa, .ec, .eddsa: break
        }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return .needsKey }
        do {
            let key = try PublicKey.parse(trimmed, keyID: keyID)
            return try key.verify(signature, for: signingInput, algorithm: algorithm?.uppercased() ?? "") ? .verified : .invalid
        } catch {
            return .keyError(error.message)
        }
    }
}

struct KeyParseError: Error {
    let message: String
    init(_ message: String) { self.message = message }
}

/// A public key read from PEM, a certificate or a JWK.
enum PublicKey {
    /// PKCS#1 `RSAPublicKey` KeyDER.
    case rsa(Data)
    /// Uncompressed point (`04 ‖ x ‖ y`), with the curve's coordinate size.
    case ec(Data)
    case ed25519(Data)

    static func parse(_ text: String, keyID: String?) throws(KeyParseError) -> PublicKey {
        if text.hasPrefix("{") { return try fromJWK(text, keyID: keyID) }
        guard let (label, der) = KeyPEM.decode(text) else {
            throw KeyParseError("Paste a PEM public key (-----BEGIN PUBLIC KEY-----), a certificate or a JWK.")
        }
        switch label {
        case "PUBLIC KEY": return try fromSPKI(der)
        case "RSA PUBLIC KEY": return .rsa(der)
        case "CERTIFICATE": return try fromCertificate(der)
        case let label where label.contains("PRIVATE KEY"):
            throw KeyParseError("That is a private key. Paste the public key instead: it is all that is needed to check a signature.")
        default: throw KeyParseError("Unexpected PEM block “\(label)”.")
        }
    }

    // OIDs, DER-encoded without tag and length.
    private static let rsaOID: [UInt8] = [0x2A, 0x86, 0x48, 0x86, 0xF7, 0x0D, 0x01, 0x01, 0x01]
    private static let ecOID: [UInt8] = [0x2A, 0x86, 0x48, 0xCE, 0x3D, 0x02, 0x01]
    private static let ed25519OID: [UInt8] = [0x2B, 0x65, 0x70]

    /// `SubjectPublicKeyInfo ::= SEQUENCE { algorithm SEQUENCE { OID, params }, subjectPublicKey BIT STRING }`
    static func fromSPKI(_ der: Data) throws(KeyParseError) -> PublicKey {
        let bytes = [UInt8](der)
        guard let outer = KeyDER.element(bytes, at: 0), outer.tag == 0x30,
              let algorithm = KeyDER.element(bytes, at: outer.content.lowerBound), algorithm.tag == 0x30,
              let oid = KeyDER.element(bytes, at: algorithm.content.lowerBound), oid.tag == 0x06,
              let bits = KeyDER.element(bytes, at: algorithm.end), bits.tag == 0x03, bits.content.count > 1
        else { throw KeyParseError("The public key could not be read.") }
        let key = Data(bytes[(bits.content.lowerBound + 1)..<bits.content.upperBound])
        switch Array(bytes[oid.content]) {
        case rsaOID: return .rsa(key)
        case ecOID: return .ec(key)
        case ed25519OID: return .ed25519(key)
        default: throw KeyParseError("This kind of public key is not supported.")
        }
    }

    static func fromCertificate(_ der: Data) throws(KeyParseError) -> PublicKey {
        guard let certificate = SecCertificateCreateWithData(nil, der as CFData),
              let key = SecCertificateCopyKey(certificate),
              let attributes = SecKeyCopyAttributes(key) as? [CFString: Any],
              let external = SecKeyCopyExternalRepresentation(key, nil) as Data?
        else { throw KeyParseError("The certificate could not be read.") }
        let type = attributes[kSecAttrKeyType] as? String
        if type == (kSecAttrKeyTypeRSA as String) { return .rsa(external) }
        if type == (kSecAttrKeyTypeECSECPrimeRandom as String) { return .ec(external) }
        throw KeyParseError("The certificate's key type is not supported.")
    }

    static func fromJWK(_ text: String, keyID: String?) throws(KeyParseError) -> PublicKey {
        guard let object = (try? JSONSerialization.jsonObject(with: Data(text.utf8))) as? [String: Any] else {
            throw KeyParseError("The JWK is not valid JSON.")
        }
        if let keys = object["keys"] as? [[String: Any]] {
            guard let match = keys.first(where: { keyID != nil && $0["kid"] as? String == keyID }) ?? (keys.count == 1 ? keys.first : nil)
            else {
                throw KeyParseError(keyID.map { "No key in the set has the token's kid “\($0)”." } ?? "The set has several keys and the token names none.")
            }
            return try jwk(match)
        }
        return try jwk(object)
    }

    private static func jwk(_ key: [String: Any]) throws(KeyParseError) -> PublicKey {
        func field(_ name: String) throws(KeyParseError) -> Data {
            guard let value = key[name] as? String, let data = Base64URL.decode(value) else {
                throw KeyParseError("The JWK has no valid “\(name)”.")
            }
            return data
        }
        switch key["kty"] as? String {
        case "RSA":
            return .rsa(KeyDER.sequence([KeyDER.unsignedInteger(try field("n")), KeyDER.unsignedInteger(try field("e"))]))
        case "EC":
            return .ec(Data([0x04]) + (try field("x")) + (try field("y")))
        case "OKP":
            guard key["crv"] as? String == "Ed25519" else { throw KeyParseError("Only the Ed25519 curve is supported.") }
            return .ed25519(try field("x"))
        default:
            throw KeyParseError("The JWK's key type (kty) is not supported.")
        }
    }

    func verify(_ signature: Data, for input: Data, algorithm: String) throws(KeyParseError) -> Bool {
        switch self {
        case .rsa(let pkcs1):
            let secAlgorithm: SecKeyAlgorithm
            switch algorithm {
            case "RS256": secAlgorithm = .rsaSignatureMessagePKCS1v15SHA256
            case "RS384": secAlgorithm = .rsaSignatureMessagePKCS1v15SHA384
            case "RS512": secAlgorithm = .rsaSignatureMessagePKCS1v15SHA512
            case "PS256": secAlgorithm = .rsaSignatureMessagePSSSHA256
            case "PS384": secAlgorithm = .rsaSignatureMessagePSSSHA384
            case "PS512": secAlgorithm = .rsaSignatureMessagePSSSHA512
            default: throw KeyParseError("An RSA key can't check a \(algorithm) signature.")
            }
            let attributes: [CFString: Any] = [kSecAttrKeyType: kSecAttrKeyTypeRSA, kSecAttrKeyClass: kSecAttrKeyClassPublic]
            guard let key = SecKeyCreateWithData(pkcs1 as CFData, attributes as CFDictionary, nil) else {
                throw KeyParseError("The RSA public key could not be read.")
            }
            return SecKeyVerifySignature(key, secAlgorithm, input as CFData, signature as CFData, nil)

        case .ec(let point):
            do {
                switch algorithm {
                case "ES256":
                    let key = try P256.Signing.PublicKey(x963Representation: point)
                    return key.isValidSignature(try P256.Signing.ECDSASignature(rawRepresentation: signature), for: input)
                case "ES384":
                    let key = try P384.Signing.PublicKey(x963Representation: point)
                    return key.isValidSignature(try P384.Signing.ECDSASignature(rawRepresentation: signature), for: input)
                case "ES512":
                    let key = try P521.Signing.PublicKey(x963Representation: point)
                    return key.isValidSignature(try P521.Signing.ECDSASignature(rawRepresentation: signature), for: input)
                case "ES256K": throw KeyParseError("The secp256k1 curve (ES256K) is not supported.")
                default: throw KeyParseError("An EC key can't check a \(algorithm) signature.")
                }
            } catch let error as KeyParseError {
                throw error
            } catch {
                // A key on another curve than the algorithm's, or a signature of the wrong length.
                return false
            }

        case .ed25519(let raw):
            guard algorithm == "EDDSA" || algorithm == "ED25519" else {
                throw KeyParseError("An Ed25519 key can't check a \(algorithm) signature.")
            }
            guard let key = try? Curve25519.Signing.PublicKey(rawRepresentation: raw) else {
                throw KeyParseError("The Ed25519 public key could not be read.")
            }
            return key.isValidSignature(signature, for: input)
        }
    }
}

enum KeyPEM {
    /// The first PEM block's label and DER bytes.
    static func decode(_ text: String) -> (label: String, der: Data)? {
        let lines = text.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespaces) }
        guard let begin = lines.firstIndex(where: { $0.hasPrefix("-----BEGIN ") && $0.hasSuffix("-----") }) else { return nil }
        let label = String(lines[begin].dropFirst(11).dropLast(5))
        guard let end = lines[begin...].firstIndex(of: "-----END \(label)-----") else { return nil }
        let body = lines[(begin + 1)..<end].filter { !$0.contains(":") }.joined()
        guard let der = Data(base64Encoded: body), !der.isEmpty else { return nil }
        return (label, der)
    }
}

/// Just enough DER to read a SubjectPublicKeyInfo and to write an RSA public key.
enum KeyDER {
    struct Element {
        let tag: UInt8
        let content: Range<Int>
        var end: Int { content.upperBound }
    }

    static func element(_ bytes: [UInt8], at offset: Int) -> Element? {
        guard offset + 1 < bytes.count else { return nil }
        let tag = bytes[offset]
        var index = offset + 1
        var length = Int(bytes[index])
        index += 1
        if length & 0x80 != 0 {
            let count = length & 0x7F
            guard count > 0, count <= 4, index + count <= bytes.count else { return nil }
            length = bytes[index..<(index + count)].reduce(0) { $0 << 8 | Int($1) }
            index += count
        }
        guard index + length <= bytes.count else { return nil }
        return Element(tag: tag, content: index..<(index + length))
    }

    static func length(_ count: Int) -> Data {
        if count < 0x80 { return Data([UInt8(count)]) }
        var bytes: [UInt8] = []
        var value = count
        while value > 0 {
            bytes.insert(UInt8(value & 0xFF), at: 0)
            value >>= 8
        }
        return Data([0x80 | UInt8(bytes.count)] + bytes)
    }

    static func unsignedInteger(_ magnitude: Data) -> Data {
        var bytes = Array(magnitude.drop { $0 == 0 })
        if bytes.isEmpty { bytes = [0] }
        if bytes[0] & 0x80 != 0 { bytes.insert(0, at: 0) }
        return Data([0x02]) + length(bytes.count) + Data(bytes)
    }

    static func sequence(_ items: [Data]) -> Data {
        let body = items.reduce(Data(), +)
        return Data([0x30]) + length(body.count) + body
    }
}

// MARK: - Finding tokens in traffic

public enum JWTScanner {
    /// Bodies are only searched this far, so a huge download can't slow the details down.
    public static let bodyLimit = 256 * 1024

    // Header and payload are JSON objects, so their base64url starts with `eyJ` (`{"`).
    nonisolated(unsafe) private static let pattern = try! NSRegularExpression(
        pattern: #"(?<![A-Za-z0-9_\-.])eyJ[A-Za-z0-9_\-]{4,}\.[A-Za-z0-9_\-]{4,}\.[A-Za-z0-9_\-]*(?![A-Za-z0-9_\-])"#)

    /// Every distinct JWT in the text, in order.
    public static func tokens(in text: String) -> [JWT] {
        var seen = Set<String>()
        return matches(in: text).compactMap { seen.insert($0.jwt.token).inserted ? $0.jwt : nil }
    }

    /// The first JWT in the text, for showing a Decode tag beside a header, field or value.
    public static func firstToken(in text: String) -> String? {
        matches(in: text, limit: 1).first?.jwt.token
    }

    /// Each JWT in the text with where it is, as UTF-16 offsets (`NSRange`), repeats included.
    public static func matches(in text: String, limit: Int = .max) -> [(range: NSRange, jwt: JWT)] {
        guard text.contains("eyJ") else { return [] }
        var found: [(range: NSRange, jwt: JWT)] = []
        let range = NSRange(text.startIndex..., in: text)
        pattern.enumerateMatches(in: text, range: range) { match, _, stop in
            guard let match, let swiftRange = Range(match.range, in: text),
                  let jwt = try? JWT.decode(String(text[swiftRange])) else { return }
            found.append((match.range, jwt))
            if found.count >= limit { stop.pointee = true }
        }
        return found
    }
}
