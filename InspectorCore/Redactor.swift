import Foundation

/// Hides secrets in a call before it is saved to a file someone else may read: auth headers, cookies, and
/// tokens or passwords in the query string, form fields and JSON bodies.
public enum Redactor {
    public static let placeholder = "redacted"

    private static let secretHeaders: Set<String> = [
        "authorization", "proxy-authorization", "x-api-key", "api-key", "apikey", "x-auth-token",
        "x-access-token", "x-csrf-token", "x-xsrf-token", "x-amz-security-token"
    ]
    /// A name containing one of these is a secret: `access_token`, `X-Session-Id`, `client_secret`.
    private static let secretWords = [
        "token", "secret", "password", "passwd", "apikey", "api_key", "api-key", "sessionid", "session_id",
        "session-id", "signature", "credential", "authorization"
    ]
    /// Names that are secrets only when they are the whole name.
    private static let secretNames: Set<String> = ["key", "sig", "jwt", "sid", "otp", "auth"]

    public static func isSecret(name: String) -> Bool {
        let name = name.lowercased()
        return secretHeaders.contains(name) || secretNames.contains(name) || secretWords.contains { name.contains($0) }
    }

    public static func redact(_ record: HTTPRecord) -> HTTPRecord {
        var record = record
        record.url = redact(url: record.url)
        record.requestHeaders = redact(headers: record.requestHeaders)
        record.responseHeaders = redact(headers: record.responseHeaders)
        record.requestBody = redact(body: record.requestBody, contentType: record.requestContentType)
        record.responseBody = redact(body: record.responseBody, contentType: record.responseContentType)
        return record
    }

    public static func redact(headers: [HeaderField]) -> [HeaderField] {
        headers.map { header in
            switch header.name.lowercased() {
            case "cookie":
                // Keep the cookie names, which help when reading a log, and hide every value.
                let pairs = header.value.split(separator: ";").map { pair -> String in
                    let name = pair.split(separator: "=", maxSplits: 1).first.map(String.init) ?? ""
                    return "\(name.trimmingCharacters(in: .whitespaces))=\(placeholder)"
                }
                return HeaderField(name: header.name, value: pairs.joined(separator: "; "))
            case "set-cookie":
                // `name=value; Path=/; HttpOnly`: hide the value, keep the attributes.
                var parts = header.value.split(separator: ";", omittingEmptySubsequences: false).map(String.init)
                if let first = parts.first {
                    let name = first.split(separator: "=", maxSplits: 1).first.map(String.init) ?? ""
                    parts[0] = "\(name)=\(placeholder)"
                }
                return HeaderField(name: header.name, value: parts.joined(separator: ";"))
            default:
                return isSecret(name: header.name) ? HeaderField(name: header.name, value: placeholder) : header
            }
        }
    }

    public static func redact(url: URL) -> URL {
        guard var components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let items = components.percentEncodedQueryItems, items.contains(where: { isSecret(name: $0.name) })
        else { return url }
        components.percentEncodedQueryItems = items.map {
            isSecret(name: $0.name) ? URLQueryItem(name: $0.name, value: placeholder) : $0
        }
        return components.url ?? url
    }

    public static func redact(body: Data, contentType: String?) -> Data {
        guard !body.isEmpty else { return body }
        let type = contentType?.lowercased() ?? ""
        if type.contains("x-www-form-urlencoded"), let text = String(data: body, encoding: .utf8) {
            let fields = text.split(separator: "&", omittingEmptySubsequences: false).map { field -> String in
                let parts = field.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
                let name = String(parts[0])
                let decoded = name.removingPercentEncoding ?? name
                return isSecret(name: decoded) ? "\(name)=\(placeholder)" : String(field)
            }
            return Data(fields.joined(separator: "&").utf8)
        }
        guard let first = body.first(where: { ![0x20, 0x0A, 0x0D, 0x09].contains($0) }), first == UInt8(ascii: "{") || first == UInt8(ascii: "["),
              let json = try? JSONSerialization.jsonObject(with: body, options: [.fragmentsAllowed])
        else { return body }
        var changed = false
        let cleaned = redact(json: json, changed: &changed)
        guard changed, let data = try? JSONSerialization.data(withJSONObject: cleaned, options: [.withoutEscapingSlashes, .sortedKeys])
        else { return body }
        return data
    }

    private static func redact(json: Any, changed: inout Bool) -> Any {
        if let object = json as? [String: Any] {
            var result: [String: Any] = [:]
            for (key, value) in object {
                if isSecret(name: key), value is String || value is NSNumber {
                    result[key] = placeholder
                    changed = true
                } else {
                    result[key] = redact(json: value, changed: &changed)
                }
            }
            return result
        }
        if let array = json as? [Any] { return array.map { redact(json: $0, changed: &changed) } }
        return json
    }
}
