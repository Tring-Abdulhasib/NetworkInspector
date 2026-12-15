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

/// Installs the configuration profile on Apple TVs over Xcode's existing pairing, with
/// `xcrun devicectl device profile install`. No typing on the TV, no Apple Configurator, no erase.
public enum AppleTVInstaller {
    public enum Outcome: Equatable, Sendable {
        case installed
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

    /// Installs (or replaces) the profile on one TV. Takes a few seconds; call it off the main thread.
    public static func install(profile: Data, on tv: PairedAppleTV, timeout: Int = 60) -> Outcome {
        let file = FileManager.default.temporaryDirectory
            .appendingPathComponent("Pigeon-\(UUID().uuidString).mobileconfig")
        defer { try? FileManager.default.removeItem(at: file) }
        do {
            try profile.write(to: file, options: .atomic)
        } catch {
            return .failed("Couldn't write the profile: \(error.localizedDescription)")
        }
        let result = Shell.run("/usr/bin/xcrun", [
            "devicectl", "device", "profile", "install", "--device", tv.id, "--timeout", String(timeout), file.path,
        ])
        return result.succeeded ? .installed : .failed(explain(result.stderr + result.stdout))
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
        let line = output.split(separator: "\n").first { $0.contains("ERROR") || $0.contains("rror") }
        return line.map { $0.replacingOccurrences(of: "ERROR: ", with: "").trimmingCharacters(in: .whitespaces) }
            ?? "devicectl couldn't install the profile."
    }
}
