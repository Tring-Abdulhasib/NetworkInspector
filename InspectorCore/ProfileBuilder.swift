import Crypto
import Foundation

/// What goes into the device configuration profile.
public struct ProfileSettings: Codable, Equatable, Sendable {
    /// Include a Wi-Fi payload that joins `ssid` with the proxy already configured.
    /// Without it the profile only installs the certificate, and the proxy is set by hand.
    public var includeWiFi: Bool
    public var ssid: String
    public var password: String
    public var proxyHost: String
    public var proxyPort: Int

    public init(includeWiFi: Bool = true, ssid: String = "", password: String = "", proxyHost: String, proxyPort: Int) {
        self.includeWiFi = includeWiFi
        self.ssid = ssid
        self.password = password
        self.proxyHost = proxyHost
        self.proxyPort = proxyPort
    }

    /// The Wi-Fi payload needs a network name and its password. Apple TV cannot ask for a missing password
    /// while installing, so it rejects such a profile with "Can't Add Profile".
    public var canIncludeWiFi: Bool {
        includeWiFi && !ssid.trimmingCharacters(in: .whitespaces).isEmpty && !password.isEmpty
    }
}

/// Builds the same `.mobileconfig` Apple Configurator produces: the root certificate, plus a Wi-Fi network
/// whose proxy points at this Mac.
public enum ProfileBuilder {
    /// The profile's PayloadIdentifier. It never changes, so a newer profile replaces the old one and
    /// `devicectl device profile remove` can find it.
    public static let identifier = "com.networkinspector.profile"

    public static func build(certificateDER: [UInt8], settings: ProfileSettings) throws -> Data {
        // Identifiers come from the certificate, so reinstalling a newer profile replaces the old one
        // instead of piling up duplicates on the device.
        let seed = Array(SHA256.hash(data: certificateDER))
        let base = identifier

        var payloads: [[String: Any]] = [[
            "PayloadType": "com.apple.security.root",
            "PayloadVersion": 1,
            "PayloadIdentifier": "\(base).certificate",
            "PayloadUUID": stableUUID(seed, salt: 1),
            "PayloadDisplayName": CertificateAuthority.commonName,
            "PayloadDescription": "Adds a CA root certificate",
            "PayloadCertificateFileName": "PigeonRootCA.cer",
            "PayloadContent": Data(certificateDER)
        ]]

        if settings.canIncludeWiFi {
            // Same keys and values as a Wi-Fi payload made in Apple Configurator, the format known to install
            // on both iPhone and Apple TV.
            let wifi: [String: Any] = [
                "PayloadType": "com.apple.wifi.managed",
                "PayloadVersion": 1,
                "PayloadIdentifier": "\(base).wifi",
                "PayloadUUID": stableUUID(seed, salt: 2),
                "PayloadDisplayName": "Wi-Fi (\(settings.ssid)) via Pigeon",
                "PayloadDescription": "Configures Wi-Fi settings",
                "SSID_STR": settings.ssid,
                "HIDDEN_NETWORK": false,
                "AutoJoin": true,
                "IsHotspot": false,
                "CaptiveBypass": false,
                "DisableAssociationMACRandomization": false,
                // "WPA" covers WPA, WPA2 and WPA3 Personal networks.
                "EncryptionType": "WPA",
                "Password": settings.password,
                "ProxyType": "Manual",
                "ProxyServer": settings.proxyHost,
                "ProxyServerPort": settings.proxyPort
            ]
            payloads.append(wifi)
        }

        let description = settings.canIncludeWiFi
            ? "Installs the Pigeon certificate and joins \(settings.ssid) through the proxy at \(settings.proxyHost):\(settings.proxyPort)."
            : "Installs the Pigeon certificate. Set the Wi-Fi proxy to \(settings.proxyHost):\(settings.proxyPort) by hand."

        let profile: [String: Any] = [
            "PayloadType": "Configuration",
            "PayloadVersion": 1,
            "PayloadIdentifier": base,
            "PayloadUUID": stableUUID(seed, salt: 0),
            "PayloadDisplayName": "Pigeon",
            "PayloadDescription": description,
            "PayloadOrganization": "Pigeon",
            "PayloadRemovalDisallowed": false,
            "PayloadContent": payloads
        ]
        return try PropertyListSerialization.data(fromPropertyList: profile, format: .xml, options: 0)
    }

    /// The identifier, UUID and description of a built profile, the fields a device's profile list shows.
    public static func summary(of profile: Data) -> InstalledProfile? {
        guard let plist = try? PropertyListSerialization.propertyList(from: profile, format: nil) as? [String: Any],
              let identifier = plist["PayloadIdentifier"] as? String else { return nil }
        return InstalledProfile(identifier: identifier, uuid: plist["PayloadUUID"] as? String,
                                description: plist["PayloadDescription"] as? String)
    }

    /// The proxy address ("host:port") and Wi-Fi network named in a profile description that `build` wrote.
    public static func describedSettings(_ description: String?) -> (proxy: String?, ssid: String?) {
        guard let description else { return (nil, nil) }
        // "… joins <ssid> through the proxy at <host:port>." or "… Set the Wi-Fi proxy to <host:port> by hand."
        if let joins = description.range(of: " joins "), let through = description.range(of: " through the proxy at ", range: joins.upperBound..<description.endIndex) {
            let proxy = description[through.upperBound...].trimmingCharacters(in: CharacterSet(charactersIn: "."))
            return (proxy, String(description[joins.upperBound..<through.lowerBound]))
        }
        if let to = description.range(of: "proxy to "), let hand = description.range(of: " by hand", range: to.upperBound..<description.endIndex) {
            return (String(description[to.upperBound..<hand.lowerBound]), nil)
        }
        return (nil, nil)
    }

    static func stableUUID(_ seed: [UInt8], salt: UInt8) -> String {
        var bytes = Array(SHA256.hash(data: seed + [salt]).prefix(16))
        bytes[6] = (bytes[6] & 0x0F) | 0x50 // version 5 style
        bytes[8] = (bytes[8] & 0x3F) | 0x80 // RFC 4122 variant
        let uuid = UUID(uuid: (bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5], bytes[6], bytes[7],
                               bytes[8], bytes[9], bytes[10], bytes[11], bytes[12], bytes[13], bytes[14], bytes[15]))
        return uuid.uuidString
    }
}
