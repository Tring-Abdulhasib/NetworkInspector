import Foundation

public struct HeaderField: Codable, Hashable, Sendable {
    public var name: String
    public var value: String

    public init(name: String, value: String) {
        self.name = name
        self.value = value
    }
}

/// One captured call, from the request arriving at the proxy to the response going back.
public struct HTTPRecord: Identifiable, Sendable {

    public enum State: Sendable, Equatable {
        case pending
        case completed
        case failed(String)
        /// Passed through without decryption (pinned or excluded host). Only the host is known.
        case tunneled(String)
    }

    public let id: UUID
    public let startedAt: Date
    /// IP address of the device that sent the call.
    public var clientAddress: String
    /// For calls from this Mac (127.0.0.1): the Mac app or simulator that made it, when it could be found.
    public var localOrigin: LocalOrigin?
    /// The User-Agent of the proxy `CONNECT` that opened this call's tunnel. Older iOS versions put the
    /// app's own default there even when the call itself carries an SDK's User-Agent; iOS 15 and later send none.
    public var tunnelUserAgent: String?
    public var method: String
    public var url: URL
    public var requestHeaders: [HeaderField]
    public var requestBody: Data
    public var graphQLOperation: String?

    public var state: State = .pending
    public var statusCode: Int?
    public var responseHeaders: [HeaderField] = []
    public var responseBody: Data = Data()
    /// The full body size; `responseBody` is capped to keep memory bounded.
    public var responseSize: Int = 0
    public var duration: TimeInterval?
    /// From the request arriving until the response head came back: the server's thinking time. The rest of
    /// `duration` is spent receiving the body.
    public var waitDuration: TimeInterval?
    /// Name of the override rule that produced the response, if any.
    public var overrideName: String?

    public init(
        id: UUID = UUID(),
        startedAt: Date = Date(),
        clientAddress: String,
        method: String,
        url: URL,
        requestHeaders: [HeaderField],
        requestBody: Data,
        graphQLOperation: String?
    ) {
        self.id = id
        self.startedAt = startedAt
        self.clientAddress = clientAddress
        self.method = method
        self.url = url
        self.requestHeaders = requestHeaders
        self.requestBody = requestBody
        self.graphQLOperation = graphQLOperation
    }

    public var host: String { url.host ?? "" }

    /// `scheme://host[:port]`, the key the traffic list groups calls by.
    public var baseURL: String {
        let scheme = url.scheme ?? "http"
        var base = "\(scheme)://\(host)"
        if let port = url.port, port != (scheme == "https" ? 443 : 80) { base += ":\(port)" }
        return base
    }

    /// Identifies an endpoint across calls: method, base URL and path, without the query. GraphQL calls share
    /// one URL, so the operation name is part of the key.
    public var endpointKey: String {
        let path = url.path.isEmpty ? "/" : url.path
        let operation = graphQLOperation.map { " #\($0)" } ?? ""
        return "\(method) \(baseURL)\(path)\(operation)"
    }

    /// The path, or `GraphQL · OperationName` for GraphQL calls.
    public var displayPath: String {
        if let graphQLOperation { return "GraphQL · \(graphQLOperation)" }
        var path = url.path.isEmpty ? "/" : url.path
        if let query = url.query { path += "?\(query)" }
        return path
    }

    public func header(_ name: String, in fields: [HeaderField]) -> String? {
        fields.first { $0.name.caseInsensitiveCompare(name) == .orderedSame }?.value
    }

    public var requestContentType: String? { header("Content-Type", in: requestHeaders) }
    public var responseContentType: String? { header("Content-Type", in: responseHeaders) }

    /// Who the User-Agent says made the call. See `AgentIdentity`.
    public var agentIdentity: AgentIdentity? {
        header("User-Agent", in: requestHeaders).flatMap(AgentIdentity.parse(userAgent:))
    }

    /// The call as a `curl` command.
    public var curlCommand: String {
        var parts = ["curl", "-X", method, shellQuote(url.absoluteString)]
        for header in requestHeaders where !["host", "content-length"].contains(header.name.lowercased()) {
            parts += ["-H", shellQuote("\(header.name): \(header.value)")]
        }
        if !requestBody.isEmpty {
            let body = String(data: requestBody, encoding: .utf8) ?? "<\(requestBody.count) bytes of binary data>"
            parts += ["--data-raw", shellQuote(body)]
        }
        return parts.joined(separator: " ")
    }

    private func shellQuote(_ value: String) -> String {
        "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }
}

public enum TrafficEvent: Sendable {
    case started(HTTPRecord)
    case updated(HTTPRecord)
}
