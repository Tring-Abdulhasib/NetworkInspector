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

/// The Wi-Fi password lives in the Keychain, not in preferences.
public enum WiFiPasswordStore {
    private static let service = "NetworkInspector.WiFiPassword"

    public static func load(ssid: String) -> String {
        var result: CFTypeRef?
        let query: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: ssid,
            kSecReturnData: true,
            kSecMatchLimit: kSecMatchLimitOne
        ]
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return "" }
        return String(decoding: data, as: UTF8.self)
    }

    public static func save(_ password: String, ssid: String) {
        guard !ssid.isEmpty else { return }
        let query: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: ssid
        ]
        SecItemDelete(query as CFDictionary)
        guard !password.isEmpty else { return }
        var attributes = query
        attributes[kSecValueData] = Data(password.utf8)
        SecItemAdd(attributes as CFDictionary, nil)
    }
}
