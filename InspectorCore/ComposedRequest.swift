import Foundation

/// A header or query parameter row the user can edit and switch off.
public struct EditableField: Codable, Identifiable, Equatable, Hashable, Sendable {
    public var id = UUID()
    public var name: String
    public var value: String
    public var isEnabled = true

    public init(name: String, value: String, isEnabled: Bool = true) {
        self.name = name
        self.value = value
        self.isEnabled = isEnabled
    }
}

/// One request in the Composer: what a cURL command describes, in editable form.
public struct ComposedRequest: Codable, Identifiable, Equatable, Sendable {
    public var id = UUID()
    public var method: String
    public var url: String
    public var headers: [EditableField]
    public var body: String
    public var followRedirects: Bool

    public init(method: String = "GET", url: String = "", headers: [EditableField] = [], body: String = "",
                followRedirects: Bool = true) {
        self.method = method
        self.url = url
        self.headers = headers
        self.body = body
        self.followRedirects = followRedirects
    }

    /// A tab title: `GET /v1/shows`, or `New Request`.
    public var title: String {
        guard let components = URLComponents(string: url), let host = components.host else {
            return url.isEmpty ? "New Request" : "\(method) \(url)"
        }
        let path = components.path.isEmpty ? host : components.path
        return "\(method) \(path)"
    }

    /// Headers that are switched on and named.
    public var activeHeaders: [HeaderField] {
        headers.filter { $0.isEnabled && !$0.name.trimmingCharacters(in: .whitespaces).isEmpty }
            .map { HeaderField(name: $0.name.trimmingCharacters(in: .whitespaces), value: $0.value) }
    }

    public func header(_ name: String) -> String? {
        activeHeaders.first { $0.name.caseInsensitiveCompare(name) == .orderedSame }?.value
    }

    // MARK: Query parameters, kept in the URL

    /// The URL's query as rows. Editing them goes back through `settingQuery(_:)`.
    public var queryParameters: [EditableField] {
        guard let items = URLComponents(string: url)?.queryItems else { return [] }
        return items.map { EditableField(name: $0.name, value: $0.value ?? "") }
    }

    /// The URL with its query replaced by the enabled rows.
    public func settingQuery(_ rows: [EditableField]) -> String {
        guard var components = URLComponents(string: url) else { return url }
        let items = rows.filter { $0.isEnabled && !$0.name.isEmpty }.map { URLQueryItem(name: $0.name, value: $0.value) }
        components.queryItems = items.isEmpty ? nil : items
        return components.string ?? url
    }

    // MARK: From a captured call

    public static func from(_ record: HTTPRecord) -> ComposedRequest {
        let skipped: Set<String> = ["host", "content-length", "proxy-connection", "connection", "accept-encoding"]
        let headers = record.requestHeaders
            .filter { !skipped.contains($0.name.lowercased()) }
            .map { EditableField(name: $0.name, value: $0.value) }
        let body = String(data: record.requestBody, encoding: .utf8) ?? ""
        return ComposedRequest(method: record.method, url: record.url.absoluteString, headers: headers, body: body)
    }

    // MARK: To cURL

    public var curlCommand: String {
        var parts = ["curl"]
        // curl sends POST when there's a body and GET otherwise; name the method only when it differs.
        let implied = body.isEmpty ? "GET" : "POST"
        if method != implied { parts += ["-X", method] }
        parts.append(Self.shellQuote(url))
        for header in activeHeaders { parts += ["-H", Self.shellQuote("\(header.name): \(header.value)")] }
        if !body.isEmpty { parts += ["--data-raw", Self.shellQuote(body)] }
        if followRedirects { parts.append("-L") }
        return parts.joined(separator: " ")
    }

    static func shellQuote(_ value: String) -> String {
        "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }
}

/// Reads a cURL command, as copied from Chrome, Safari, Postman or this app, into a `ComposedRequest`.
public enum CurlParser {
    public struct Result: Equatable, Sendable {
        public var request: ComposedRequest
        /// Parts of the command the Composer can't do, such as uploading files.
        public var warnings: [String]
    }

    public enum ParseError: Error, Equatable, LocalizedError {
        case notCurl
        case missingURL
        case unterminatedQuote

        public var errorDescription: String? {
            switch self {
            case .notCurl: "That doesn't look like a cURL command."
            case .missingURL: "The command has no URL."
            case .unterminatedQuote: "A quote in the command isn't closed."
            }
        }
    }

    /// True when pasted text is a cURL command rather than a URL.
    public static func looksLikeCurl(_ text: String) -> Bool {
        text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased().hasPrefix("curl ")
    }

    // Options that take a value but don't change the request.
    private static let ignoredWithValue: Set<String> = [
        "-o", "--output", "-m", "--max-time", "--connect-timeout", "-w", "--write-out", "--retry", "-x", "--proxy",
        "-c", "--cookie-jar", "-r", "--range", "-y", "--speed-time", "-Y", "--speed-limit", "--cacert", "--cert",
        "--key", "--resolve", "--interface", "-K", "--config", "--limit-rate", "-E", "--max-redirs",
    ]
    // Flags without a value, ignored or applied below.
    private static let flags: Set<String> = [
        "-s", "--silent", "-S", "--show-error", "-v", "--verbose", "-i", "--include", "-k", "--insecure",
        "--compressed", "-L", "--location", "-g", "--globoff", "--http1.0", "--http1.1", "--http2", "--http3",
        "-N", "--no-buffer", "-#", "--progress-bar", "-f", "--fail", "-I", "--head", "-G", "--get", "-q",
        "--fail-with-body", "--path-as-is", "-j", "--junk-session-cookies", "-O", "--remote-name", "--no-keepalive",
        "--tr-encoding", "-4", "-6", "--ssl", "--tlsv1.2", "--tlsv1.3",
    ]
    private static let singleLetterFlags = Set("sSvikLgNfIGqjO46#")

    public static func parse(_ command: String) throws -> Result {
        var tokens = try tokenize(command)
        guard let first = tokens.first, first == "curl" || first.hasSuffix("/curl") || first == "curl.exe" else {
            throw ParseError.notCurl
        }
        tokens.removeFirst()

        var method: String?
        var url: String?
        var headers: [EditableField] = []
        var dataParts: [String] = []
        var warnings: [String] = []
        var asQuery = false
        var isHead = false
        var isJSON = false

        var index = 0
        func value() -> String? {
            index += 1
            return index < tokens.count ? tokens[index] : nil
        }
        func addHeader(_ name: String, _ value: String) {
            headers.append(EditableField(name: name, value: value))
        }

        while index < tokens.count {
            var token = tokens[index]
            var inline: String?
            // --request=POST
            if token.hasPrefix("--"), let equals = token.firstIndex(of: "=") {
                inline = String(token[token.index(after: equals)...])
                token = String(token[..<equals])
            }
            // -XPOST, -H'Accept: x'
            if !token.hasPrefix("--"), token.count > 2, token.hasPrefix("-") {
                let letters = token.dropFirst()
                if letters.allSatisfy({ singleLetterFlags.contains($0) }) {
                    for letter in letters {
                        if letter == "I" { isHead = true }
                        if letter == "G" { asQuery = true }
                    }
                    index += 1
                    continue
                }
                inline = String(token.dropFirst(2))
                token = String(token.prefix(2))
            }
            func argument() -> String? { inline ?? value() }

            switch token {
            case "-X", "--request":
                method = argument()?.uppercased()
            case "-H", "--header":
                guard let header = argument() else { break }
                if let colon = header.firstIndex(of: ":") {
                    addHeader(String(header[..<colon]).trimmingCharacters(in: .whitespaces),
                              String(header[header.index(after: colon)...]).trimmingCharacters(in: .whitespaces))
                } else if header.hasSuffix(";") {
                    addHeader(String(header.dropLast()), "")
                }
            case "-d", "--data", "--data-ascii", "--data-binary", "--data-raw":
                guard let data = argument() else { break }
                if data.hasPrefix("@"), token != "--data-raw" {
                    warnings.append("Reading the body from a file (\(data)) isn't supported; it was left as text.")
                }
                dataParts.append(token == "--data-binary" || token == "--data-raw" ? data : data.replacingOccurrences(of: "\n", with: ""))
            case "--data-urlencode":
                guard let data = argument() else { break }
                dataParts.append(urlEncodePart(data))
            case "--json":
                guard let data = argument() else { break }
                dataParts.append(data)
                isJSON = true
            case "-F", "--form", "--form-string":
                _ = argument()
                if !warnings.contains(where: { $0.hasPrefix("Multipart") }) {
                    warnings.append("Multipart form fields (-F) aren't supported; they were left out.")
                }
            case "-u", "--user":
                guard let credentials = argument() else { break }
                addHeader("Authorization", "Basic " + Data(credentials.utf8).base64EncodedString())
            case "-A", "--user-agent":
                if let agent = argument() { addHeader("User-Agent", agent) }
            case "-e", "--referer":
                if let referer = argument() { addHeader("Referer", referer) }
            case "-b", "--cookie":
                if let cookie = argument() {
                    if cookie.contains("=") { addHeader("Cookie", cookie) } else {
                        warnings.append("Reading cookies from a file (\(cookie)) isn't supported.")
                    }
                }
            case "--url":
                url = argument()
            case "-I", "--head":
                isHead = true
            case "-G", "--get":
                asQuery = true
            case "-T", "--upload-file":
                _ = argument()
                warnings.append("Uploading a file (-T) isn't supported.")
            default:
                if ignoredWithValue.contains(token) {
                    _ = argument()
                } else if flags.contains(token) {
                    break
                } else if token.hasPrefix("-") {
                    warnings.append("Ignored the option \(token).")
                } else if url == nil {
                    url = token
                }
            }
            index += 1
        }

        guard var target = url, !target.isEmpty else { throw ParseError.missingURL }
        if !target.contains("://") { target = "http://" + target }

        let body = dataParts.joined(separator: "&")
        if asQuery, !body.isEmpty, var components = URLComponents(string: target) {
            let existing = components.percentEncodedQuery.map { $0 + "&" } ?? ""
            components.percentEncodedQuery = existing + body
            target = components.string ?? target
        }
        var request = ComposedRequest(url: target, headers: headers, body: asQuery ? "" : body)
        if isJSON {
            if request.header("Content-Type") == nil { request.headers.append(EditableField(name: "Content-Type", value: "application/json")) }
            if request.header("Accept") == nil { request.headers.append(EditableField(name: "Accept", value: "application/json")) }
        }
        request.method = method ?? (isHead ? "HEAD" : (!request.body.isEmpty ? "POST" : "GET"))
        return Result(request: request, warnings: warnings)
    }

    /// `name=value` → `name=<encoded value>`; `=value` and `value` → `<encoded value>`.
    static func urlEncodePart(_ part: String) -> String {
        var allowed = CharacterSet.urlQueryAllowed
        allowed.remove(charactersIn: "&=+?")
        if let equals = part.firstIndex(of: "=") {
            let name = part[..<equals]
            let value = String(part[part.index(after: equals)...])
            let encoded = value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
            return name.isEmpty ? encoded : "\(name)=\(encoded)"
        }
        return part.addingPercentEncoding(withAllowedCharacters: allowed) ?? part
    }

    /// Splits like a POSIX shell: '…' is literal, "…" allows \" \\ \$ \`, $'…' allows C escapes, and a
    /// backslash at the end of a line continues it. Windows `^` continuations from Chrome's "cmd" copy work too.
    static func tokenize(_ command: String) throws -> [String] {
        var tokens: [String] = []
        var current = ""
        var hasToken = false
        var characters = Array(command.replacingOccurrences(of: "\r\n", with: "\n"))
        // Chrome's "Copy as cURL (cmd)" ends lines with ^ and escapes quotes as ^".
        if command.contains("^\n") || command.contains("^\"") {
            characters = Array(String(characters).replacingOccurrences(of: "^\n", with: " ")
                .replacingOccurrences(of: "^\"", with: "\\\"").replacingOccurrences(of: "^^", with: "^"))
        }
        var i = 0
        func flush() {
            if hasToken { tokens.append(current) }
            current = ""
            hasToken = false
        }
        while i < characters.count {
            let c = characters[i]
            switch c {
            case " ", "\t", "\n":
                flush()
                i += 1
            case "\\":
                if i + 1 < characters.count {
                    if characters[i + 1] == "\n" { i += 2; continue }
                    current.append(characters[i + 1])
                    hasToken = true
                    i += 2
                } else {
                    i += 1
                }
            case "'":
                hasToken = true
                i += 1
                guard let end = characters[i...].firstIndex(of: "'") else { throw CurlParser.ParseError.unterminatedQuote }
                current += String(characters[i..<end])
                i = end + 1
            case "$" where i + 1 < characters.count && characters[i + 1] == "'":
                hasToken = true
                i += 2
                var closed = false
                while i < characters.count {
                    let d = characters[i]
                    if d == "'" { closed = true; i += 1; break }
                    if d == "\\", i + 1 < characters.count {
                        let e = characters[i + 1]
                        switch e {
                        case "n": current.append("\n")
                        case "t": current.append("\t")
                        case "r": current.append("\r")
                        case "0": current.append("\0")
                        default: current.append(e)
                        }
                        i += 2
                    } else {
                        current.append(d)
                        i += 1
                    }
                }
                if !closed { throw CurlParser.ParseError.unterminatedQuote }
            case "\"":
                hasToken = true
                i += 1
                var closed = false
                while i < characters.count {
                    let d = characters[i]
                    if d == "\"" { closed = true; i += 1; break }
                    if d == "\\", i + 1 < characters.count, "\"\\$`\n".contains(characters[i + 1]) {
                        if characters[i + 1] != "\n" { current.append(characters[i + 1]) }
                        i += 2
                    } else {
                        current.append(d)
                        i += 1
                    }
                }
                if !closed { throw CurlParser.ParseError.unterminatedQuote }
            default:
                current.append(c)
                hasToken = true
                i += 1
            }
        }
        flush()
        return tokens
    }
}
