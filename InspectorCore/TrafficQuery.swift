import Foundation

/// The traffic filter: plain words match the URL, method, GraphQL operation and status; `key:value` terms narrow by
/// one field. A leading `-` excludes matches.
///
///     status:4xx  status:500  status:>=400  method:post  host:api  path:/feed  app:MyApp
///     is:failed  is:mocked  is:pending  is:slow  time>500  time<100ms  time>2s  -host:analytics
public struct TrafficQuery: Equatable, Sendable {

    public enum Flag: String, Sendable, CaseIterable {
        /// A connection error or a 4xx/5xx answer.
        case failed
        case mocked
        case pending
        /// Took longer than a second.
        case slow
        /// Passed through without decryption.
        case locked
    }

    public enum Term: Equatable, Sendable {
        case text(String)
        case status(low: Int, high: Int)
        case method(String)
        case host(String)
        case path(String)
        case app(String)
        case flag(Flag)
        case slowerThan(TimeInterval)
        case fasterThan(TimeInterval)
    }

    public struct Clause: Equatable, Sendable {
        public let term: Term
        public let negated: Bool
    }

    public let clauses: [Clause]

    public var isEmpty: Bool { clauses.isEmpty }

    /// Words that look like filters but aren't understood, to show under the filter box.
    public let problems: [String]

    public init(_ text: String) {
        var clauses: [Clause] = []
        var problems: [String] = []
        for token in Self.tokens(text) {
            var word = token
            var negated = false
            if word.hasPrefix("-"), word.count > 1 { negated = true; word.removeFirst() }
            if let term = Self.term(word) {
                clauses.append(Clause(term: term, negated: negated))
            } else {
                problems.append(token)
            }
        }
        self.clauses = clauses
        self.problems = problems
    }

    public func matches(_ record: HTTPRecord, app: String? = nil) -> Bool {
        clauses.allSatisfy { clause in Self.matches(clause.term, record, app: app) != clause.negated }
    }

    private static func matches(_ term: Term, _ record: HTTPRecord, app: String?) -> Bool {
        switch term {
        case .text(let text):
            let status = record.statusCode.map(String.init) ?? ""
            let haystack = "\(record.method) \(record.url.absoluteString) \(record.graphQLOperation ?? "") \(status) \(app ?? "")"
            return haystack.localizedCaseInsensitiveContains(text)
        case .status(let low, let high):
            guard record.state == .completed, let code = record.statusCode else { return false }
            return code >= low && code <= high
        case .method(let method):
            return record.method.caseInsensitiveCompare(method) == .orderedSame
        case .host(let host):
            return record.host.localizedCaseInsensitiveContains(host)
        case .path(let path):
            return record.displayPath.localizedCaseInsensitiveContains(path)
        case .app(let name):
            return app?.localizedCaseInsensitiveContains(name) ?? false
        case .flag(.failed):
            if case .failed = record.state { return true }
            return (record.statusCode ?? 0) >= 400
        case .flag(.mocked):
            return record.overrideName != nil
        case .flag(.pending):
            return record.state == .pending
        case .flag(.slow):
            return (record.duration ?? 0) > 1
        case .flag(.locked):
            if case .tunneled = record.state { return true }
            return false
        case .slowerThan(let limit):
            return (record.duration ?? 0) > limit
        case .fasterThan(let limit):
            guard let duration = record.duration else { return false }
            return duration < limit
        }
    }

    /// Splits on spaces, keeping `"quoted words"` together.
    static func tokens(_ text: String) -> [String] {
        var tokens: [String] = []
        var current = ""
        var quoted = false
        for character in text {
            if character == "\"" { quoted.toggle(); continue }
            if character.isWhitespace, !quoted {
                if !current.isEmpty { tokens.append(current); current = "" }
            } else {
                current.append(character)
            }
        }
        if !current.isEmpty { tokens.append(current) }
        return tokens
    }

    private static func term(_ word: String) -> Term? {
        let lower = word.lowercased()
        for (prefix, isSlower) in [("time>", true), ("time<", false), ("time:>", true), ("time:<", false)] where lower.hasPrefix(prefix) {
            return duration(String(lower.dropFirst(prefix.count))).map { isSlower ? .slowerThan($0) : .fasterThan($0) }
        }
        guard let colon = word.firstIndex(of: ":"), colon != word.startIndex else { return .text(word) }
        let key = word[..<colon].lowercased()
        let value = String(word[word.index(after: colon)...])
        // `https://…` and `host:port` typed as plain text stay plain text.
        guard !value.isEmpty, !value.hasPrefix("//") else { return .text(word) }
        switch key {
        case "status", "code": return status(value)
        case "method": return .method(value)
        case "host", "domain": return .host(value)
        case "path", "url": return .path(value)
        case "app": return .app(value)
        case "is", "has": return Flag(rawValue: value.lowercased()).map(Term.flag)
        default: return .text(word)
        }
    }

    private static func status(_ value: String) -> Term? {
        let value = value.lowercased()
        if value.count == 3, value.hasSuffix("xx"), let first = Int(value.prefix(1)) {
            return .status(low: first * 100, high: first * 100 + 99)
        }
        if value.hasPrefix(">=") { return Int(value.dropFirst(2)).map { .status(low: $0, high: 999) } }
        if value.hasPrefix("<=") { return Int(value.dropFirst(2)).map { .status(low: 0, high: $0) } }
        if value.hasPrefix(">") { return Int(value.dropFirst()).map { .status(low: $0 + 1, high: 999) } }
        if value.hasPrefix("<") { return Int(value.dropFirst()).map { .status(low: 0, high: $0 - 1) } }
        let bounds = value.split(separator: "-").compactMap { Int($0) }
        if bounds.count == 2 { return .status(low: bounds[0], high: bounds[1]) }
        return Int(value).map { .status(low: $0, high: $0) }
    }

    /// `500`, `500ms`, `2s`, `1.5s` → seconds.
    private static func duration(_ value: String) -> TimeInterval? {
        if value.hasSuffix("ms") { return Double(value.dropLast(2)).map { $0 / 1000 } }
        if value.hasSuffix("s") { return Double(value.dropLast()) }
        return Double(value).map { $0 / 1000 }
    }
}
