import Foundation

/// Points the Mac's HTTP and HTTPS proxy at Network Inspector ("Capture this Mac"), and puts the previous
/// settings back afterwards.
///
/// The previous settings are saved to disk before anything changes. If the app quits unexpectedly while
/// capturing, the next launch restores them, so the Mac is never left with a proxy that no longer runs.
public final class SystemProxy: @unchecked Sendable {

    struct ProxySetting: Codable, Equatable {
        var enabled: Bool
        var server: String
        var port: Int
    }

    struct SavedService: Codable, Equatable {
        var service: String
        var web: ProxySetting
        var secure: ProxySetting

        /// A setting that points at this app is a leftover, not the user's own proxy: never put it back.
        func forgettingOwnProxy(port: Int) -> SavedService {
            var copy = self
            if SystemProxy.isOwnProxy(web, port: port) { copy.web = ProxySetting(enabled: false, server: "", port: 0) }
            if SystemProxy.isOwnProxy(secure, port: port) { copy.secure = ProxySetting(enabled: false, server: "", port: 0) }
            return copy
        }
    }

    public enum ProxyError: LocalizedError {
        case noNetworkServices
        case commandFailed(String)

        public var errorDescription: String? {
            switch self {
            case .noNetworkServices: return "No active network services were found."
            case .commandFailed(let message): return message
            }
        }
    }

    private let stateURL: URL
    private let networksetup = "/usr/sbin/networksetup"

    public init(stateURL: URL) {
        self.stateURL = stateURL
    }

    /// True while settings saved by `enable` have not been restored yet.
    public var isEnabled: Bool { FileManager.default.fileExists(atPath: stateURL.path) }

    public func enable(port: Int) throws {
        if !isEnabled {
            let services = activeServices()
            guard !services.isEmpty else { throw ProxyError.noNetworkServices }
            let saved = services.map { service in
                SavedService(service: service,
                             web: read("-getwebproxy", service),
                             secure: read("-getsecurewebproxy", service))
                    .forgettingOwnProxy(port: port)
            }
            try JSONEncoder().encode(saved).write(to: stateURL, options: .atomic)
        }
        for service in try savedServices().map(\.service) {
            try check(Shell.run(networksetup, ["-setwebproxy", service, "127.0.0.1", "\(port)"]))
            try check(Shell.run(networksetup, ["-setsecurewebproxy", service, "127.0.0.1", "\(port)"]))
        }
    }

    /// Restores the settings saved by `enable`, then switches off any network service still pointing at this
    /// app's own proxy, saved settings or not, so the Mac never keeps a proxy that is about to stop running.
    /// Safe to call when nothing is enabled.
    public func disable(port: Int) throws {
        var firstError: Error?
        if isEnabled {
            var restoredAll = true
            for saved in (try? savedServices()) ?? [] {
                let saved = saved.forgettingOwnProxy(port: port)
                do {
                    try restore(saved.web, service: saved.service, set: "-setwebproxy", state: "-setwebproxystate")
                    try restore(saved.secure, service: saved.service, set: "-setsecurewebproxy", state: "-setsecurewebproxystate")
                } catch {
                    // Keep going: one missing adapter must not leave the others pointing at a dead proxy.
                    restoredAll = false
                    firstError = firstError ?? error
                }
            }
            if restoredAll || (try? savedServices()) == nil { try? FileManager.default.removeItem(at: stateURL) }
        }
        switchOffLeftovers(port: port)
        if let firstError { throw firstError }
    }

    /// Turns off the web and secure web proxy of every service that points at 127.0.0.1:`port`.
    private func switchOffLeftovers(port: Int) {
        for service in activeServices() {
            if SystemProxy.isOwnProxy(read("-getwebproxy", service), port: port) {
                _ = Shell.run(networksetup, ["-setwebproxystate", service, "off"])
            }
            if SystemProxy.isOwnProxy(read("-getsecurewebproxy", service), port: port) {
                _ = Shell.run(networksetup, ["-setsecurewebproxystate", service, "off"])
            }
        }
    }

    /// True for a proxy setting that points at this app on this Mac.
    static func isOwnProxy(_ setting: ProxySetting, port: Int) -> Bool {
        let localHosts: Set<String> = ["127.0.0.1", "localhost", "::1"]
        return setting.enabled && setting.port == port && localHosts.contains(setting.server.lowercased())
    }

    // MARK: - networksetup

    private func restore(_ setting: ProxySetting, service: String, set: String, state: String) throws {
        if setting.enabled, !setting.server.isEmpty {
            try check(Shell.run(networksetup, [set, service, setting.server, "\(setting.port)"]))
        } else {
            try check(Shell.run(networksetup, [state, service, "off"]))
        }
    }

    private func savedServices() throws -> [SavedService] {
        try JSONDecoder().decode([SavedService].self, from: Data(contentsOf: stateURL))
    }

    /// Enabled network services such as "Wi-Fi" and "USB 10/100/1000 LAN".
    func activeServices() -> [String] {
        let output = Shell.run(networksetup, ["-listallnetworkservices"])
        guard output.succeeded else { return [] }
        return Self.parseServices(output.stdout)
    }

    static func parseServices(_ output: String) -> [String] {
        output.split(separator: "\n")
            .dropFirst() // "An asterisk (*) denotes that a network service is disabled."
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && !$0.hasPrefix("*") }
    }

    private func read(_ command: String, _ service: String) -> ProxySetting {
        Self.parseProxy(Shell.run(networksetup, [command, service]).stdout)
    }

    static func parseProxy(_ output: String) -> ProxySetting {
        var values: [String: String] = [:]
        for line in output.split(separator: "\n") {
            let pair = line.split(separator: ":", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
            if pair.count == 2 { values[pair[0]] = pair[1] }
        }
        return ProxySetting(
            enabled: values["Enabled"] == "Yes",
            server: values["Server"] ?? "",
            port: Int(values["Port"] ?? "") ?? 0
        )
    }

    private func check(_ output: Shell.Output) throws {
        // networksetup reports some failures on stdout with a zero exit status.
        let text = (output.stderr + output.stdout).trimmingCharacters(in: .whitespacesAndNewlines)
        if !output.succeeded || text.localizedCaseInsensitiveContains("error") {
            throw ProxyError.commandFailed(text.isEmpty ? "networksetup failed (\(output.status))" : text)
        }
    }
}
