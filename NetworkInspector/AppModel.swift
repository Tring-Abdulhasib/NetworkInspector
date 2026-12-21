import AppKit
import Foundation
import InspectorCore
import Observation
import UniformTypeIdentifiers

/// Everything the window shows, and the bridge between the UI and the proxy.
@MainActor
@Observable
final class AppModel {

    static let shared = AppModel()

    enum TrafficLayout: String, CaseIterable {
        case list = "By time"
        case byHost = "By host"
    }

    /// The screens of the rail on the left.
    enum Screen: String, CaseIterable, Identifiable {
        case traffic = "Traffic"
        case composer = "Composer"
        case overrides = "Overrides"
        case jwt = "JWT"
        case setup = "Setup"

        var id: String { rawValue }

        var systemImage: String {
            switch self {
            case .traffic: "arrow.left.arrow.right"
            case .composer: "paperplane"
            case .overrides: "square.and.pencil"
            case .jwt: "key"
            case .setup: "gearshape"
            }
        }
    }

    /// The built-in layouts for call details.
    enum DetailLayout: String, CaseIterable {
        case stacked
        case sideBySide

        var title: String { self == .stacked ? "Stacked" : "Side by side" }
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
        var pathTree: TrafficPathTree { TrafficPathTree(baseURL: baseURL, records: records) }
    }

    enum TrafficBranch: Hashable {
        case host(String)
        case folder(TrafficPathTree.Folder.ID)
    }

    static let supportDirectory: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let directory = base.appendingPathComponent("NetworkInspector", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }()

    @ObservationIgnored private static let maxRecords = 5000
    @ObservationIgnored private let defaults = UserDefaults.standard

    let certificateAuthority: CertificateAuthority
    let overrideStore: OverrideStore
    @ObservationIgnored private(set) var server: ProxyServer!
    @ObservationIgnored private let simulatorManager: SimulatorManager
    @ObservationIgnored private let systemProxy: SystemProxy
    @ObservationIgnored private let eventBuffer = EventBuffer()
    @ObservationIgnored private let profileSnapshot = ProfileSnapshot()
    @ObservationIgnored private var timers: [Timer] = []

    // MARK: Traffic

    private(set) var records: [HTTPRecord] = []
    /// Advances when a batch of live traffic adds calls to the list.
    private(set) var liveAppendRevision = 0
    /// The Composer tab's requests.
    @ObservationIgnored private let wifiPasswords = WiFiPasswordStore(directory: AppModel.supportDirectory)
    let composer = ComposerModel(fileURL: AppModel.supportDirectory.appendingPathComponent("composer.json"))
    /// The JWT screen. Kept in memory only.
    let jwtDecoder = JWTDecoderModel()
    @ObservationIgnored private var recordIndex: [UUID: Int] = [:]
    var selectedRecordID: UUID?
    var screen: Screen = .traffic
    /// Show only one device's calls (its group, see `DeviceName`), or one app's (its key).
    var deviceFilter: String? {
        didSet {
            if oldValue != deviceFilter { expandedForDevice = nil }
        }
    }
    var appFilter: String?
    /// The traffic filter, in `TrafficQuery`'s language.
    var searchText = "" {
        didSet {
            if searchText != oldValue { collapsedSearchBranches.removeAll() }
        }
    }
    /// Devices whose calls are left out unless the device is picked. Saved between launches.
    private(set) var hiddenDevices: Set<String> { didSet { defaults.set(Array(hiddenDevices), forKey: "hiddenDevices") } }
    private(set) var detailLayout: DetailLayout { didSet { defaults.set(detailLayout.rawValue, forKey: "detailLayout") } }
    private(set) var customDetailLayouts: [TrafficDetailLayout] {
        didSet { defaults.set(try? JSONEncoder().encode(customDetailLayouts), forKey: "customDetailLayouts") }
    }
    private(set) var selectedCustomDetailLayoutID: UUID? {
        didSet { defaults.set(selectedCustomDetailLayoutID?.uuidString, forKey: "selectedCustomDetailLayoutID") }
    }

    var customDetailLayout: TrafficDetailLayout? {
        customDetailLayouts.first { $0.id == selectedCustomDetailLayoutID }
    }

    var showsDetailResponse: Bool { customDetailLayout?.includes(.response) ?? true }
    private var showsDeviceCards: Bool { didSet { defaults.set(showsDeviceCards, forKey: "showsDeviceCards") } }
    private var expandedForDevice: String?
    private enum CardScrollState { case atTop, scrolled, expandedWhileScrolled }
    private var cardScrollState: CardScrollState = .atTop
    var appearance: Appearance {
        didSet {
            defaults.set(appearance.rawValue, forKey: "appearance")
            appearance.apply()
        }
    }
    /// The Export dialog, when open.
    var exportRequest: ExportRequest?
    /// The result of the last export or open, shown briefly in the Traffic header.
    private(set) var fileMessage: FileMessage?
    var hideNoise: Bool { didSet { defaults.set(hideNoise, forKey: "hideNoise") } }
    var isRecording = true
    /// Pinned devices, apps, hosts, endpoints and rules, kept at the top of their lists. Saved between launches.
    private(set) var pins: Pins { didSet { pins.save(to: defaults) } }
    /// Which app made each call. See `AppAttribution`.
    private(set) var attribution = AppAttribution()
    /// Apps the user merged into another: app key → the app it belongs to. Saved between launches.
    private(set) var appMerges: [String: String] { didSet { defaults.set(appMerges, forKey: "appMerges") } }
    /// Show only calls to pinned hosts and endpoints.
    var showPinnedOnly = false
    var trafficLayout: TrafficLayout { didSet { defaults.set(trafficLayout.rawValue, forKey: "trafficLayout") } }
    private var expandedTrafficBranches: Set<TrafficBranch> = []
    private var collapsedSearchBranches: Set<TrafficBranch> = []

    func selectDetailLayout(_ layout: DetailLayout) {
        detailLayout = layout
        selectedCustomDetailLayoutID = nil
    }

    func selectCustomDetailLayout(_ id: UUID) {
        guard customDetailLayouts.contains(where: { $0.id == id }) else { return }
        selectedCustomDetailLayoutID = id
    }

    func newDetailLayout() -> TrafficDetailLayout {
        let separateParts = TrafficDetailLayout.Part.allCases.filter { $0 != .mergedRequest }
        let cards = customDetailLayout?.cards ?? separateParts.enumerated().map { index, part in
            let placement: TrafficDetailLayout.Placement
            if detailLayout == .stacked || part == .summary {
                placement = .full
            } else {
                placement = index.isMultiple(of: 2) ? .left : .right
            }
            return TrafficDetailLayout.Card(part, placement: placement)
        }
        var name = "Custom layout"
        var suffix = 2
        while customDetailLayouts.contains(where: { $0.name == name }) {
            name = "Custom layout \(suffix)"
            suffix += 1
        }
        return TrafficDetailLayout(name: name, cards: cards)
    }

    func saveDetailLayout(_ layout: TrafficDetailLayout) {
        if let index = customDetailLayouts.firstIndex(where: { $0.id == layout.id }) {
            customDetailLayouts[index] = layout
        } else {
            customDetailLayouts.append(layout)
        }
        selectedCustomDetailLayoutID = layout.id
    }

    func deleteDetailLayout(_ id: UUID) {
        if selectedCustomDetailLayoutID == id { selectedCustomDetailLayoutID = nil }
        customDetailLayouts.removeAll { $0.id == id }
    }

    // MARK: Overrides

    var rules: [OverrideRule] { didSet { overrideStore.rules = rules } }
    var selectedRuleID: UUID?
    /// A call whose details should open the in-place override editor, set from a right-click menu.
    var inlineOverrideRequest: UUID?

    // MARK: MCP server for AI agents

    /// Off by default; when on, agents on this Mac can read traffic, send requests and add overrides.
    private(set) var isMCPEnabled = false
    private(set) var mcpPort = 9091
    private(set) var mcpError: String?
    @ObservationIgnored private var mcpServer: MCPServer?
    var mcpURL: String { "http://127.0.0.1:\(mcpPort)/mcp" }

    // MARK: Setup

    var port: Int
    private(set) var proxyError: String?
    /// While off, the proxy passes this Mac's HTTPS through without decrypting it (see `ProxyServer.decryptsThisMac`).
    private(set) var isCapturingMac = false { didSet { server?.decryptsThisMac = isCapturingMac } }
    private(set) var macError: String?
    private(set) var isMacTrusted = false
    var autoSetupSimulators: Bool { didSet { defaults.set(autoSetupSimulators, forKey: "autoSetupSimulators") } }
    private(set) var simulators: [SimulatorManager.Simulator] = [] {
        didSet { for simulator in simulators { knownSimulators[simulator.udid] = simulator } }
    }
    /// Every simulator seen in traffic or booted, by device ID, for naming the Simulators list.
    private(set) var knownSimulators: [String: SimulatorManager.Simulator] = [:]
    /// The most informative device type and OS seen in each remote device's User-Agents, by address.
    private(set) var deviceDescriptors: [String: DeviceDescriptor] = [:]
    @ObservationIgnored private var isLookingUpSimulators = false
    private(set) var macIPAddress: String?
    var includeWiFi: Bool { didSet { defaults.set(includeWiFi, forKey: "includeWiFi"); updateProfile() } }
    var wifiName: String {
        didSet {
            defaults.set(wifiName, forKey: "wifiName")
            updateProfile()
        }
    }
    var wifiPassword: String { didSet { updateProfile() } }
    var useBonjourName: Bool { didSet { defaults.set(useBonjourName, forKey: "useBonjourName"); updateProfile() } }
    var excludedHostsText: String {
        didSet {
            defaults.set(excludedHostsText, forKey: "excludedHosts")
            server.setExcludedHosts(excludedHostsText.components(separatedBy: .newlines))
        }
    }
    private(set) var pinnedHosts: [String] = []
    private(set) var lastProfileDownloadHost: String?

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
        trafficLayout = TrafficLayout(rawValue: defaults.string(forKey: "trafficLayout") ?? "") ?? .list
        hiddenDevices = Set(defaults.stringArray(forKey: "hiddenDevices") ?? [])
        detailLayout = DetailLayout(rawValue: defaults.string(forKey: "detailLayout") ?? "") ?? .stacked
        customDetailLayouts = defaults.data(forKey: "customDetailLayouts")
            .flatMap { try? JSONDecoder().decode([TrafficDetailLayout].self, from: $0) } ?? []
        selectedCustomDetailLayoutID = defaults.string(forKey: "selectedCustomDetailLayoutID").flatMap(UUID.init(uuidString:))
        showsDeviceCards = defaults.object(forKey: "showsDeviceCards") as? Bool ?? true
        appearance = Appearance(rawValue: defaults.string(forKey: "appearance") ?? "") ?? .system
        pins = Pins.load(from: defaults)
        appMerges = defaults.dictionary(forKey: "appMerges") as? [String: String] ?? [:]
        autoSetupSimulators = defaults.bool(forKey: "autoSetupSimulators")
        includeWiFi = defaults.bool(forKey: "includeWiFi")
        let savedWiFi = defaults.string(forKey: "wifiName") ?? NetworkInfo.currentSSID() ?? ""
        wifiName = savedWiFi
        useBonjourName = defaults.bool(forKey: "useBonjourName")
        excludedHostsText = defaults.string(forKey: "excludedHosts") ?? ""
        rules = overrideStore.rules
        mcpPort = defaults.object(forKey: "mcpPort") as? Int ?? 9091
        wifiPassword = wifiPasswords.load(ssid: savedWiFi)

        let buffer = eventBuffer
        let snapshot = profileSnapshot
        let der = certificateAuthority.der
        server = ProxyServer(
            certificateAuthority: certificateAuthority,
            overrides: overrideStore,
            profile: { snapshot.buildProfile(certificateDER: der) },
            profileIncludesWiFi: { snapshot.settings?.canIncludeWiFi ?? false },
            setupIconPNG: Self.setupIconPNG(),
            onEvent: { buffer.append($0) }
        )
        server.setExcludedHosts(excludedHostsText.components(separatedBy: .newlines))
    }

    // MARK: - Lifecycle

    func start() {
        // A previous run that quit unexpectedly may have left the Mac pointing at the proxy.
        try? systemProxy.disable(port: port)
        appearance.apply()
        isMacTrusted = MacTrust.isTrusted(certificateDER: certificateAuthority.der)
        refreshNetwork()
        startProxy()
        if defaults.bool(forKey: "mcpEnabled") { setMCPEnabled(true) }

        timers.append(Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.drainEvents() }
        })
        timers.append(Timer.scheduledTimer(withTimeInterval: 4, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.periodicRefresh() }
        })
        periodicRefresh()
    }

    /// Apps whose environment still sends their traffic to this proxy. They lose their connection once
    /// Pigeon quits, so quitting warns about them first.
    func appsStillUsingProxy() -> [ProxyEnvironmentClients.App] {
        ProxyEnvironmentClients.apps(usingPort: port)
    }

    /// Puts the Mac's proxy settings back. Called on quit and on Ctrl-C.
    func shutdown() {
        try? systemProxy.disable(port: port)
        server.stop()
        mcpServer?.stop()
    }

    func setMCPEnabled(_ enabled: Bool, port newPort: Int? = nil) {
        mcpServer?.stop()
        if let newPort { mcpPort = newPort; defaults.set(newPort, forKey: "mcpPort") }
        defaults.set(enabled, forKey: "mcpEnabled")
        guard enabled else {
            isMCPEnabled = false
            mcpError = nil
            return
        }
        let mcp = mcpServer ?? MCPServer(provider: InspectorMCPTools(model: self))
        mcpServer = mcp
        do {
            try mcp.start(port: mcpPort)
            isMCPEnabled = true
            mcpError = nil
        } catch {
            isMCPEnabled = false
            mcpError = "Could not listen on port \(mcpPort): \(error.localizedDescription)"
        }
    }

    func startProxy() {
        // Both servers can bind the same number (one on all addresses, one on 127.0.0.1), and then this
        // Mac's calls reach the MCP server instead of the proxy. Refuse it.
        guard port != mcpPort || !(isMCPEnabled || defaults.bool(forKey: "mcpEnabled")) else {
            server.stop()
            proxyError = "The proxy and AI agents both use port \(port), so this Mac's calls can't reach the proxy. Change the port in Setup › Proxy (9090 is the default)."
            updateProfile()
            return
        }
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
        var appended = false
        for event in events {
            switch event {
            case .started(let record):
                recordIndex[record.id] = records.count
                records.append(record)
                appended = true
                learnDevice(from: record)
                attribution.add(id: record.id, device: DeviceName.group(for: record), date: record.startedAt,
                                localApp: Self.localAppName(of: record),
                                tunnelAgent: record.tunnelUserAgent.flatMap(AgentIdentity.parse(userAgent:)),
                                agent: record.agentIdentity)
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
        if appended { liveAppendRevision &+= 1 }
    }

    private func rebuildIndex() {
        recordIndex = Dictionary(uniqueKeysWithValues: records.enumerated().map { ($1.id, $0) })
    }

    /// Adds calls read from a file, in time order with the calls already here. Calls already listed are skipped.
    @discardableResult
    func addImported(_ imported: [HTTPRecord]) -> Int {
        var added = 0
        for record in imported where recordIndex[record.id] == nil {
            recordIndex[record.id] = records.count
            records.append(record)
            learnDevice(from: record)
            attribution.add(id: record.id, device: DeviceName.group(for: record), date: record.startedAt,
                            localApp: Self.localAppName(of: record),
                            tunnelAgent: record.tunnelUserAgent.flatMap(AgentIdentity.parse(userAgent:)),
                            agent: record.agentIdentity)
            added += 1
        }
        records.sort { $0.startedAt < $1.startedAt }
        if records.count > Self.maxRecords { records.removeFirst(records.count - Self.maxRecords) }
        rebuildIndex()
        return added
    }

    func showFileMessage(_ text: String, isError: Bool = false) {
        let message = FileMessage(text: text, isError: isError)
        fileMessage = message
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(isError ? 12 : 6))
            if self?.fileMessage == message { self?.fileMessage = nil }
        }
    }

    func clearTraffic() {
        records.removeAll()
        recordIndex.removeAll()
        attribution.reset()
        selectedRecordID = nil
    }

    var selectedRecord: HTTPRecord? {
        guard let id = selectedRecordID, let index = recordIndex[id], index < records.count else { return nil }
        return records[index]
    }

    var query: TrafficQuery { TrafficQuery(searchText) }

    var filteredRecords: [HTTPRecord] {
        let query = self.query
        return records.filter { record in
            let group = DeviceName.group(for: record)
            if let deviceFilter {
                if group != deviceFilter { return false }
            } else if hiddenDevices.contains(group) {
                return false
            }
            if let appFilter, appKey(for: record) != appFilter { return false }
            if hideNoise, NoiseFilter.isNoise(record) { return false }
            if showPinnedOnly, !isPinned(record) { return false }
            if !query.isEmpty, !query.matches(record, app: appLabel(for: record)) { return false }
            return true
        }
    }

    /// True when anything narrows the list, for the Reset button.
    var isFiltering: Bool {
        deviceFilter != nil || appFilter != nil || showPinnedOnly || hideNoise
            || !searchText.trimmingCharacters(in: .whitespaces).isEmpty
    }

    var cardsAreCompact: Bool {
        !showsDeviceCards || cardScrollState == .scrolled
            || (deviceFilter != nil && deviceFilter != expandedForDevice)
    }

    func selectDevice(_ group: String?) {
        deviceFilter = group
        expandedForDevice = nil
        if group == nil { showDeviceCards() }
    }

    func toggleDeviceCards() {
        if cardsAreCompact {
            showDeviceCards()
            expandedForDevice = deviceFilter
        } else {
            showsDeviceCards = false
            expandedForDevice = nil
        }
    }

    private func showDeviceCards() {
        if !showsDeviceCards { showsDeviceCards = true }
        if cardScrollState == .scrolled { cardScrollState = .expandedWhileScrolled }
    }

    func updateCardScrollState(offset: CGFloat) {
        // An explicit expansion while scrolled lasts until the list returns to the top.
        if offset > -2, cardScrollState != .atTop {
            cardScrollState = .atTop
        } else if offset < -24, cardScrollState == .atTop {
            cardScrollState = .scrolled
        }
    }

    func resetFilters() {
        deviceFilter = nil
        appFilter = nil
        showPinnedOnly = false
        hideNoise = false
        searchText = ""
    }

    func hideDevice(_ group: String) {
        hiddenDevices.insert(group)
        if deviceFilter == group { deviceFilter = nil }
    }

    func showHiddenDevices() { hiddenDevices.removeAll() }

    /// The filtered calls grouped by base URL, hosts in alphabetical order (ignoring "www."), calls in
    /// the order they happened.
    func hostGroups(from records: [HTTPRecord]) -> [HostGroup] {
        Dictionary(grouping: records, by: \.baseURL)
            .map { HostGroup(baseURL: $0.key, records: $0.value) }
            .sorted { Self.sortKey($0.baseURL) < Self.sortKey($1.baseURL) }
            .pinnedFirst { pins.contains(.host, $0.baseURL) }
    }

    /// Calls to pinned endpoints, across all hosts, in the order they happened. Shown as their own group.
    func pinnedEndpointRecords(from records: [HTTPRecord]) -> [HTTPRecord] {
        guard !pins.endpoints.isEmpty else { return [] }
        return records.filter { pins.contains(.endpoint, $0.endpointKey) }
    }

    private static func sortKey(_ baseURL: String) -> String {
        var key = baseURL.components(separatedBy: "://").last ?? baseURL
        if key.hasPrefix("www.") { key.removeFirst(4) }
        return key.lowercased()
    }

    private var isSearchingTraffic: Bool {
        !searchText.trimmingCharacters(in: .whitespaces).isEmpty
    }

    func isExpanded(_ branch: TrafficBranch) -> Bool {
        isSearchingTraffic ? !collapsedSearchBranches.contains(branch) : expandedTrafficBranches.contains(branch)
    }

    func setExpanded(_ branch: TrafficBranch, _ expanded: Bool) {
        if isSearchingTraffic {
            if expanded { collapsedSearchBranches.remove(branch) } else { collapsedSearchBranches.insert(branch) }
        } else {
            if expanded { expandedTrafficBranches.insert(branch) } else { expandedTrafficBranches.remove(branch) }
        }
    }

    func expandAllBranches(in hosts: [HostGroup]) {
        if isSearchingTraffic {
            collapsedSearchBranches.removeAll()
        } else {
            for host in hosts { expandBranch(host) }
        }
    }

    func expandBranch(_ host: HostGroup) {
        expandBranch(.host(host.baseURL), descendants: host.pathTree.folderIDs)
    }

    func expandBranch(_ folder: TrafficPathTree.Folder) {
        expandBranch(.folder(folder.id), descendants: folder.descendantIDs)
    }

    private func expandBranch(_ branch: TrafficBranch, descendants: [TrafficPathTree.Folder.ID]) {
        let folders = descendants.map(TrafficBranch.folder)
        if isSearchingTraffic {
            collapsedSearchBranches.remove(branch)
            collapsedSearchBranches.subtract(folders)
        } else {
            expandedTrafficBranches.insert(branch)
            expandedTrafficBranches.formUnion(folders)
        }
    }

    func collapseAllBranches(in hosts: [HostGroup]) {
        if isSearchingTraffic {
            collapsedSearchBranches.formUnion(hosts.map { .host($0.baseURL) })
        } else {
            expandedTrafficBranches.removeAll()
        }
    }

    /// Shows only this host's calls: switches to a filter on its base URL.
    func focus(onHost baseURL: String) {
        searchText = "host:" + (URL(string: baseURL)?.host ?? baseURL)
        expandedTrafficBranches.insert(.host(baseURL))
        collapsedSearchBranches.remove(.host(baseURL))
    }

    /// Opens a captured call in a new Composer tab, to edit and resend it.
    func openInComposer(_ record: HTTPRecord) {
        composer.open(record)
        screen = .composer
    }

    /// Opens a token in the JWT screen, from a Decode tag anywhere in the app.
    func openInDecoder(_ token: String, source: String?) {
        jwtDecoder.open(token, source: source)
        screen = .jwt
    }

    // MARK: - Apple TV install over Xcode's pairing

    enum TVInstallStatus: Equatable {
        case installing
        /// The profile is on the TV, waiting to be selected in its Settings.
        case sent(Date)
        case failed(String)
        case removing

        var isBusy: Bool { self == .installing || self == .removing }
    }

    /// Apple TVs paired with this Mac's Xcode, which can take the profile without anyone typing on them.
    private(set) var pairedTVs: [PairedAppleTV] = []
    private(set) var isLookingUpTVs = false
    private(set) var tvInstallStatus: [String: TVInstallStatus] = [:]
    /// What each awake TV's own profile list says about Pigeon's profile. Kept while a TV sleeps, as the
    /// last thing it said.
    private(set) var tvProfileState: [String: TVProfileState] = [:]
    private(set) var checkingTVs: Set<String> = []

    /// Looks for paired TVs, then asks each awake one which profiles it has.
    func refreshPairedTVs() {
        guard !isLookingUpTVs else { return }
        isLookingUpTVs = true
        Task.detached {
            let tvs = AppleTVInstaller.pairedAppleTVs()
            await MainActor.run { [weak self] in
                self?.pairedTVs = tvs
                self?.isLookingUpTVs = false
                self?.checkProfiles(on: tvs)
            }
        }
    }

    /// Asks each awake TV for its profiles, all at once: devicectl takes a few seconds per TV.
    func checkProfiles(on tvs: [PairedAppleTV]) {
        // Built without noting it as served: this is only for comparing.
        let expected = profileSnapshot.settings
            .flatMap { try? ProfileBuilder.build(certificateDER: certificateAuthority.der, settings: $0) }
            .flatMap(ProfileBuilder.summary)
        for tv in tvs where tv.isReachable && !checkingTVs.contains(tv.id) && tvInstallStatus[tv.id]?.isBusy != true {
            checkingTVs.insert(tv.id)
            Task.detached {
                let profiles = AppleTVInstaller.profiles(on: tv)
                await MainActor.run { [weak self] in
                    guard let self else { return }
                    checkingTVs.remove(tv.id)
                    // If the TV couldn't be asked, keep what it said last time.
                    guard let profiles else { return }
                    let state = AppleTVInstaller.state(of: profiles, matching: expected)
                    tvProfileState[tv.id] = state
                    if state == .current, case .sent = tvInstallStatus[tv.id] { tvInstallStatus[tv.id] = nil }
                }
            }
        }
    }

    /// After sending, checks the TV every few seconds until someone confirms the profile there (up to 5 minutes).
    private func watchForConfirmation(on tv: PairedAppleTV) {
        Task { [weak self] in
            for _ in 0..<60 {
                try? await Task.sleep(for: .seconds(5))
                guard let self, case .sent = tvInstallStatus[tv.id] else { return }
                checkProfiles(on: [tv])
            }
        }
    }

    func installProfile(on tv: PairedAppleTV) {
        guard tvInstallStatus[tv.id]?.isBusy != true,
              let profile = profileSnapshot.buildProfile(certificateDER: certificateAuthority.der) else { return }
        tvInstallStatus[tv.id] = .installing
        let certificate = certificateAuthority.certificateURL
        let key = certificateAuthority.keyURL
        Task.detached {
            let outcome = AppleTVInstaller.install(profile: profile, on: tv, certificate: certificate, key: key)
            await MainActor.run { [weak self] in
                switch outcome {
                case .sent:
                    self?.tvInstallStatus[tv.id] = .sent(Date())
                    self?.watchForConfirmation(on: tv)
                case .failed(let reason): self?.tvInstallStatus[tv.id] = .failed(reason)
                }
            }
        }
    }

    /// Removes Pigeon's profile from one TV: it stops trusting the certificate and leaves the Wi-Fi network
    /// that used this Mac as its proxy.
    func removeProfile(from tv: PairedAppleTV) {
        guard tvInstallStatus[tv.id]?.isBusy != true else { return }
        tvInstallStatus[tv.id] = .removing
        Task.detached {
            let outcome = AppleTVInstaller.removeProfile(from: tv)
            await MainActor.run { [weak self] in
                guard let self else { return }
                switch outcome {
                case .removed, .notFound:
                    tvInstallStatus[tv.id] = nil
                    tvProfileState[tv.id] = .notInstalled
                case .failed(let reason):
                    tvInstallStatus[tv.id] = .failed(reason)
                    checkProfiles(on: [tv])
                }
            }
        }
    }

    /// Awake TVs that don't have this Mac's current profile: none, an old one, or another Mac's.
    var awakeTVsNeedingProfile: [PairedAppleTV] {
        pairedTVs.filter { tv in
            guard tv.isReachable, tvInstallStatus[tv.id]?.isBusy != true else { return false }
            if case .sent = tvInstallStatus[tv.id] { return false }
            guard let state = tvProfileState[tv.id] else { return false }
            return state != .current && state != .waiting
        }
    }

    /// Installs on every awake paired TV that needs the profile, at once.
    func installProfileOnAwakeTVs() {
        for tv in awakeTVsNeedingProfile { installProfile(on: tv) }
    }

    /// Saves the profile as a file, for installing with Apple Configurator when a device can't download it.
    func saveProfileToFile() {
        guard let data = profileSnapshot.buildProfile(certificateDER: certificateAuthority.der) else { return }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "Pigeon.mobileconfig"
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
        if let file = DeviceName.fileName(group) { return file }
        if group == DeviceName.simulatorSystemGroup { return "Simulator system services" }
        if let udid = DeviceName.simulatorUDID(group) { return knownSimulators[udid]?.name ?? "Simulator" }
        return deviceDescriptors[group]?.kind.rawValue ?? "Device"
    }

    func deviceDetail(for group: String) -> String? {
        if group == DeviceName.localGroup { return DeviceName.macOSVersion }
        if DeviceName.fileName(group) != nil { return "Opened from a file" }
        if group == DeviceName.simulatorSystemGroup { return nil }
        if let udid = DeviceName.simulatorUDID(group) { return knownSimulators[udid]?.runtime }
        return [deviceDescriptors[group]?.os, group].compactMap { $0 }.joined(separator: " · ")
    }

    /// The name with its detail, for titles: "Apple TV · tvOS 27.2 · 192.168.1.42".
    func deviceLabel(for group: String) -> String {
        [deviceName(for: group), deviceDetail(for: group)].compactMap { $0 }.joined(separator: " · ")
    }

    func deviceImage(for group: String) -> String {
        if group == DeviceName.localGroup { return "laptopcomputer" }
        if DeviceName.fileName(group) != nil { return "doc.text" }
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

    // MARK: - Apps

    struct AppEntry: Identifiable, Equatable {
        /// The app's key, after the user's merges.
        let id: String
        let name: String
        let count: Int
        /// Bundle ID and the helpers and names grouped into it, for the row's second line and tooltip.
        let detail: String?
        let isSystem: Bool
        /// Keys the user merged into this app.
        let merged: [String]
    }

    /// The app a key belongs to after the user's merges.
    func resolvedAppKey(_ key: String) -> String {
        var current = key
        var seen: Set<String> = []
        while let next = appMerges[current], seen.insert(current).inserted { current = next }
        return current
    }

    func appKey(for record: HTTPRecord) -> String? {
        attribution.assignments[record.id].map { resolvedAppKey($0.appKey) }
    }

    func appName(forKey key: String) -> String {
        attribution.apps[key]?.displayName ?? key
    }

    /// "MyApp", or "MyApp · VLBeacon SDK" for a helper's call.
    func appLabel(for record: HTTPRecord) -> String? {
        guard let assignment = attribution.assignments[record.id] else { return nil }
        let name = appName(forKey: resolvedAppKey(assignment.appKey))
        guard let helper = assignment.helper, assignment.method != .helperAlone else { return name }
        return "\(name) · \(helper)"
    }

    /// How the app of a call was found, for the detail view's tooltip.
    func appExplanation(for record: HTTPRecord) -> String? {
        guard let assignment = attribution.assignments[record.id] else { return nil }
        var text = "App found from \(assignment.method.rawValue)."
        if appMerges[assignment.appKey] != nil { text += " Merged by you into \(appName(forKey: resolvedAppKey(assignment.appKey)))." }
        return text
    }

    /// Apps seen so far, busiest first; pinned apps first and always listed.
    var apps: [AppEntry] {
        var counts: [String: Int] = [:]
        for record in records { if let key = appKey(for: record) { counts[key, default: 0] += 1 } }
        let all = counts.map { key, count in appEntry(key: key, count: count) }
            .sorted { ($0.isSystem ? 1 : 0, -$0.count, $0.name) < ($1.isSystem ? 1 : 0, -$1.count, $1.name) }
        let pinned = all.filter { pins.contains(.app, $0.id) }
        let busiest = all.filter { !pins.contains(.app, $0.id) }.prefix(15)
        return pinned + busiest
    }

    func appEntry(key: String, count: Int) -> AppEntry {
        let merged = appMerges.keys.filter { $0 != key && resolvedAppKey($0) == key }.sorted()
        let members = [key] + merged
        let infos = members.compactMap { attribution.apps[$0] }
        let ownName = appName(forKey: key)
        var parts: [String] = []
        if let bundleID = infos.flatMap(\.bundleIDs).sorted().first { parts.append(bundleID) }
        let otherNames = Set(infos.flatMap { $0.names.keys } + merged.map(appName(forKey:))).subtracting([ownName]).sorted()
        let helpers = Set(infos.flatMap(\.helpers)).sorted()
        if !otherNames.isEmpty { parts.append("also " + otherNames.joined(separator: ", ")) }
        if !helpers.isEmpty { parts.append("via " + helpers.joined(separator: ", ")) }
        return AppEntry(id: key, name: ownName, count: count, detail: parts.isEmpty ? nil : parts.joined(separator: " · "),
                        isSystem: attribution.apps[key]?.isSystem ?? false, merged: merged)
    }

    /// Treats one app's calls as another's, for names the automatic grouping can't tell belong together.
    func mergeApp(_ key: String, into target: String) {
        guard key != target, resolvedAppKey(target) != key else { return }
        appMerges[key] = target
        if appFilter == key { appFilter = resolvedAppKey(target) }
    }

    /// Undoes the user's merges into this app.
    func separateMergedApps(from key: String) {
        for member in appMerges.keys where resolvedAppKey(member) == key { appMerges[member] = nil }
    }

    private static func localAppName(of record: HTTPRecord) -> String? {
        switch record.localOrigin {
        case .simulator(_, let app): app
        case .mac(let app): app
        default: nil
        }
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

    /// Opens this call's override in Overrides, making one from its response if the endpoint has none yet.
    func createOverride(from record: HTTPRecord) {
        if let existing = overrideRule(for: record) {
            selectedRuleID = existing.id
        } else {
            let rule = OverrideRule.from(record)
            rules.append(rule)
            selectedRuleID = rule.id
        }
        screen = .overrides
    }

    /// The override that covers this call, on or off: the one that answered it, else the first whose match fits.
    func overrideRule(for record: HTTPRecord) -> OverrideRule? {
        if let name = record.overrideName, let rule = rules.first(where: { $0.name == name }) { return rule }
        return rules.first { rule in
            var candidate = rule
            candidate.isEnabled = true
            return candidate.matches(method: record.method, url: record.url, graphQLOperation: record.graphQLOperation)
        }
    }

    /// Selects the call in Traffic and opens the override editor in its details.
    func editOverrideInline(for record: HTTPRecord) {
        guard showsDetailResponse else { return }
        screen = .traffic
        selectedRecordID = record.id
        inlineOverrideRequest = record.id
    }

    func setRuleEnabled(_ id: UUID, _ enabled: Bool) {
        guard let index = rules.firstIndex(where: { $0.id == id }) else { return }
        rules[index].isEnabled = enabled
    }

    /// Saves an edited response for this call's endpoint and turns it on, without leaving Traffic: updates
    /// `ruleID` if given, else adds an override made from the call.
    func applyOverride(for record: HTTPRecord, ruleID: UUID?, statusCode: Int, body: String) {
        if let ruleID, let index = rules.firstIndex(where: { $0.id == ruleID }) {
            rules[index].action = .respond
            rules[index].statusCode = statusCode
            rules[index].body = body
            rules[index].isEnabled = true
        } else {
            var rule = OverrideRule.from(record)
            rule.statusCode = statusCode
            rule.body = body
            rules.append(rule)
        }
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
                            throw NSError(domain: "Pigeon", code: 1, userInfo: [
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

    /// The iPhone QR code opens a download page with setup steps and guidance for other browsers.
    var iPhoneSetupURL: String { "http://\(proxyHost):\(port)/" }

    private static func setupIconPNG() -> Data? {
        guard let url = Bundle.main.url(forResource: "AppIcon", withExtension: "icns"),
              let icon = NSImage(contentsOf: url) else { return nil }
        return icon.representations.compactMap { $0 as? NSBitmapImageRep }
            .first { $0.pixelsWide == 128 }?.representation(using: .png, properties: [:])
    }

    /// True when a device downloaded the profile with an address the Mac no longer has.
    var profileIsStale: Bool {
        guard let served = lastProfileDownloadHost else { return false }
        return served != proxyHost
    }

    private func updateProfile() {
        wifiPasswords.save(wifiPassword, ssid: wifiName)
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

    /// Calls opened from a HAR or Charles file are listed under the file's name.
    static func fileName(_ group: String) -> String? {
        group.hasPrefix("file:") ? String(group.dropFirst(5)) : nil
    }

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
