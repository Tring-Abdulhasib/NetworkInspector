import Foundation

/// File formats Pigeon can save calls in, so people using Charles, Proxyman, browser dev tools or Postman can open them.
public enum LogFormat: String, CaseIterable, Sendable, Identifiable {
    case har
    case charles
    case csv
    case postman
    case curl
    case pigeon

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .har: "HAR"
        case .charles: "Charles session"
        case .csv: "CSV summary"
        case .postman: "Postman collection"
        case .curl: "cURL commands"
        case .pigeon: "Pigeon session"
        }
    }

    /// The file name ending, without the leading dot.
    public var fileExtension: String {
        switch self {
        case .har: "har"
        case .charles: "chlsj"
        case .csv: "csv"
        case .postman: "postman_collection.json"
        case .curl: "sh"
        case .pigeon: "pigeon"
        }
    }

    public var opensIn: String {
        switch self {
        case .har: "Charles, Proxyman, Chrome and Safari dev tools, HTTP Toolkit, Fiddler"
        case .charles: "Charles; Proxyman can open it too"
        case .csv: "Numbers, Excel, Google Sheets; Proxyman imports it"
        case .postman: "Postman, Insomnia, Bruno, Proxyman: requests to resend"
        case .curl: "Terminal: one curl command per call"
        case .pigeon: "Another Pigeon: every detail, including devices, apps and mocked calls"
        }
    }

    /// Formats Pigeon can open again.
    public var canOpen: Bool { [.har, .charles, .pigeon].contains(self) }
}

public struct ExportOptions: Sendable, Equatable {
    public var includeBodies: Bool
    /// Hide auth headers, cookies and tokens. On by default, so a log is safe to send to someone.
    public var redactSecrets: Bool
    /// Include calls answered by overrides; they are marked as mocked in the file.
    public var includeMocked: Bool

    public init(includeBodies: Bool = true, redactSecrets: Bool = true, includeMocked: Bool = true) {
        self.includeBodies = includeBodies
        self.redactSecrets = redactSecrets
        self.includeMocked = includeMocked
    }
}

/// What the app knows about each call beyond the call itself, kept in formats that have room for it.
public struct ExportContext: Sendable {
    public var deviceNames: [UUID: String]
    public var appNames: [UUID: String]
    public var creatorVersion: String

    public init(deviceNames: [UUID: String] = [:], appNames: [UUID: String] = [:], creatorVersion: String = "1.0") {
        self.deviceNames = deviceNames
        self.appNames = appNames
        self.creatorVersion = creatorVersion
    }
}

public enum LogExporter {

    /// The calls a format will hold: without mocked calls if asked, and without calls that never got an
    /// answer where the format has no way to show one.
    public static func exportable(_ records: [HTTPRecord], as format: LogFormat, options: ExportOptions) -> [HTTPRecord] {
        records.filter { record in
            if !options.includeMocked, record.overrideName != nil { return false }
            switch format {
            case .har, .charles:
                if case .tunneled = record.state { return false }
                return record.state != .pending
            case .postman, .curl:
                if case .tunneled = record.state { return false }
                return true
            case .csv, .pigeon:
                return true
            }
        }
    }

    public static func export(_ records: [HTTPRecord], as format: LogFormat, options: ExportOptions = ExportOptions(),
                              context: ExportContext = ExportContext(), title: String = "Pigeon", now: Date = Date()) throws -> Data {
        let included = exportable(records, as: format, options: options).map { record -> HTTPRecord in
            var record = options.redactSecrets ? Redactor.redact(record) : record
            if !options.includeBodies {
                record.requestBody = Data()
                record.responseBody = Data()
            }
            return record
        }
        switch format {
        case .har: return try json(har(included, context: context))
        case .charles: return try json(included.map { charles($0) })
        case .csv: return Data(csv(included, context: context).utf8)
        case .postman: return try json(postman(included, title: title))
        case .curl: return Data(curlScript(included, title: title, now: now).utf8)
        case .pigeon: return try PigeonSession(records: included, exportedAt: now).encoded()
        }
    }

    // MARK: HAR 1.2

    static func har(_ records: [HTTPRecord], context: ExportContext) -> [String: Any] {
        let entries = records.map { record -> [String: Any] in
            let total = (record.duration ?? 0) * 1000
            let wait = min((record.waitDuration ?? record.duration ?? 0) * 1000, total)
            var entry: [String: Any] = [
                "startedDateTime": isoDate.string(from: record.startedAt),
                "time": rounded(total),
                "request": harRequest(record),
                "response": harResponse(record),
                "cache": [String: Any](),
                "timings": ["blocked": -1, "dns": -1, "connect": -1, "ssl": -1, "send": 0,
                            "wait": rounded(wait), "receive": rounded(total - wait)],
                "_clientAddress": record.clientAddress
            ]
            if let device = context.deviceNames[record.id] { entry["_device"] = device }
            if let app = context.appNames[record.id] { entry["_app"] = app }
            if let rule = record.overrideName {
                entry["_override"] = rule
                entry["comment"] = "Mocked: answered by the Pigeon override “\(rule)”, not the real server."
            }
            return entry
        }
        return ["log": [
            "version": "1.2",
            "creator": ["name": "Pigeon", "version": context.creatorVersion],
            "pages": [Any](),
            "entries": entries
        ]]
    }

    private static func harRequest(_ record: HTTPRecord) -> [String: Any] {
        var request: [String: Any] = [
            "method": record.method,
            "url": record.url.absoluteString,
            "httpVersion": "HTTP/1.1",
            "cookies": [Any](),
            "headers": record.requestHeaders.map { ["name": $0.name, "value": $0.value] },
            "queryString": FormEncoding.queryParameters(of: record.url).map { ["name": $0.name, "value": $0.value] },
            "headersSize": -1,
            "bodySize": record.requestBody.count
        ]
        if !record.requestBody.isEmpty {
            var postData: [String: Any] = ["mimeType": record.requestContentType ?? ""]
            if let text = String(data: record.requestBody, encoding: .utf8) {
                postData["text"] = text
            } else {
                postData["text"] = record.requestBody.base64EncodedString()
                postData["_encoding"] = "base64"
            }
            request["postData"] = postData
        }
        return request
    }

    private static func harResponse(_ record: HTTPRecord) -> [String: Any] {
        let status: Int
        let statusText: String
        switch record.state {
        case .failed(let reason): status = 0; statusText = reason
        default: status = record.statusCode ?? 0; statusText = HTTPStatus.reason(status)
        }
        var content: [String: Any] = ["size": record.responseSize, "mimeType": record.responseContentType ?? ""]
        if !record.responseBody.isEmpty {
            if let text = String(data: record.responseBody, encoding: .utf8) {
                content["text"] = text
            } else {
                content["text"] = record.responseBody.base64EncodedString()
                content["encoding"] = "base64"
            }
        }
        return [
            "status": status,
            "statusText": statusText,
            "httpVersion": "HTTP/1.1",
            "cookies": [Any](),
            "headers": record.responseHeaders.map { ["name": $0.name, "value": $0.value] },
            "content": content,
            "redirectURL": record.header("Location", in: record.responseHeaders) ?? "",
            "headersSize": -1,
            "bodySize": record.responseSize
        ]
    }

    // MARK: Charles JSON session (.chlsj)

    static func charles(_ record: HTTPRecord) -> [String: Any] {
        let url = record.url
        let scheme = url.scheme ?? "http"
        let total = (record.duration ?? 0) * 1000
        let wait = min((record.waitDuration ?? record.duration ?? 0) * 1000, total)
        let end = record.startedAt.addingTimeInterval(total / 1000)
        var path = url.path.isEmpty ? "/" : url.path
        if let query = url.query { path += "?\(query)" }
        var entry: [String: Any] = [
            "status": { if case .failed = record.state { return "FAILED" } else { return "COMPLETE" } }(),
            "method": record.method,
            "protocolVersion": "HTTP/1.1",
            "scheme": scheme,
            "host": url.host ?? "",
            "actualPort": url.port ?? (scheme == "https" ? 443 : 80),
            "path": url.path.isEmpty ? "/" : url.path,
            "query": url.query as Any? ?? NSNull(),
            "tunnel": false,
            "keptAlive": true,
            "webSocket": false,
            "clientAddress": "/\(record.clientAddress)",
            "times": [
                "start": isoDate.string(from: record.startedAt),
                "requestBegin": isoDate.string(from: record.startedAt),
                "requestComplete": isoDate.string(from: record.startedAt),
                "responseBegin": isoDate.string(from: record.startedAt.addingTimeInterval(wait / 1000)),
                "end": isoDate.string(from: end)
            ],
            "durations": ["total": rounded(total), "dns": NSNull(), "connect": NSNull(), "ssl": NSNull(),
                          "request": 0, "response": rounded(total - wait), "latency": rounded(wait)],
            "totalSize": record.requestBody.count + record.responseSize,
            "request": [
                "sizes": ["headers": -1, "body": record.requestBody.count],
                "mimeType": record.requestContentType as Any? ?? NSNull(),
                "charset": NSNull(),
                "contentEncoding": NSNull(),
                "header": ["firstLine": "\(record.method) \(path) HTTP/1.1",
                           "headers": record.requestHeaders.map { ["name": $0.name, "value": $0.value] }],
                "body": charlesBody(record.requestBody) as Any? ?? NSNull()
            ].compactNulls()
        ]
        if case .failed(let reason) = record.state {
            entry["errorMessage"] = reason
        } else {
            let status = record.statusCode ?? 0
            entry["response"] = [
                "status": status,
                "sizes": ["headers": -1, "body": record.responseSize],
                "mimeType": record.responseContentType as Any? ?? NSNull(),
                "charset": NSNull(),
                "contentEncoding": NSNull(),
                "header": ["firstLine": "HTTP/1.1 \(status) \(HTTPStatus.reason(status))",
                           "headers": record.responseHeaders.map { ["name": $0.name, "value": $0.value] }],
                "body": charlesBody(record.responseBody) as Any? ?? NSNull()
            ].compactNulls()
        }
        if let rule = record.overrideName { entry["notes"] = "Mocked by the Pigeon override “\(rule)”" }
        return entry
    }

    private static func charlesBody(_ data: Data) -> [String: Any]? {
        guard !data.isEmpty else { return nil }
        if let text = String(data: data, encoding: .utf8) { return ["text": text, "charset": "UTF-8", "decoded": true] }
        return ["encoded": data.base64EncodedString(), "decoded": true]
    }

    // MARK: CSV

    static func csv(_ records: [HTTPRecord], context: ExportContext) -> String {
        let header = ["Started", "Device", "App", "Method", "Status", "URL", "Host", "Path", "GraphQL operation",
                      "Duration (ms)", "Request size", "Response size", "Content-Type", "Override"]
        let rows = records.map { record -> [String] in
            let status: String = switch record.state {
            case .pending: "Pending"
            case .failed(let reason): "Failed: \(reason)"
            case .tunneled: "Not decrypted"
            case .completed: record.statusCode.map(String.init) ?? ""
            }
            return [
                isoDate.string(from: record.startedAt), context.deviceNames[record.id] ?? record.clientAddress,
                context.appNames[record.id] ?? "", record.method, status, record.url.absoluteString, record.host,
                record.url.path, record.graphQLOperation ?? "", record.duration.map { String(Int(($0 * 1000).rounded())) } ?? "",
                String(record.requestBody.count), String(record.responseSize), record.responseContentType ?? "",
                record.overrideName ?? ""
            ]
        }
        return ([header] + rows).map { $0.map(csvField).joined(separator: ",") }.joined(separator: "\r\n") + "\r\n"
    }

    private static func csvField(_ value: String) -> String {
        guard value.contains(where: { $0 == "," || $0 == "\"" || $0 == "\n" || $0 == "\r" }) else { return value }
        return "\"" + value.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }

    // MARK: Postman collection v2.1

    static func postman(_ records: [HTTPRecord], title: String) -> [String: Any] {
        var order: [String] = []
        var byHost: [String: [[String: Any]]] = [:]
        for record in records {
            if byHost[record.host] == nil { order.append(record.host) }
            byHost[record.host, default: []].append(postmanItem(record))
        }
        return [
            "info": [
                "_postman_id": UUID().uuidString.lowercased(),
                "name": title,
                "schema": "https://schema.getpostman.com/json/collection/v2.1.0/collection.json"
            ],
            "item": order.map { ["name": $0.isEmpty ? "Other" : $0, "item": byHost[$0] ?? []] }
        ]
    }

    private static func postmanItem(_ record: HTTPRecord) -> [String: Any] {
        let url = record.url
        var urlObject: [String: Any] = [
            "raw": url.absoluteString,
            "protocol": url.scheme ?? "https",
            "host": (url.host ?? "").split(separator: ".").map(String.init),
            "path": url.path.split(separator: "/").map(String.init)
        ]
        if let port = url.port { urlObject["port"] = String(port) }
        let query = FormEncoding.queryParameters(of: url)
        if !query.isEmpty { urlObject["query"] = query.map { ["key": $0.name, "value": $0.value] } }
        let headers = record.requestHeaders
            .filter { !["host", "content-length"].contains($0.name.lowercased()) }
            .map { ["key": $0.name, "value": $0.value] }
        var request: [String: Any] = ["method": record.method, "header": headers, "url": urlObject]
        if !record.requestBody.isEmpty {
            let text = String(data: record.requestBody, encoding: .utf8) ?? record.requestBody.base64EncodedString()
            var body: [String: Any] = ["mode": "raw", "raw": text]
            if record.requestContentType?.lowercased().contains("json") == true {
                body["options"] = ["raw": ["language": "json"]]
            }
            request["body"] = body
        }
        var item: [String: Any] = [
            "name": record.graphQLOperation.map { "\($0) (GraphQL)" } ?? "\(record.method) \(url.path.isEmpty ? "/" : url.path)",
            "request": request
        ]
        if record.state == .completed, let status = record.statusCode {
            var response: [String: Any] = [
                "name": record.overrideName.map { "Mocked by \($0)" } ?? "Captured by Pigeon",
                "originalRequest": request,
                "status": HTTPStatus.reason(status),
                "code": status,
                "header": record.responseHeaders.map { ["key": $0.name, "value": $0.value] },
                "body": String(data: record.responseBody, encoding: .utf8) ?? ""
            ]
            if record.responseContentType?.lowercased().contains("json") == true { response["_postman_previewlanguage"] = "json" }
            item["response"] = [response]
        }
        return item
    }

    // MARK: cURL

    static func curlScript(_ records: [HTTPRecord], title: String, now: Date) -> String {
        let clock = DateFormatter()
        clock.locale = Locale(identifier: "en_US_POSIX")
        clock.dateFormat = "HH:mm:ss"
        var lines = ["#!/bin/sh", "# \(title): \(records.count) call\(records.count == 1 ? "" : "s"), saved \(isoDate.string(from: now))", ""]
        for record in records {
            let status: String = switch record.state {
            case .completed: record.statusCode.map(String.init) ?? "—"
            case .failed(let reason): "failed: \(reason)"
            case .pending: "no answer yet"
            case .tunneled: "not decrypted"
            }
            var note = "# \(clock.string(from: record.startedAt)) · \(record.method) → \(status)"
            if let duration = record.duration { note += " · \(Int((duration * 1000).rounded())) ms" }
            if let rule = record.overrideName { note += " · mocked by “\(rule)”" }
            lines += [note, record.curlCommand, ""]
        }
        return lines.joined(separator: "\n")
    }

    // MARK: Helpers

    static let isoDate: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()

    private static func rounded(_ milliseconds: Double) -> Double { (max(0, milliseconds) * 1000).rounded() / 1000 }

    private static func json(_ object: Any) throws -> Data {
        try JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
    }
}

private extension Dictionary where Key == String, Value == Any {
    /// Drops the `body` key when it holds nothing, as Charles does for calls without a body.
    func compactNulls() -> [String: Any] {
        var copy = self
        if copy["body"] is NSNull { copy["body"] = nil }
        return copy
    }
}

/// The standard reason phrase for a status code.
public enum HTTPStatus {
    private static let phrases = [
        100: "Continue", 101: "Switching Protocols", 200: "OK", 201: "Created", 202: "Accepted", 204: "No Content",
        206: "Partial Content", 301: "Moved Permanently", 302: "Found", 303: "See Other", 304: "Not Modified",
        307: "Temporary Redirect", 308: "Permanent Redirect", 400: "Bad Request", 401: "Unauthorized", 403: "Forbidden",
        404: "Not Found", 405: "Method Not Allowed", 406: "Not Acceptable", 408: "Request Timeout", 409: "Conflict",
        410: "Gone", 412: "Precondition Failed", 413: "Content Too Large", 415: "Unsupported Media Type",
        422: "Unprocessable Content", 429: "Too Many Requests", 500: "Internal Server Error", 501: "Not Implemented",
        502: "Bad Gateway", 503: "Service Unavailable", 504: "Gateway Timeout"
    ]

    public static func reason(_ status: Int) -> String {
        if status == 0 { return "" }
        return phrases[status] ?? HTTPURLResponse.localizedString(forStatusCode: status).capitalized
    }
}
