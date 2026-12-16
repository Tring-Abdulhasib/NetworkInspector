import Foundation

/// An Apple TV paired with this Mac's Xcode (Settings › Remotes and Devices › Remote App and Devices).
public struct PairedAppleTV: Identifiable, Hashable, Sendable {
    /// CoreDevice's identifier, accepted by `devicectl --device`.
    public var id: String
    public var name: String
    public var osVersion: String?
    /// False while the TV sleeps or is off the network: CoreDevice has no connection to it.
    public var isReachable: Bool

    public init(id: String, name: String, osVersion: String?, isReachable: Bool) {
        self.id = id
        self.name = name
        self.osVersion = osVersion
        self.isReachable = isReachable
    }
}

/// Sends the configuration profile to Apple TVs over Xcode's existing pairing, with
/// `xcrun devicectl device profile install`. No typing on the TV, no Apple Configurator, no erase.
/// devicectl only accepts a signed profile (a CMS envelope), and the TV still asks for one confirmation:
/// the profile waits in its Settings until someone selects it there.
public enum AppleTVInstaller {
    public enum Outcome: Equatable, Sendable {
        /// On the TV, waiting to be selected in Settings.
        case sent
        case failed(String)
    }

    /// Physical Apple TVs paired with this Mac, awake ones first.
    public static func pairedAppleTVs() -> [PairedAppleTV] {
        let output = FileManager.default.temporaryDirectory.appendingPathComponent("devicectl-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: output) }
        let result = Shell.run("/usr/bin/xcrun", ["devicectl", "list", "devices", "--quiet", "--json-output", output.path])
        guard result.succeeded, let data = try? Data(contentsOf: output) else { return [] }
        return parse(devicesJSON: data)
    }

    /// Reads `devicectl list devices --json-output`.
    public static func parse(devicesJSON data: Data) -> [PairedAppleTV] {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let result = root["result"] as? [String: Any],
              let devices = result["devices"] as? [[String: Any]] else { return [] }
        let tvs: [PairedAppleTV] = devices.compactMap { device in
            let hardware = device["hardwareProperties"] as? [String: Any] ?? [:]
            let properties = device["deviceProperties"] as? [String: Any] ?? [:]
            let connection = device["connectionProperties"] as? [String: Any] ?? [:]
            guard hardware["platform"] as? String == "tvOS",
                  hardware["reality"] as? String == "physical",
                  connection["pairingState"] as? String == "paired",
                  let id = device["identifier"] as? String else { return nil }
            let tunnel = connection["tunnelState"] as? String ?? "unavailable"
            return PairedAppleTV(
                id: id,
                name: properties["name"] as? String ?? "Apple TV",
                osVersion: properties["osVersionNumber"] as? String,
                isReachable: tunnel != "unavailable"
            )
        }
        return tvs.sorted { ($0.isReachable ? 0 : 1, $0.name.lowercased()) < ($1.isReachable ? 0 : 1, $1.name.lowercased()) }
    }

    /// Signs the profile and sends it (replacing an older copy) to one TV. Takes a few seconds; call it off
    /// the main thread. `certificate` and `key` are the root CA's PEM files.
    public static func install(profile: Data, on tv: PairedAppleTV, certificate: URL, key: URL, timeout: Int = 60) -> Outcome {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("Pigeon-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let signed = directory.appendingPathComponent("Pigeon.mobileconfig")
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try sign(profile, certificate: certificate, key: key).write(to: signed, options: .atomic)
        } catch {
            return .failed(error.localizedDescription)
        }
        let result = Shell.run("/usr/bin/xcrun", [
            "devicectl", "device", "profile", "install", "--device", tv.id, "--type", "configuration",
            "--timeout", String(timeout), signed.path,
        ])
        return result.succeeded ? .sent : .failed(explain(result.stderr + result.stdout))
    }

    struct SigningError: LocalizedError {
        var reason: String
        var errorDescription: String? { "Couldn't sign the profile: \(reason)" }
    }

    /// The profile wrapped in a CMS envelope signed by the root CA.
    public static func sign(_ profile: Data, certificate: URL, key: URL) throws -> Data {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("Pigeon-sign-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let input = directory.appendingPathComponent("unsigned.mobileconfig")
        let output = directory.appendingPathComponent("signed.mobileconfig")
        try profile.write(to: input, options: .atomic)
        let result = Shell.run("/usr/bin/openssl", signArguments(input: input, output: output, certificate: certificate, key: key))
        guard result.succeeded, let signed = try? Data(contentsOf: output), !signed.isEmpty else {
            throw SigningError(reason: result.stderr.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        return signed
    }

    /// `openssl smime` arguments that wrap the profile in a CMS envelope signed by the root CA, the form
    /// devicectl requires. The profile stays inside (`-nodetach`), as in profiles Apple Configurator signs.
    static func signArguments(input: URL, output: URL, certificate: URL, key: URL) -> [String] {
        ["smime", "-sign", "-binary", "-nodetach", "-outform", "der",
         "-in", input.path, "-out", output.path, "-signer", certificate.path, "-inkey", key.path]
    }

    /// Turns devicectl's errors into what to do about them.
    static func explain(_ output: String) -> String {
        if output.contains("error 4016") || output.contains("usage assertion") || output.contains("not connected")
            || output.contains("unavailable") {
            return "The TV is asleep or can't be reached. Wake it with the remote and try again."
        }
        if output.contains("Developer Mode") || output.contains("developer mode") {
            return "Turn on Developer Mode on the TV: Settings › Privacy & Security › Developer Mode."
        }
        if output.contains("Can't Add Profile") || output.contains("already") && output.contains("Wi-Fi") {
            return "An older profile for the same Wi-Fi blocks this one. Remove it in Settings › General › Privacy & Security › Profiles."
        }
        if output.contains("CMS/PKCS#7 envelope") {
            return "The TV only takes a signed profile, and this one isn't signed."
        }
        // devicectl puts a heading such as "Profile validation failed:" first and the reason on the next line.
        let lines = output.split(separator: "\n").map {
            $0.replacingOccurrences(of: "ERROR: ", with: "").trimmingCharacters(in: .whitespaces)
        }.filter { !$0.isEmpty && !$0.hasPrefix("---") }
        guard let index = lines.firstIndex(where: { $0.localizedCaseInsensitiveContains("error") || $0.hasSuffix(":") })
        else { return "devicectl couldn't install the profile." }
        let heading = lines[index]
        guard heading.hasSuffix(":"), index + 1 < lines.count else { return Self.withoutCode(heading) }
        return heading + " " + Self.withoutCode(lines[index + 1])
    }

    /// "Something failed. (com.apple.dt.CoreDeviceError error 22104 (0x5658))" → "Something failed."
    static func withoutCode(_ line: String) -> String {
        line.replacingOccurrences(of: #"\s*\([^()]*error[^()]*(\([^()]*\))?\)\s*$"#, with: "", options: .regularExpression)
    }
}
