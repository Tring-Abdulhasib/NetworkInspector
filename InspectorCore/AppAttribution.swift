import Foundation

/// Decides which app made each call, as calls arrive.
///
/// Signals, most reliable first:
/// 1. The process that opened the connection, for this Mac and its simulators.
/// 2. The User-Agent of the tunnel's `CONNECT`, when the OS sends one (iOS 14 and older).
/// 3. The call's own User-Agent, with name variants grouped (`MyApp-tvOS`, `MyApp tvOS` and `MyApp` are one app).
/// 4. For helpers (AppleCoreMedia, web views, SDKs such as VLBeacon) and calls without a User-Agent: the app
///    in use on the same device at the time. If several are, the one whose version the helper carries
///    (`VLBeacon/10.2.1` belongs with `MyApp-tvOS/10.2.1`), otherwise the most recent.
public struct AppAttribution: Sendable {
    public enum Method: String, Sendable {
        case process = "the process that made it"
        case tunnel = "the tunnel's User-Agent"
        case userAgent = "its User-Agent"
        case appInUse = "the app in use on the device"
        /// A helper seen before any app on its device: shown under its own name until one is.
        case helperAlone = "its User-Agent (no app seen on the device yet)"
    }

    public struct Assignment: Equatable, Sendable {
        /// The app's grouping key (see `AgentIdentity.appKey`).
        public var appKey: String
        public var method: Method
        /// The helper that made the call for the app, such as `VLBeacon SDK`.
        public var helper: String?
    }

    public struct App: Equatable, Sendable {
        public var key: String
        /// Names seen for the app's own calls, with counts.
        public var names: [String: Int] = [:]
        /// The `.app` name from the process, when the app ran on this Mac or a simulator.
        public var processName: String?
        public var bundleIDs: Set<String> = []
        public var versions: Set<String> = []
        /// Helpers whose calls were credited to this app.
        public var helpers: Set<String> = []
        public var isSystem = false
        /// Only helpers so far, such as AppleCoreMedia before the app's own calls arrive.
        public var isHelperOnly = true

        /// The process name, else the shortest name the app used: `MyApp` rather than `MyApp-tvOS`.
        public var displayName: String {
            if let processName { return processName }
            return names.keys.min { ($0.count, $0) < ($1.count, $1) } ?? key
        }
    }

    /// How long after (or before) an app's call a helper's call on the same device is credited to it.
    public var window: TimeInterval = 10 * 60

    public private(set) var assignments: [UUID: Assignment] = [:]
    public private(set) var apps: [String: App] = [:]

    private struct Activity { var appKey: String; var version: String?; var date: Date }
    private struct Pending { var id: UUID; var helper: AgentIdentity?; var date: Date }
    /// The latest call of each app, per device.
    private var activity: [String: [String: Activity]] = [:]
    /// Helper calls on a device with no app seen yet.
    private var pending: [String: [Pending]] = [:]

    public init() {}

    /// Credits one call to an app. Returns every call whose app changed, including earlier helper calls
    /// that this call's app now claims.
    @discardableResult
    public mutating func add(id: UUID, device: String, date: Date, localApp: String?,
                             tunnelAgent: AgentIdentity?, agent: AgentIdentity?) -> [UUID] {
        if let localApp, !localApp.isEmpty {
            let key = AgentIdentity.appKey(for: localApp)
            apps[key, default: App(key: key)].processName = localApp
            let helper = agent.flatMap { $0.role == .app && AgentIdentity.appKey(for: $0.name) == key ? nil : $0 }
            return claim(id: id, key: key, method: .process, identity: helper == nil ? agent : nil,
                         helper: helper, device: device, date: date)
        }
        if let tunnelAgent, tunnelAgent.role == .app {
            let helper = agent.flatMap { $0.role == .app && $0.appKey == tunnelAgent.appKey ? nil : $0 }
            return claim(id: id, key: tunnelAgent.appKey, method: .tunnel, identity: tunnelAgent,
                         helper: helper, device: device, date: date)
        }
        guard let agent else { return creditToAppInUse(id: id, helper: nil, device: device, date: date) }
        switch agent.role {
        case .app:
            return claim(id: id, key: agent.appKey, method: .userAgent, identity: agent, helper: nil, device: device, date: date)
        case .system:
            var app = apps[agent.appKey] ?? App(key: agent.appKey)
            app.names[agent.name, default: 0] += 1
            app.isSystem = true
            app.isHelperOnly = false
            apps[agent.appKey] = app
            assignments[id] = Assignment(appKey: agent.appKey, method: .userAgent)
            return [id]
        case .helper:
            return creditToAppInUse(id: id, helper: agent, device: device, date: date)
        }
    }

    /// Forgets everything, as when the traffic list is cleared.
    public mutating func reset() { self = AppAttribution(window: window) }

    private init(window: TimeInterval) { self.window = window }

    // MARK: Steps

    private mutating func claim(id: UUID, key: String, method: Method, identity: AgentIdentity?,
                                helper: AgentIdentity?, device: String, date: Date) -> [UUID] {
        var app = apps[key] ?? App(key: key)
        app.isHelperOnly = false
        if let identity, identity.role == .app {
            app.names[identity.name, default: 0] += 1
            if let bundleID = identity.bundleID { app.bundleIDs.insert(bundleID) }
            if let version = identity.version { app.versions.insert(version) }
        }
        if let helper { app.helpers.insert(Self.label(for: helper)) }
        apps[key] = app
        assignments[id] = Assignment(appKey: key, method: method, helper: helper.map(Self.label(for:)))

        let version = identity?.role == .app ? identity?.version : nil
        activity[device, default: [:]][key] = Activity(appKey: key, version: version, date: date)
        return [id] + claimPending(device: device, key: key, version: version, date: date)
    }

    private mutating func creditToAppInUse(id: UUID, helper: AgentIdentity?, device: String, date: Date) -> [UUID] {
        if let key = appInUse(device: device, date: date, helperVersion: helper?.version) {
            var app = apps[key] ?? App(key: key)
            if let helper { app.helpers.insert(Self.label(for: helper)) }
            apps[key] = app
            assignments[id] = Assignment(appKey: key, method: .appInUse, helper: helper.map(Self.label(for:)))
            return [id]
        }
        pending[device, default: []].append(Pending(id: id, helper: helper, date: date))
        guard let helper else { return [] }
        // Until an app shows up, the helper is listed under its own name so its calls stay findable.
        let key = helper.appKey
        var app = apps[key] ?? App(key: key)
        app.names[helper.name, default: 0] += 1
        apps[key] = app
        assignments[id] = Assignment(appKey: key, method: .helperAlone, helper: Self.label(for: helper))
        return [id]
    }

    private func appInUse(device: String, date: Date, helperVersion: String?) -> String? {
        let recent = (activity[device] ?? [:]).values.filter { abs(date.timeIntervalSince($0.date)) <= window }
        if let helperVersion, let match = recent.filter({ $0.version == helperVersion }).max(by: { $0.date < $1.date }) {
            return match.appKey
        }
        return recent.max { $0.date < $1.date }?.appKey
    }

    /// Hands earlier helper calls on the device to the app that just made a call.
    private mutating func claimPending(device: String, key: String, version: String?, date: Date) -> [UUID] {
        guard var waiting = pending[device], !waiting.isEmpty else { return [] }
        var claimed: [UUID] = []
        waiting.removeAll { item in
            guard abs(date.timeIntervalSince(item.date)) <= window else { return false }
            if let version, let helperVersion = item.helper?.version, helperVersion != version,
               Self.looksLikeAppVersion(helperVersion) { return false }
            if let helper = item.helper, let old = assignments[item.id]?.appKey, old != key {
                apps[old]?.names[helper.name, default: 1] -= 1
                if apps[old]?.names[helper.name] ?? 0 <= 0 { apps[old]?.names[helper.name] = nil }
                if apps[old]?.names.isEmpty == true, apps[old]?.isHelperOnly == true { apps[old] = nil }
                apps[key]?.helpers.insert(Self.label(for: helper))
            }
            assignments[item.id] = Assignment(appKey: key, method: .appInUse, helper: item.helper.map(Self.label(for:)))
            claimed.append(item.id)
            return true
        }
        pending[device] = waiting.isEmpty ? nil : waiting
        return claimed
    }

    /// `10.2.1` is an app version; AppleCoreMedia's `1.0.0.22K557` is the framework's own.
    static func looksLikeAppVersion(_ version: String) -> Bool {
        let parts = version.split(separator: ".")
        return (2...3).contains(parts.count) && parts.allSatisfy { $0.allSatisfy(\.isNumber) }
    }

    static func label(for helper: AgentIdentity) -> String {
        switch helper.role {
        case .helper(.sdk): "\(helper.name) SDK"
        case .helper(.media): "\(helper.name) (media playback)"
        case .helper(.webView): "web view"
        default: helper.name
        }
    }
}
