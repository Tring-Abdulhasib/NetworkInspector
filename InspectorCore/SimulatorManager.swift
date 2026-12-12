import Foundation

/// Finds booted iOS and tvOS simulators and installs the root certificate into each one.
///
/// Simulators already use the Mac's network settings, so once the certificate is in, their traffic shows up
/// with nothing to do on the simulator itself.
public final class SimulatorManager: @unchecked Sendable {

    public struct Simulator: Identifiable, Equatable, Sendable {
        public var id: String { udid }
        public let udid: String
        public let name: String
        /// For example "iOS 26.0" or "tvOS 26.0".
        public let runtime: String
        public var certificateInstalled: Bool
        public var lastError: String?
    }

    private let certificatePath: String
    private let lock = NSLock()
    private var installed: Set<String> = []
    private var errors: [String: String] = [:]

    public init(certificateURL: URL) {
        certificatePath = certificateURL.path
    }

    /// Lists booted simulators and installs the certificate into any that do not have it yet this session.
    /// Blocking: call it off the main thread.
    public func refresh() -> [Simulator] {
        let booted = Self.bootedSimulators()
        return booted.map { simulator in
            lock.lock()
            let done = installed.contains(simulator.udid)
            lock.unlock()
            if !done { install(udid: simulator.udid) }

            lock.lock()
            defer { lock.unlock() }
            var result = simulator
            result.certificateInstalled = installed.contains(simulator.udid)
            result.lastError = errors[simulator.udid]
            return result
        }
    }

    /// Installs again on the next refresh, for example after erasing a simulator.
    public func reinstallAll() {
        lock.lock()
        installed.removeAll()
        errors.removeAll()
        lock.unlock()
    }

    private func install(udid: String) {
        let result = Shell.run("/usr/bin/xcrun", ["simctl", "keychain", udid, "add-root-cert", certificatePath])
        lock.lock()
        defer { lock.unlock() }
        if result.succeeded {
            installed.insert(udid)
            errors[udid] = nil
        } else {
            errors[udid] = result.stderr.trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }

    static func bootedSimulators() -> [Simulator] {
        let result = Shell.run("/usr/bin/xcrun", ["simctl", "list", "devices", "booted", "--json"])
        guard result.succeeded else { return [] }
        return parse(Data(result.stdout.utf8))
    }

    /// Every simulator, booted or not. Blocking: call it off the main thread.
    public static func allSimulators() -> [Simulator] {
        let result = Shell.run("/usr/bin/xcrun", ["simctl", "list", "devices", "--json"])
        guard result.succeeded else { return [] }
        return parse(Data(result.stdout.utf8), bootedOnly: false)
    }

    static func parse(_ data: Data, bootedOnly: Bool = true) -> [Simulator] {
        struct Listing: Decodable {
            struct Device: Decodable {
                let udid: String
                let name: String
                let state: String
            }
            let devices: [String: [Device]]
        }
        guard let listing = try? JSONDecoder().decode(Listing.self, from: data) else { return [] }
        return listing.devices.flatMap { runtimeID, devices in
            devices.filter { !bootedOnly || $0.state == "Booted" }.map {
                Simulator(udid: $0.udid, name: $0.name, runtime: runtimeName(runtimeID), certificateInstalled: false)
            }
        }
        .sorted { ($0.runtime, $0.name) < ($1.runtime, $1.name) }
    }

    /// `com.apple.CoreSimulator.SimRuntime.iOS-26-0` → `iOS 26.0`.
    static func runtimeName(_ identifier: String) -> String {
        guard let last = identifier.split(separator: ".").last else { return identifier }
        let pieces = last.split(separator: "-")
        guard let platform = pieces.first else { return identifier }
        let version = pieces.dropFirst().joined(separator: ".")
        return version.isEmpty ? String(platform) : "\(platform) \(version)"
    }
}
