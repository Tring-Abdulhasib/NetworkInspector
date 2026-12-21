import Foundation

public extension HeaderField {
    /// A URLSession response's headers, one field per header line.
    ///
    /// `allHeaderFields` joins repeated headers with commas. For most headers that means the same thing, but
    /// not for `Set-Cookie`: a client reads one `Set-Cookie` line as one cookie, so passing the joined value
    /// on keeps only the first cookie (with attributes from the others) and silently drops the rest. That
    /// logged people out of sites such as ChatGPT and Slack while their traffic went through the proxy.
    static func responseHeaders(of response: HTTPURLResponse) -> [HeaderField] {
        response.allHeaderFields.flatMap { key, value -> [HeaderField] in
            guard let name = key as? String else { return [] }
            let text = "\(value)"
            guard name.caseInsensitiveCompare("Set-Cookie") == .orderedSame else {
                return [HeaderField(name: name, value: text)]
            }
            return splitSetCookie(text).map { HeaderField(name: name, value: $0) }
        }
    }

    /// Splits a comma-joined `Set-Cookie` value back into one value per cookie.
    ///
    /// A comma starts a new cookie only when `name=` follows it. Commas inside a cookie, such as the one in
    /// `Expires=Wed, 21 Dec 2027 10:00:00 GMT`, are followed by something else, and quoted values are skipped.
    static func splitSetCookie(_ joined: String) -> [String] {
        let characters = Array(joined)
        var cookies: [String] = []
        var start = 0
        var inQuotes = false

        func startsCookie(at index: Int) -> Bool {
            var i = index
            while i < characters.count, characters[i] == " " || characters[i] == "\t" { i += 1 }
            let nameStart = i
            while i < characters.count, !"=;, \t\"".contains(characters[i]) { i += 1 }
            return i > nameStart && i < characters.count && characters[i] == "="
        }

        for (index, character) in characters.enumerated() {
            if character == "\"" { inQuotes.toggle() }
            guard character == ",", !inQuotes, startsCookie(at: index + 1) else { continue }
            cookies.append(String(characters[start..<index]))
            start = index + 1
        }
        cookies.append(String(characters[start...]))
        return cookies.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }
}

public struct HeaderField: Codable, Hashable, Sendable {
    public var name: String
    public var value: String

    public init(name: String, value: String) {
        self.name = name
        self.value = value
    }

    /// The expiry declared in a readable JWT payload from an Authorization bearer token.
    public var bearerTokenExpiry: Date? {
        guard name.caseInsensitiveCompare("Authorization") == .orderedSame else { return nil }
        let credentials = value.split(whereSeparator: \.isWhitespace)
        guard credentials.count == 2, credentials[0].lowercased() == "bearer" else { return nil }

        let segments = credentials[1].split(separator: ".", maxSplits: 3, omittingEmptySubsequences: false)
        guard segments.count == 3, !segments[0].isEmpty else { return nil }

        var payload = segments[1]
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        payload += String(repeating: "=", count: (4 - payload.utf8.count % 4) % 4)
        guard let data = Data(base64Encoded: payload),
              let claims = try? JSONDecoder().decode(ExpirationClaim.self, from: data),
              claims.exp.isFinite else { return nil }
        return Date(timeIntervalSince1970: claims.exp)
    }

    private struct ExpirationClaim: Decodable {
        let exp: TimeInterval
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

    public enum ResponseKind: Sendable, Equatable {
        case pending, tunneled, connectionFailure, clientError, serverError, redirect, notModified, empty
        case json, image, html, code, pdf, audio, video, font, archive, table, text, other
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

    /// Classifies the result using the call state, HTTP status, and declared response media type.
    public var responseKind: ResponseKind {
        switch state {
        case .pending: return .pending
        case .tunneled: return .tunneled
        case .failed: return .connectionFailure
        case .completed: break
        }

        switch statusCode ?? 0 {
        case 500...: return .serverError
        case 400..<500: return .clientError
        case 304: return .notModified
        case 300..<400: return .redirect
        case 204, 205: return .empty
        default: break
        }
        if method == "HEAD" { return .empty }

        let type = responseContentType?.split(separator: ";", maxSplits: 1).first?
            .trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? ""
        switch type {
        case "application/json", "text/json", "application/json-seq", "application/x-ndjson": return .json
        case "text/html", "application/xhtml+xml": return .html
        case "text/css", "text/javascript", "application/javascript", "text/xml", "application/xml": return .code
        case "application/pdf": return .pdf
        case "application/zip", "application/gzip", "application/x-gzip", "application/x-tar", "application/x-7z-compressed",
             "application/vnd.rar", "application/x-rar-compressed": return .archive
        case "text/csv", "text/tab-separated-values", "application/x-www-form-urlencoded": return .table
        default: break
        }
        if type.hasSuffix("+json") { return .json }
        if type.hasPrefix("image/") { return .image }
        if type.hasSuffix("+xml") { return .code }
        if type.hasPrefix("audio/") { return .audio }
        if type.hasPrefix("video/") { return .video }
        if type.hasPrefix("font/") { return .font }
        if type.hasPrefix("text/") { return .text }
        return .other
    }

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
