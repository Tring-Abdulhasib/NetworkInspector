import Foundation

/// Everything the user pinned, by kind. Devices use their list ID (this Mac, a simulator, or an address),
/// hosts their base URL, endpoints `HTTPRecord.endpointKey`, rules their ID.
public struct Pins: Codable, Equatable, Sendable {
    public enum Kind: Sendable { case device, app, host, endpoint, rule }

    public var devices: [String] = []
    public var apps: [String] = []
    public var hosts: [String] = []
    public var endpoints: [String] = []
    public var rules: [String] = []

    public init() {}

    private static let key = "pins"

    public func contains(_ kind: Kind, _ id: String) -> Bool { self[kind].contains(id) }

    public mutating func toggle(_ kind: Kind, _ id: String) {
        if let index = self[kind].firstIndex(of: id) { self[kind].remove(at: index) } else { self[kind].append(id) }
    }

    private subscript(kind: Kind) -> [String] {
        get {
            switch kind {
            case .device: devices
            case .app: apps
            case .host: hosts
            case .endpoint: endpoints
            case .rule: rules
            }
        }
        set {
            switch kind {
            case .device: devices = newValue
            case .app: apps = newValue
            case .host: hosts = newValue
            case .endpoint: endpoints = newValue
            case .rule: rules = newValue
            }
        }
    }

    public static func load(from defaults: UserDefaults) -> Pins {
        guard let data = defaults.data(forKey: key), let pins = try? JSONDecoder().decode(Pins.self, from: data) else { return Pins() }
        return pins
    }

    public func save(to defaults: UserDefaults) {
        if let data = try? JSONEncoder().encode(self) { defaults.set(data, forKey: Self.key) }
    }
}

public extension Array {
    /// Moves pinned elements to the front, keeping the existing order within each part.
    func pinnedFirst(_ isPinned: (Element) -> Bool) -> [Element] {
        filter(isPinned) + filter { !isPinned($0) }
    }
}
