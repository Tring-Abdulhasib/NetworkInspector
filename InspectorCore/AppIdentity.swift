import Foundation

/// What a User-Agent says about who made a call.
///
/// A device on the network gives the proxy no process information, so the User-Agent is the main clue,
/// and one app sends several kinds of them:
/// - its own: the CFNetwork default `MyApp/7 CFNetwork/… Darwin/…`, or a custom one such as `MyApp-tvOS/10.2.1`;
/// - helpers working for it: AppleCoreMedia (AVPlayer), in-app web views and SDKs such as `VLBeacon/10.2.1`;
/// - system services, which belong to no app.
public struct AgentIdentity: Equatable, Sendable {
    public enum Role: Equatable, Sendable {
        /// The app's own networking.
        case app
        /// A helper making the call for whichever app is in use: media playback, a web view or an SDK.
        case helper(HelperKind)
        /// An operating system service.
        case system
    }

    public enum HelperKind: String, Sendable {
        case media = "media playback"
        case webView = "web view"
        case sdk = "SDK"
    }

    /// The product name, such as `MyApp-tvOS`, `VLBeacon` or `AppleCoreMedia`.
    public var name: String
    public var version: String?
    /// A bundle identifier, when the User-Agent carries one (Alamofire's default does).
    public var bundleID: String?
    public var role: Role

    public init(name: String, version: String? = nil, bundleID: String? = nil, role: Role = .app) {
        self.name = name
        self.version = version
        self.bundleID = bundleID
        self.role = role
    }

    /// The key that groups variants of one app's name: `MyApp`, `MyApp-tvOS` and `MyApp tvOS` all give `myapp`.
    public var appKey: String { Self.appKey(for: name) }

    public static func parse(userAgent: String) -> AgentIdentity? {
        let agent = userAgent.trimmingCharacters(in: .whitespaces)
        guard !agent.isEmpty else { return nil }

        if agent.hasPrefix("Mozilla/") {
            // Safari names itself with `Version/… Safari/…`; an in-app web view leaves that out.
            if agent.contains("Safari/"), agent.contains("Version/") { return AgentIdentity(name: "Safari") }
            return AgentIdentity(name: "Web view", role: .helper(.webView))
        }

        // The first product token runs to the first space or comment. A string with no `/` at all, such as
        // `MyApp tvOS`, is a bare name.
        let name: String
        let version: String?
        if agent.contains("/") {
            let product = agent.prefix { $0 != " " && $0 != "(" }
            let pieces = product.split(separator: "/", maxSplits: 1).map(String.init)
            name = pieces.first ?? String(product)
            version = pieces.count > 1 ? pieces[1] : nil
        } else {
            name = agent
            version = nil
        }
        let decoded = (name.removingPercentEncoding ?? name).trimmingCharacters(in: .whitespaces)
        guard !decoded.isEmpty else { return nil }

        return AgentIdentity(name: decoded, version: version, bundleID: bundleID(in: agent), role: role(of: decoded))
    }

    // MARK: Classification

    /// Apple's media stack fetches playlists and segments for AVPlayer in whatever app is playing.
    static let mediaAgents: Set<String> = ["applecoremedia", "avplayer", "coremedia"]

    /// SDKs that set their own User-Agent instead of the app's. Others can be merged by hand.
    static let sdkAgents: Set<String> = [
        "vlbeacon", "vlanalytics", "vlplayer", "viewlift", "bitmovin", "bitmovinplayer", "conviva", "comscore",
        "mux", "muxstats", "nielsen", "nielsenappsdk", "youbora", "npaw", "kochava", "kochavatracker", "braze",
        "appboy", "clevertap", "amplitude", "segment", "analytics-ios", "mixpanel", "firebase", "googleanalytics",
        "gad", "googlemobileads", "ima", "googleima", "adobe", "adobemobile", "aep", "omniture", "onetrust",
        "optimizely", "airship", "urbanairship", "sentry", "sentry-cocoa", "datadog", "newrelic", "appsflyer",
        "branch", "adjust", "akamai", "freewheel", "google-ima-sdk",
    ]

    /// Operating system services seen on iPhone, iPad, Apple TV and Mac.
    static let systemAgents: Set<String> = [
        "nsurlsessiond", "mediaserverd", "trustd", "akd", "itunesstored", "appstored", "apsd", "cloudd",
        "cloudkit", "geod", "locationd", "nsurlstoraged", "softwareupdated", "software update", "timed",
        "captivenetworksupport", "wifid", "mdnsresponder", "atc", "storedownloadd", "assetsd", "mobileassetd",
        "com.apple.mobileassetd", "sirid", "assistantd", "siri", "pineboard", "headboard", "tvsystemmenuservice",
        "airplayxpchelper", "rapportd", "sharingd", "identityservicesd", "networkserviceproxy", "ocspd",
        "accountsd", "gamed", "parsecd", "spotlight", "news", "tips", "weatherd", "remindd", "tvos", "ios",
        "appletv", "darwin", "cfnetwork", "networkquality", "configd", "symptomsd", "nehelper",
        "mobile safari", "safariviewservice", "itunes", "appleradio", "music", "podcasts",
    ]

    static func role(of name: String) -> Role {
        let lower = name.lowercased()
        if mediaAgents.contains(lower) { return .helper(.media) }
        if sdkAgents.contains(lower) { return .helper(.sdk) }
        if lower.hasPrefix("com.apple.") || systemAgents.contains(lower) { return .system }
        return .app
    }

    /// The first `(…)` comment item that looks like a bundle identifier, as in Alamofire's
    /// `App/1.0 (com.example.app; build:7; iOS 18.0) Alamofire/5.9`.
    static func bundleID(in agent: String) -> String? {
        var rest = Substring(agent)
        while let open = rest.firstIndex(of: "(") {
            let afterOpen = rest.index(after: open)
            let close = rest[afterOpen...].firstIndex(of: ")") ?? rest.endIndex
            let comment = rest[afterOpen..<close]
            let first = comment.split(separator: ";").first.map { $0.trimmingCharacters(in: .whitespaces) } ?? ""
            if looksLikeBundleID(first) { return first }
            rest = close < rest.endIndex ? rest[rest.index(after: close)...] : ""
        }
        return nil
    }

    static func looksLikeBundleID(_ value: String) -> Bool {
        let parts = value.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count >= 3, !value.contains(" ") else { return false }
        return parts.allSatisfy { part in
            !part.isEmpty && part.allSatisfy { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" }
        } && parts[0].first?.isLetter == true
    }

    // MARK: Grouping names

    /// Platform words apps append to their name: `MyApp-tvOS`, `MyApp tvOS`, `MyAppiOS`.
    static let platformWords = ["tvos", "ipados", "ios", "macos", "watchos", "visionos", "appletv"]

    public static func appKey(for name: String) -> String {
        let lower = (name.removingPercentEncoding ?? name).lowercased()
        let words = lower.split { !($0.isLetter || $0.isNumber) }.map(String.init)
        var kept = words.filter { !platformWords.contains($0) }
        if kept.isEmpty { kept = words }
        var key = kept.joined()
        // A platform word run into the name, as in `MyApptvOS`.
        for word in platformWords where key.hasSuffix(word) && key.count > word.count + 1 {
            key.removeLast(word.count)
            break
        }
        return key.isEmpty ? lower : key
    }
}
