import Foundation

/// A rule that answers matching calls with local data instead of the real server (Charles' "Map Local").
public struct OverrideRule: Codable, Identifiable, Equatable, Sendable {

    public enum Action: String, Codable, CaseIterable, Sendable {
        /// Reply with `statusCode`, `headers` and `body`.
        case respond
        /// Drop the connection, as if the network failed.
        case fail
    }

    public var id: UUID
    public var name: String
    public var isEnabled: Bool

    // Match: every non-empty field must match.
    public var method: String
    public var hostContains: String
    public var pathContains: String
    public var graphQLOperation: String

    public var action: Action
    public var statusCode: Int
    public var headers: [HeaderField]
    public var body: String
    public var delayMilliseconds: Int

    public init(
        id: UUID = UUID(),
        name: String,
        isEnabled: Bool = true,
        method: String = "",
        hostContains: String = "",
        pathContains: String = "",
        graphQLOperation: String = "",
        action: Action = .respond,
        statusCode: Int = 200,
        headers: [HeaderField] = [HeaderField(name: "Content-Type", value: "application/json")],
        body: String = "",
        delayMilliseconds: Int = 0
    ) {
        self.id = id
        self.name = name
        self.isEnabled = isEnabled
        self.method = method
        self.hostContains = hostContains
        self.pathContains = pathContains
        self.graphQLOperation = graphQLOperation
        self.action = action
        self.statusCode = statusCode
        self.headers = headers
        self.body = body
        self.delayMilliseconds = delayMilliseconds
    }

    /// A rule with no match criteria would override every call, so it matches nothing instead.
    /// Status codes HTTP can carry. Anything else (a typo, or -1 from an imported rule) is sent as 500,
    /// rather than crashing the proxy.
    public static let statusRange = 100...599
    public static func validStatus(_ code: Int) -> Int { statusRange.contains(code) ? code : 500 }

    public var hasCriteria: Bool {
        ![method, hostContains, pathContains, graphQLOperation].allSatisfy {
            $0.trimmingCharacters(in: .whitespaces).isEmpty
        }
    }

    public func matches(method requestMethod: String, url: URL, graphQLOperation operation: String?) -> Bool {
        guard isEnabled, hasCriteria else { return false }
        let method = self.method.trimmingCharacters(in: .whitespaces)
        if !method.isEmpty, method.caseInsensitiveCompare(requestMethod) != .orderedSame { return false }
        let host = hostContains.trimmingCharacters(in: .whitespaces)
        if !host.isEmpty, !(url.host ?? "").localizedCaseInsensitiveContains(host) { return false }
        let path = pathContains.trimmingCharacters(in: .whitespaces)
        if !path.isEmpty {
            var fullPath = url.path
            if let query = url.query { fullPath += "?\(query)" }
            if !fullPath.localizedCaseInsensitiveContains(path) { return false }
        }
        let wantedOperation = graphQLOperation.trimmingCharacters(in: .whitespaces)
        if !wantedOperation.isEmpty {
            // Batched calls report "A, B": match any operation in the batch.
            let operations = (operation ?? "").components(separatedBy: ", ")
            if !operations.contains(where: { $0.caseInsensitiveCompare(wantedOperation) == .orderedSame }) {
                return false
            }
        }
        return true
    }

    /// A rule that replays `record`'s real response, ready to edit.
    public static func from(_ record: HTTPRecord) -> OverrideRule {
        let excluded: Set<String> = ["content-length", "content-encoding", "transfer-encoding", "connection", "date"]
        let body = String(data: record.responseBody, encoding: .utf8) ?? ""
        return OverrideRule(
            name: record.graphQLOperation ?? "\(record.method) \(record.url.path)",
            method: record.graphQLOperation == nil ? record.method : "",
            hostContains: record.host,
            pathContains: record.graphQLOperation == nil ? record.url.path : "",
            graphQLOperation: record.graphQLOperation ?? "",
            statusCode: record.statusCode ?? 200,
            headers: record.responseHeaders.filter { !excluded.contains($0.name.lowercased()) },
            body: prettyJSON(body) ?? body
        )
    }

    static func prettyJSON(_ text: String) -> String? {
        guard let data = text.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]),
              let pretty = try? JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys]),
              let string = String(data: pretty, encoding: .utf8) else { return nil }
        return string
    }
}

/// The rules the proxy consults on every call. Thread-safe: the UI writes, the proxy reads.
public final class OverrideStore: @unchecked Sendable {

    private let lock = NSLock()
    private var storage: [OverrideRule]
    private let fileURL: URL?

    public init(fileURL: URL?) {
        self.fileURL = fileURL
        if let fileURL, let data = try? Data(contentsOf: fileURL) {
            storage = (try? JSONDecoder().decode([OverrideRule].self, from: data)) ?? []
        } else {
            storage = []
        }
    }

    public var rules: [OverrideRule] {
        get { lock.lock(); defer { lock.unlock() }; return storage }
        set {
            lock.lock()
            storage = newValue
            lock.unlock()
            save(newValue)
        }
    }

    public func firstMatch(method: String, url: URL, graphQLOperation: String?) -> OverrideRule? {
        rules.first { $0.matches(method: method, url: url, graphQLOperation: graphQLOperation) }
    }

    public static func encode(_ rules: [OverrideRule]) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(rules)
    }

    public static func decode(_ data: Data) throws -> [OverrideRule] {
        try JSONDecoder().decode([OverrideRule].self, from: data)
    }

    private func save(_ rules: [OverrideRule]) {
        guard let fileURL, let data = try? Self.encode(rules) else { return }
        try? data.write(to: fileURL, options: .atomic)
    }
}
