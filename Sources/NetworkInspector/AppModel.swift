import AppKit
import Combine
import Foundation
import InspectorCore
import UniformTypeIdentifiers

/// Everything the window shows, and the bridge between the UI and the proxy.
@MainActor
final class AppModel: ObservableObject {

    static let shared = AppModel()

    enum TrafficLayout: String, CaseIterable {
        case byHost = "By Host"
        case list = "List"
    }

    /// Calls to one base URL, for the By Host layout.
    struct HostGroup: Identifiable {
        var id: String { baseURL }
        let baseURL: String
        let records: [HTTPRecord]

        var failureCount: Int {
            records.filter { record in
                if case .failed = record.state { return true }
                return (record.statusCode ?? 0) >= 400
            }.count
        }
        var totalSize: Int { records.reduce(0) { $0 + $1.responseSize } }
        var isPending: Bool { records.contains { $0.state == .pending } }
    }

    enum SidebarItem: Hashable {
        case allTraffic
        case device(String)
        case app(String)
        case overrides
        case setup
    }

    static let supportDirectory: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let directory = base.appendingPathComponent("NetworkInspector", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }()

    private static let maxRecords = 5000
    private let defaults = UserDefaults.standard

    let certificateAuthority: CertificateAuthority
    let overrideStore: OverrideStore
    private(set) var server: ProxyServer!
    private let simulatorManager: SimulatorManager
    private let systemProxy: SystemProxy
    private let eventBuffer = EventBuffer()
    private let profileSnapshot = ProfileSnapshot()
    private var timers: [Timer] = []

    // MARK: Traffic

    @Published private(set) var records: [HTTPRecord] = []
    private var recordIndex: [UUID: Int] = [:]
    @Published var selectedRecordID: UUID?
    @Published var sidebarSelection: SidebarItem? = .allTraffic
    @Published var searchText = ""
    @Published var hideNoise: Bool { didSet { defaults.set(hideNoise, forKey: "hideNoise") } }
    @Published var isRecording = true
    /// Pinned devices, apps, hosts, endpoints and rules, kept at the top of their lists. Saved between launches.
    @Published private(set) var pins: Pins { didSet { pins.save(to: defaults) } }
    /// Show only calls to pinned hosts and endpoints.
    @Published var showPinnedOnly = false
    @Published var trafficLayout: TrafficLayout { didSet { defaults.set(trafficLayout.rawValue, forKey: "trafficLayout") } }
    /// Base URLs whose calls are shown in the By Host layout.
    @Published var expandedHosts: Set<String> = []

    // MARK: Overrides

    @Published var rules: [OverrideRule] { didSet { overrideStore.rules = rules } }
    @Published var selectedRuleID: UUID?

    // MARK: Setup

    @Published var port: Int
    @Published private(set) var proxyError: String?
    @Published private(set) var isCapturingMac = false
    @Published private(set) var macError: String?
    @Published private(set) var isMacTrusted = false
    @Published var autoSetupSimulators: Bool { didSet { defaults.set(autoSetupSimulators, forKey: "autoSetupSimulators") } }
    @Published private(set) var simulators: [SimulatorManager.Simulator] = [] {
        didSet { for simulator in simulators { knownSimulators[simulator.udid] = simulator } }
    }
    /// Every simulator seen in traffic or booted, by device ID, for naming the Simulators list.
    @Published private(set) var knownSimulators: [String: SimulatorManager.Simulator] = [:]
    /// The most informative device type and OS seen in each remote device's User-Agents, by address.
    @Published private(set) var deviceDescriptors: [String: DeviceDescriptor] = [:]
    private var isLookingUpSimulators = false
    @Published private(set) var macIPAddress: String?
    @Published var includeWiFi: Bool { didSet { defaults.set(includeWiFi, forKey: "includeWiFi"); updateProfile() } }
    @Published var wifiName: String {
        didSet {
            defaults.set(wifiName, forKey: "wifiName")
            updateProfile()
        }
    }
    @Published var wifiPassword: String = "" { didSet { updateProfile() } }
    @Published var useBonjourName: Bool { didSet { defaults.set(useBonjourName, forKey: "useBonjourName"); updateProfile() } }
    @Published var excludedHostsText: String {
        didSet {
            defaults.set(excludedHostsText, forKey: "excludedHosts")
            server.setExcludedHosts(excludedHostsText.components(separatedBy: .newlines))
        }
    }
    @Published private(set) var pinnedHosts: [String] = []
    @Published private(set) var lastProfileDownloadHost: String?

    private init() {
        defaults.register(defaults: [
            "port": 9090, "hideNoise": true, "autoSetupSimulators": true, "includeWiFi": true, "useBonjourName": false
        ])
        do {
            certificateAuthority = try CertificateAuthority(directory: Self.supportDirectory)
        } catch {
            fatalError("Could not create the root certificate: \(error)")
        }
        overrideStore = OverrideStore(fileURL: Self.supportDirectory.appendingPathComponent("overrides.json"))
        simulatorManager = SimulatorManager(certificateURL: certificateAuthority.certificateURL)
        systemProxy = SystemProxy(stateURL: Self.supportDirectory.appendingPathComponent("system-proxy-backup.json"))

        port = defaults.integer(forKey: "port")
        hideNoise = defaults.bool(forKey: "hideNoise")
        trafficLayout = TrafficLayout(rawValue: defaults.string(forKey: "trafficLayout") ?? "") ?? .byHost
        pins = Pins.load(from: defaults)
        autoSetupSimulators = defaults.bool(forKey: "autoSetupSimulators")
        includeWiFi = defaults.bool(forKey: "includeWiFi")
        let savedWiFi = defaults.string(forKey: "wifiName") ?? NetworkInfo.currentSSID() ?? ""
        wifiName = savedWiFi
        useBonjourName = defaults.bool(forKey: "useBonjourName")
        excludedHostsText = defaults.string(forKey: "excludedHosts") ?? ""
        rules = overrideStore.rules
        wifiPassword = WiFiPasswordStore.load(ssid: savedWiFi)

        let buffer = eventBuffer
        let snapshot = profileSnapshot
        let der = certificateAuthority.der
        server = ProxyServer(
            certificateAuthority: certificateAuthority,
            overrides: overrideStore,
            profile: { snapshot.buildProfile(certificateDER: der) },
            onEvent: { buffer.append($0) }
        )
        server.setExcludedHosts(excludedHostsText.components(separatedBy: .newlines))
    }

    // MARK: - Lifecycle

    func start() {
        // A previous run that quit unexpectedly may have left the Mac pointing at the proxy.
        try? systemProxy.disable(port: port)
        isMacTrusted = MacTrust.isTrusted(certificateDER: certificateAuthority.der)
        refreshNetwork()
        startProxy()

        timers.append(Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.drainEvents() }
        })
        timers.append(Timer.scheduledTimer(withTimeInterval: 4, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.periodicRefresh() }
        })
        periodicRefresh()
    }

    /// Puts the Mac's proxy settings back. Called on quit and on Ctrl-C.
    func shutdown() {
        try? systemProxy.disable(port: port)
        server.stop()
    }

    func startProxy() {
        do {
            try server.start(port: port)
            defaults.set(port, forKey: "port")
            proxyError = nil
            if isCapturingMac { try systemProxy.enable(port: port) }
        } catch {
            proxyError = "Could not listen on port \(port): \(error.localizedDescription)"
        }
        updateProfile()
    }

    private func periodicRefresh() {
        refreshNetwork()
        pinnedHosts = server.pinnedHosts
        lastProfileDownloadHost = profileSnapshot.lastServedHost
        guard autoSetupSimulators else { return }
        let manager = simulatorManager
        Task.detached {
            let list = manager.refresh()
            await MainActor.run { [weak self] in
                if self?.simulators != list { self?.simulators = list }
            }
        }
    }

    private func refreshNetwork() {
        let ip = NetworkInfo.primaryIPv4()
        if ip != macIPAddress {
            macIPAddress = ip
            updateProfile()
        }
    }

    // MARK: - Traffic

    private func drainEvents() {
        let events = eventBuffer.drain()
        guard !events.isEmpty, isRecording else { return }
        for event in events {
            switch event {
            case .started(let record):
                recordIndex[record.id] = records.count
                records.append(record)
                learnDevice(from: record)
            case .updated(let record):
                if let index = recordIndex[record.id], index < records.count, records[index].id == record.id {
                    records[index] = record
                }
            }
        }
        if records.count > Self.maxRecords {
            records.removeFirst(records.count - Self.maxRecords)
            rebuildIndex()
        }
    }

    private func rebuildIndex() {
        recordIndex = Dictionary(uniqueKeysWithValues: records.enumerated().map { ($1.id, $0) })
    }

    func clearTraffic() {
        records.removeAll()
        recordIndex.removeAll()
        selectedRecordID = nil
    }

    var selectedRecord: HTTPRecord? {
        guard let id = selectedRecordID, let index = recordIndex[id], index < records.count else { return nil }
        return records[index]
    }

    var filteredRecords: [HTTPRecord] {
        let query = searchText.trimmingCharacters(in: .whitespaces)
        return records.filter { record in
            switch sidebarSelection {
            case .device(let group): if DeviceName.group(for: record) != group { return false }
            case .app(let name): if record.clientApp != name { return false }
            default: break
            }
            if hideNoise, NoiseFilter.isNoise(record) { return false }
            if showPinnedOnly, !isPinned(record) { return false }
            if !query.isEmpty {
                let haystack = "\(record.method) \(record.url.absoluteString) \(record.graphQLOperation ?? "") \(record.statusCode.map(String.init) ?? "")"
                if !haystack.localizedCaseInsensitiveContains(query) { return false }
            }
            return true
        }
    }

    /// The filtered calls grouped by base URL, hosts in alphabetical order (ignoring "www."), calls in
    /// the order they happened.
    var hostGroups: [HostGroup] {
        Dictionary(grouping: filteredRecords, by: \.baseURL)
            .map { HostGroup(baseURL: $0.key, records: $0.value) }
            .sorted { Self.sortKey($0.baseURL) < Self.sortKey($1.baseURL) }
            .pinnedFirst { pins.contains(.host, $0.baseURL) }
    }

    /// Calls to pinned endpoints, across all hosts, in the order they happened. Shown as their own group.
    var pinnedEndpointRecords: [HTTPRecord] {
        guard !pins.endpoints.isEmpty else { return [] }
        return filteredRecords.filter { pins.contains(.endpoint, $0.endpointKey) }
    }

    private static func sortKey(_ baseURL: String) -> String {
        var key = baseURL.components(separatedBy: "://").last ?? baseURL
        if key.hasPrefix("www.") { key.removeFirst(4) }
        return key.lowercased()
    }

    func isExpanded(_ baseURL: String) -> Bool {
        // While searching, show every match instead of hiding them inside collapsed hosts.
        !searchText.trimmingCharacters(in: .whitespaces).isEmpty || expandedHosts.contains(baseURL)
    }

    func setExpanded(_ baseURL: String, _ expanded: Bool) {
        if expanded { expandedHosts.insert(baseURL) } else { expandedHosts.remove(baseURL) }
    }

    func expandAllHosts() { expandedHosts = Set(hostGroups.map(\.baseURL)) }
    func collapseAllHosts() { expandedHosts.removeAll() }

    /// Shows only this host's calls: switches to a filter on its base URL.
    func focus(onHost baseURL: String) {
        searchText = baseURL
        expandedHosts.insert(baseURL)
    }

    /// Saves the profile as a file, for installing with Apple Configurator when a device can't download it.
    func saveProfileToFile() {
        guard let data = profileSnapshot.buildProfile(certificateDER: certificateAuthority.der) else { return }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "Network Inspector.mobileconfig"
        panel.allowedContentTypes = [UTType(filenameExtension: "mobileconfig") ?? .data]
        panel.message = "Install it with Apple Configurator: select the device, then Add › Profiles."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try data.write(to: url, options: .atomic)
            NSWorkspace.shared.activateFileViewerSelecting([url])
        } catch {
            macError = "Couldn't save the profile: \(error.localizedDescription)"
        }
    }

    /// One row of the Devices or Simulators list.
    struct DeviceEntry: Identifiable {
        let id: String
        let name: String
        /// The OS, and the address for remote devices.
        let detail: String?
        let systemImage: String
        let count: Int
    }

    /// This Mac first, then iPhones, iPads and Apple TVs on the network.
    var deviceEntries: [DeviceEntry] {
        entries(where: { !DeviceName.isSimulator($0) })
            .sorted { $0.id == DeviceName.localGroup || ($1.id != DeviceName.localGroup && $0.id < $1.id) }
            .pinnedFirst { pins.contains(.device, $0.id) }
    }

    /// Simulators, by name.
    var simulatorEntries: [DeviceEntry] {
        entries(where: DeviceName.isSimulator).sorted { $0.name < $1.name }
            .pinnedFirst { pins.contains(.device, $0.id) }
    }

    private func entries(where include: (String) -> Bool) -> [DeviceEntry] {
        Dictionary(grouping: records, by: DeviceName.group(for:))
            .filter { include($0.key) }
            .map { group, records in
                DeviceEntry(id: group, name: deviceName(for: group), detail: deviceDetail(for: group),
                            systemImage: deviceImage(for: group), count: records.count)
            }
    }

    func deviceName(for group: String) -> String {
        if group == DeviceName.localGroup { return "This Mac" }
        if group == DeviceName.simulatorSystemGroup { return "Simulator system services" }
        if let udid = DeviceName.simulatorUDID(group) { return knownSimulators[udid]?.name ?? "Simulator" }
        return deviceDescriptors[group]?.kind.rawValue ?? "Device"
    }

    func deviceDetail(for group: String) -> String? {
        if group == DeviceName.localGroup { return DeviceName.macOSVersion }
        if group == DeviceName.simulatorSystemGroup { return nil }
        if let udid = DeviceName.simulatorUDID(group) { return knownSimulators[udid]?.runtime }
        return [deviceDescriptors[group]?.os, group].compactMap { $0 }.joined(separator: " · ")
    }

    /// The name with its detail, for titles: "Apple TV · tvOS 27.2 · 192.168.1.42".
    func deviceLabel(for group: String) -> String {
        [deviceName(for: group), deviceDetail(for: group)].compactMap { $0 }.joined(separator: " · ")
    }

    private func deviceImage(for group: String) -> String {
        if group == DeviceName.localGroup { return "laptopcomputer" }
        if group == DeviceName.simulatorSystemGroup { return "gearshape.2" }
        if let udid = DeviceName.simulatorUDID(group) {
            let runtime = knownSimulators[udid]?.runtime ?? ""
            if runtime.hasPrefix("tvOS") { return "appletv" }
            if runtime.hasPrefix("watchOS") { return "applewatch" }
            if runtime.hasPrefix("visionOS") || runtime.hasPrefix("xrOS") { return "visionpro" }
            return (knownSimulators[udid]?.name ?? "").contains("iPad") ? "ipad" : "iphone"
        }
        switch deviceDescriptors[group]?.kind {
        case .appleTV: return "appletv"
        case .iPad: return "ipad"
        case .mac: return "desktopcomputer"
        case .iPhone: return "iphone"
        default: return "network"
        }
    }

    /// Keeps the most informative device type and OS for each remote device, and looks up simulator names.
    private func learnDevice(from record: HTTPRecord) {
        let group = DeviceName.group(for: record)
        if let udid = DeviceName.simulatorUDID(group) {
            if knownSimulators[udid] == nil { lookUpSimulators() }
            return
        }
        guard group != DeviceName.localGroup, group != DeviceName.simulatorSystemGroup,
              (deviceDescriptors[group]?.detail ?? 0) < 3,
              let agent = record.requestHeaders.first(where: { $0.name.caseInsensitiveCompare("User-Agent") == .orderedSame })?.value,
              let found = DeviceDescriptor.parse(userAgent: agent)
        else { return }
        var best = deviceDescriptors[group] ?? found
        if found.kind != .unknown, best.kind == .unknown { best.kind = found.kind }
        if best.os == nil { best.os = found.os }
        if found.detail > best.detail { best = found }
        if deviceDescriptors[group] != best { deviceDescriptors[group] = best }
    }

    private func lookUpSimulators() {
        guard !isLookingUpSimulators else { return }
        isLookingUpSimulators = true
        Task.detached {
            let all = SimulatorManager.allSimulators()
            await MainActor.run { [weak self] in
                guard let self else { return }
                for simulator in all where self.knownSimulators[simulator.udid] == nil {
                    self.knownSimulators[simulator.udid] = simulator
                }
                self.isLookingUpSimulators = false
            }
        }
    }

    /// Apps seen so far (from the User-Agent), busiest first.
    var apps: [(name: String, count: Int)] {
        let groups = Dictionary(grouping: records.compactMap(\.clientApp), by: { $0 })
        let all = groups.map { (name: $0.key, count: $0.value.count) }.sorted { $0.count > $1.count }
        let pinned = all.filter { pins.contains(.app, $0.name) }
        let busiest = all.filter { !pins.contains(.app, $0.name) }.prefix(15)
        return pinned + busiest
    }

    // MARK: - Pins

    func isPinned(_ kind: Pins.Kind, _ id: String) -> Bool { pins.contains(kind, id) }

    func togglePin(_ kind: Pins.Kind, _ id: String) { pins.toggle(kind, id) }

    /// True for a call to a pinned host or endpoint.
    func isPinned(_ record: HTTPRecord) -> Bool {
        pins.contains(.host, record.baseURL) || pins.contains(.endpoint, record.endpointKey)
    }

    // MARK: - Overrides

    /// Rule IDs with pinned rules first, otherwise in the order they were made.
    var orderedRuleIDs: [UUID] {
        rules.map(\.id).pinnedFirst { pins.contains(.rule, $0.uuidString) }
    }

    var activeRuleCount: Int { rules.filter { $0.isEnabled && $0.hasCriteria }.count }

    func createOverride(from record: HTTPRecord) {
        let rule = OverrideRule.from(record)
        rules.append(rule)
        selectedRuleID = rule.id
        sidebarSelection = .overrides
    }

    func addEmptyRule() {
        let rule = OverrideRule(name: "New override", body: "{\n  \n}")
        rules.append(rule)
        selectedRuleID = rule.id
    }

    func deleteRule(_ id: UUID) {
        rules.removeAll { $0.id == id }
        if selectedRuleID == id { selectedRuleID = rules.first?.id }
    }

    func exportRules() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "overrides.json"
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url,
              let data = try? OverrideStore.encode(rules) else { return }
        try? data.write(to: url, options: .atomic)
    }

    func importRules() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url,
              let data = try? Data(contentsOf: url),
              let imported = try? OverrideStore.decode(data) else { return }
        let existing = Set(rules.map(\.id))
        rules.append(contentsOf: imported.filter { !existing.contains($0.id) })
    }

    // MARK: - Setup actions

    func setCaptureMac(_ enabled: Bool) {
        let port = self.port
        let proxy = systemProxy
        let der = certificateAuthority.der
        let server = self.server!
        Task.detached {
            var error: String?
            do {
                if enabled {
                    // Capturing before the Mac trusts the certificate would make every HTTPS page fail.
                    if !MacTrust.isTrusted(certificateDER: der) {
                        do {
                            try MacTrust.trust(certificateDER: der)
                            server.clearPinnedHosts()
                        } catch {
                            throw NSError(domain: "NetworkInspector", code: 1, userInfo: [
                                NSLocalizedDescriptionKey: "Capture stays off until this Mac trusts the certificate (\(error.localizedDescription))."
                            ])
                        }
                    }
                    try proxy.enable(port: port)
                } else {
                    try proxy.disable(port: port)
                }
            } catch let failure {
                error = failure.localizedDescription
            }
            let message = error
            await MainActor.run { [weak self] in
                self?.macError = message
                self?.isCapturingMac = proxy.isEnabled
                self?.isMacTrusted = MacTrust.isTrusted(certificateDER: der)
            }
        }
    }

    func trustCertificateOnMac() {
        let der = certificateAuthority.der
        Task.detached {
            let error: String?
            do { try MacTrust.trust(certificateDER: der); error = nil } catch let failure { error = failure.localizedDescription }
            // Hosts passed through while the Mac was untrusted should be decrypted again now.
            let trusted = error == nil
            if trusted { await MainActor.run { [weak self] in self?.server.clearPinnedHosts() } }
            await MainActor.run { [weak self] in
                self?.macError = error
                self?.isMacTrusted = MacTrust.isTrusted(certificateDER: der)
            }
        }
    }

    func reinstallSimulatorCertificates() {
        simulatorManager.reinstallAll()
        periodicRefresh()
    }

    func clearPinnedHosts() {
        server.clearPinnedHosts()
        pinnedHosts = []
    }

    // MARK: - Device profile

    /// The address devices use for the proxy and the profile download.
    var proxyHost: String {
        if useBonjourName, let name = NetworkInfo.localHostName() { return name }
        return macIPAddress ?? "127.0.0.1"
    }

    var profileURL: String { "http://\(proxyHost):\(port)/tv" }

    /// The iPhone QR code opens a page with an Install button and steps, rather than the raw profile,
    /// so it can tell people using a browser other than Safari to switch.
    var iPhoneSetupURL: String { "http://\(proxyHost):\(port)/" }

    /// True when a device downloaded the profile with an address the Mac no longer has.
    var profileIsStale: Bool {
        guard let served = lastProfileDownloadHost else { return false }
        return served != proxyHost
    }

    private func updateProfile() {
        WiFiPasswordStore.save(wifiPassword, ssid: wifiName)
        profileSnapshot.settings = ProfileSettings(
            includeWiFi: includeWiFi,
            ssid: wifiName,
            password: wifiPassword,
            proxyHost: proxyHost,
            proxyPort: port
        )
    }
}

/// Collects proxy events from network threads; the main thread drains them in batches.
final class EventBuffer: @unchecked Sendable {
    private let lock = NSLock()
    private var events: [TrafficEvent] = []

    func append(_ event: TrafficEvent) {
        lock.lock(); events.append(event); lock.unlock()
    }

    func drain() -> [TrafficEvent] {
        lock.lock(); defer { lock.unlock() }
        let drained = events
        events.removeAll(keepingCapacity: true)
        return drained
    }
}

/// The profile settings, readable from the proxy's threads when a device downloads the profile.
final class ProfileSnapshot: @unchecked Sendable {
    private let lock = NSLock()
    private var current: ProfileSettings?
    private var served: String?

    var settings: ProfileSettings? {
        get { lock.lock(); defer { lock.unlock() }; return current }
        set { lock.lock(); current = newValue; lock.unlock() }
    }

    var lastServedHost: String? {
        lock.lock(); defer { lock.unlock() }
        return served
    }

    func buildProfile(certificateDER: [UInt8]) -> Data? {
        guard let settings else { return nil }
        lock.lock(); served = settings.proxyHost; lock.unlock()
        return try? ProfileBuilder.build(certificateDER: certificateDER, settings: settings)
    }
}

enum DeviceName {
    static let localGroup = "local"
    static let simulatorSystemGroup = "simulator:system"
    private static let simulatorPrefix = "simulator:"

    /// The Devices/Simulators list a call belongs to: this Mac, one simulator, or a remote device's address.
    static func group(for record: HTTPRecord) -> String {
        guard ["127.0.0.1", "::1", "::ffff:127.0.0.1"].contains(record.clientAddress) else { return record.clientAddress }
        switch record.localOrigin {
        case .simulator(let udid, _): return simulatorPrefix + udid
        case .simulatorSystem: return simulatorSystemGroup
        case .mac, nil: return localGroup
        }
    }

    static func isSimulator(_ group: String) -> Bool { group.hasPrefix(simulatorPrefix) }

    static func simulatorUDID(_ group: String) -> String? {
        guard isSimulator(group), group != simulatorSystemGroup else { return nil }
        return String(group.dropFirst(simulatorPrefix.count))
    }

    static let macOSVersion: String = {
        let version = ProcessInfo.processInfo.operatingSystemVersion
        return "macOS \(version.majorVersion).\(version.minorVersion)"
    }()
}

/// Calls hidden by "Hide noise": analytics, ads, images, fonts and video segments.
enum NoiseFilter {
    static let hostSuffixes = [
        "amplitude.com", "kochava.com", "doubleclick.net", "google-analytics.com", "googlesyndication.com",
        "googletagmanager.com", "app-measurement.com", "crashlytics.com", "scorecardresearch.com",
        "branch.io", "app.link", "adsrvr.org", "moatads.com", "omtrdc.net", "demdex.net", "everesttech.net",
        "newrelic.com", "nr-data.net", "sentry.io", "mparticle.com", "conviva.com", "chartbeat.net",
        "facebook.com", "fbcdn.net", "braze.com", "appsflyer.com", "adjust.com", "segment.io", "optimizely.com"
    ]
    static let pathExtensions: Set<String> = [
        "png", "jpg", "jpeg", "gif", "webp", "heic", "svg", "ico", "woff", "woff2", "ttf", "otf",
        "ts", "m4s", "aac", "mp4", "m4a", "m4v", "vtt", "webvtt"
    ]

    static func isNoise(_ record: HTTPRecord) -> Bool {
        let host = record.host.lowercased()
        if hostSuffixes.contains(where: { host == $0 || host.hasSuffix(".\($0)") }) { return true }
        if pathExtensions.contains(record.url.pathExtension.lowercased()) { return true }
        if let type = record.responseContentType?.lowercased(),
           type.hasPrefix("image/") || type.hasPrefix("font/") || type.hasPrefix("video/") || type.hasPrefix("audio/") {
            return true
        }
        return false
    }
}
