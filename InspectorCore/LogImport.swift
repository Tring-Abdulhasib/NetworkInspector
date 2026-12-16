import Foundation

/// Pigeon's own file: every detail of each call, so another Pigeon shows it exactly as captured.
public struct PigeonSession: Codable {
    public static let formatName = "pigeon-session"

    public var format = PigeonSession.formatName
    public var version = 1
    public var exportedAt: Date
    public var records: [StoredRecord]

    public init(records: [HTTPRecord], exportedAt: Date) {
        self.exportedAt = exportedAt
        self.records = records.map(StoredRecord.init)
    }

    public func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .millisecondsSince1970
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(self)
    }

    public static func decode(_ data: Data) throws -> PigeonSession {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .millisecondsSince1970
        return try decoder.decode(PigeonSession.self, from: data)
    }

    public struct StoredRecord: Codable {
        var id: UUID
        var startedAt: Date
        var clientAddress: String
        var origin: String?
        var originUDID: String?
        var originApp: String?
        var tunnelUserAgent: String?
        var method: String
        var url: URL
        var requestHeaders: [HeaderField]
        var requestBody: Data
        var graphQLOperation: String?
        var state: String
        var stateDetail: String?
        var statusCode: Int?
        var responseHeaders: [HeaderField]
        var responseBody: Data
        var responseSize: Int
        var duration: TimeInterval?
        var waitDuration: TimeInterval?
        var overrideName: String?

        init(_ record: HTTPRecord) {
            id = record.id
            startedAt = record.startedAt
            clientAddress = record.clientAddress
            switch record.localOrigin {
            case .simulator(let udid, let app): origin = "simulator"; originUDID = udid; originApp = app
            case .simulatorSystem: origin = "simulatorSystem"
            case .mac(let app): origin = "mac"; originApp = app
            case nil: break
            }
            tunnelUserAgent = record.tunnelUserAgent
            method = record.method
            url = record.url
            requestHeaders = record.requestHeaders
            requestBody = record.requestBody
            graphQLOperation = record.graphQLOperation
            switch record.state {
            case .pending: state = "pending"
            case .completed: state = "completed"
            case .failed(let reason): state = "failed"; stateDetail = reason
            case .tunneled(let reason): state = "tunneled"; stateDetail = reason
            }
            statusCode = record.statusCode
            responseHeaders = record.responseHeaders
            responseBody = record.responseBody
            responseSize = record.responseSize
            duration = record.duration
            waitDuration = record.waitDuration
            overrideName = record.overrideName
        }

        var record: HTTPRecord {
            var record = HTTPRecord(id: id, startedAt: startedAt, clientAddress: clientAddress, method: method, url: url,
                                    requestHeaders: requestHeaders, requestBody: requestBody, graphQLOperation: graphQLOperation)
            switch origin {
            case "simulator": record.localOrigin = .simulator(udid: originUDID ?? "", app: originApp)
            case "simulatorSystem": record.localOrigin = .simulatorSystem
            case "mac": record.localOrigin = .mac(app: originApp ?? "")
            default: break
            }
            record.tunnelUserAgent = tunnelUserAgent
            switch state {
            case "completed": record.state = .completed
            case "failed": record.state = .failed(stateDetail ?? "Failed")
            case "tunneled": record.state = .tunneled(stateDetail ?? "Not decrypted")
            default:
                // A call still waiting when the file was saved never gets its answer now.
                record.state = .failed("No answer when the file was saved")
            }
            record.statusCode = statusCode
            record.responseHeaders = responseHeaders
            record.responseBody = responseBody
            record.responseSize = responseSize
            record.duration = duration
            record.waitDuration = waitDuration
            record.overrideName = overrideName
            return record
        }
    }
}

/// Reads HAR, Charles JSON sessions and Pigeon sessions back into calls.
public enum LogImporter {

    public struct Result {
        public let format: LogFormat
        public let records: [HTTPRecord]
        /// Entries that could not be read, such as ones without a valid URL.
        public let skipped: Int
    }

    public enum ImportError: LocalizedError {
        case notJSON
        case unknownFormat
        case charlesBinary

        public var errorDescription: String? {
            switch self {
            case .notJSON, .unknownFormat:
                "This file isn’t a HAR, Charles JSON session (.chlsj) or Pigeon session."
            case .charlesBinary:
                "This is a Charles binary session (.chls). In Charles, choose File › Export Session… and save it as HAR or JSON Session, then open that file here."
            }
        }
    }

    /// Reads a file. Calls from HAR and Charles files are listed under the file's name, as one device.
    public static func read(_ data: Data, fileName: String) throws -> Result {
        if fileName.lowercased().hasSuffix(".chls") { throw ImportError.charlesBinary }
        guard let json = try? JSONSerialization.jsonObject(with: data) else { throw ImportError.notJSON }
        let device = "file:\(fileName)"
        if let object = json as? [String: Any] {
            if object["format"] as? String == PigeonSession.formatName {
                let session = try PigeonSession.decode(data)
                return Result(format: .pigeon, records: session.records.map(\.record), skipped: 0)
            }
            if let log = object["log"] as? [String: Any], let entries = log["entries"] as? [[String: Any]] {
                let records = entries.compactMap { harRecord($0, device: device) }
                return Result(format: .har, records: records, skipped: entries.count - records.count)
            }
        }
        if let entries = json as? [[String: Any]], entries.allSatisfy({ $0["method"] != nil && $0["host"] != nil }) {
            let records = entries.compactMap { charlesRecord($0, device: device) }
            return Result(format: .charles, records: records, skipped: entries.count - records.count)
        }
        throw ImportError.unknownFormat
    }

    // MARK: HAR

    static func harRecord(_ entry: [String: Any], device: String) -> HTTPRecord? {
        guard let request = entry["request"] as? [String: Any],
              let urlText = request["url"] as? String, let url = URL(string: urlText), url.host != nil
        else { return nil }
        let method = (request["method"] as? String) ?? "GET"
        var requestBody = Data()
        if let postData = request["postData"] as? [String: Any], let text = postData["text"] as? String {
            requestBody = (postData["_encoding"] as? String == "base64" ? Data(base64Encoded: text) : nil) ?? Data(text.utf8)
        }
        var record = HTTPRecord(
            startedAt: (entry["startedDateTime"] as? String).flatMap(parseDate) ?? Date(),
            clientAddress: device, method: method, url: url,
            requestHeaders: fields(request["headers"]), requestBody: requestBody,
            graphQLOperation: GraphQL.operationName(url: url, body: requestBody)
        )
        let response = entry["response"] as? [String: Any] ?? [:]
        let status = number(response["status"]).map(Int.init) ?? 0
        record.responseHeaders = fields(response["headers"])
        if let content = response["content"] as? [String: Any] {
            if let text = content["text"] as? String {
                record.responseBody = (content["encoding"] as? String == "base64" ? Data(base64Encoded: text) : nil) ?? Data(text.utf8)
            }
            record.responseSize = number(content["size"]).map { max(Int($0), record.responseBody.count) } ?? record.responseBody.count
        }
        if status > 0 {
            record.state = .completed
            record.statusCode = status
        } else {
            let reason = (response["statusText"] as? String).flatMap { $0.isEmpty ? nil : $0 }
            record.state = .failed(reason ?? (response["_error"] as? String) ?? "No response")
        }
        if let time = number(entry["time"]), time >= 0 { record.duration = time / 1000 }
        if let timings = entry["timings"] as? [String: Any] {
            let before = ["blocked", "dns", "connect", "send", "wait"].compactMap { number(timings[$0]) }.filter { $0 > 0 }
            if !before.isEmpty { record.waitDuration = before.reduce(0, +) / 1000 }
        }
        record.overrideName = entry["_override"] as? String
        return record
    }

    // MARK: Charles

    static func charlesRecord(_ entry: [String: Any], device: String) -> HTTPRecord? {
        guard let host = entry["host"] as? String else { return nil }
        let scheme = entry["scheme"] as? String ?? "https"
        var components = URLComponents()
        components.scheme = scheme
        components.host = host
        if let port = number(entry["actualPort"]).map(Int.init), port != (scheme == "https" ? 443 : 80) { components.port = port }
        components.percentEncodedPath = entry["path"] as? String ?? "/"
        if let query = entry["query"] as? String, !query.isEmpty { components.percentEncodedQuery = query }
        guard let url = components.url else { return nil }

        let request = entry["request"] as? [String: Any] ?? [:]
        let requestBody = charlesBody(request["body"])
        let times = entry["times"] as? [String: Any] ?? [:]
        var record = HTTPRecord(
            startedAt: (times["start"] as? String).flatMap(parseDate) ?? Date(),
            clientAddress: device, method: entry["method"] as? String ?? "GET", url: url,
            requestHeaders: fields((request["header"] as? [String: Any])?["headers"]), requestBody: requestBody,
            graphQLOperation: GraphQL.operationName(url: url, body: requestBody)
        )
        if let response = entry["response"] as? [String: Any], let status = number(response["status"]).map(Int.init), status > 0 {
            record.state = .completed
            record.statusCode = status
            record.responseHeaders = fields((response["header"] as? [String: Any])?["headers"])
            record.responseBody = charlesBody(response["body"])
            let size = number((response["sizes"] as? [String: Any])?["body"]).map(Int.init) ?? 0
            record.responseSize = max(size, record.responseBody.count)
        } else {
            record.state = .failed(entry["errorMessage"] as? String ?? "No response")
        }
        if let durations = entry["durations"] as? [String: Any] {
            if let total = number(durations["total"]) { record.duration = total / 1000 }
            if let latency = number(durations["latency"]) { record.waitDuration = latency / 1000 }
        }
        return record
    }

    private static func charlesBody(_ value: Any?) -> Data {
        guard let body = value as? [String: Any] else { return Data() }
        if let text = body["text"] as? String { return Data(text.utf8) }
        if let encoded = body["encoded"] as? String { return Data(base64Encoded: encoded) ?? Data() }
        return Data()
    }

    // MARK: Helpers

    private static func fields(_ value: Any?) -> [HeaderField] {
        (value as? [[String: Any]] ?? []).compactMap { field in
            guard let name = field["name"] as? String else { return nil }
            // HTTP/2 captures list pseudo-headers such as `:authority`; they are not real headers.
            if name.hasPrefix(":") { return nil }
            return HeaderField(name: name, value: field["value"] as? String ?? "")
        }
    }

    private static func number(_ value: Any?) -> Double? {
        if let number = value as? NSNumber { return number.doubleValue }
        if let text = value as? String { return Double(text) }
        return nil
    }

    static func parseDate(_ text: String) -> Date? {
        if let date = LogExporter.isoDate.date(from: text) { return date }
        let plain = ISO8601DateFormatter()
        if let date = plain.date(from: text) { return date }
        // Charles writes `2026-12-16T10:43:01.123+00:00`; some tools add more fraction digits.
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        for format in ["yyyy-MM-dd'T'HH:mm:ss.SSSXXXXX", "yyyy-MM-dd'T'HH:mm:ss.SSSSSSXXXXX", "yyyy-MM-dd'T'HH:mm:ssXXXXX"] {
            formatter.dateFormat = format
            if let date = formatter.date(from: text) { return date }
        }
        return nil
    }
}
