import Foundation

/// A name and value shown as one row of a key/value table.
public struct KeyValue: Equatable, Sendable {
    public let name: String
    public let value: String

    public init(_ name: String, _ value: String) {
        self.name = name
        self.value = value
    }

    /// Rows as a pretty JSON object; a name that repeats becomes an array of its values.
    public static func jsonObjectString(_ rows: [KeyValue]) -> String? {
        guard !rows.isEmpty else { return nil }
        var object: [String: Any] = [:]
        for row in rows {
            switch object[row.name] {
            case nil: object[row.name] = row.value
            case let list as [String]: object[row.name] = list + [row.value]
            case let single as String: object[row.name] = [single, row.value]
            default: break
            }
        }
        guard let data = try? JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
        else { return nil }
        return String(data: data, encoding: .utf8)
    }
}

/// The ways a body can be shown. Which ones apply depends on the content.
public enum BodyFormat: String, CaseIterable, Sendable {
    /// Decoded key/value rows: form fields, or JSON flattened to paths such as `data.items[0].id`.
    case table = "Table"
    /// Form fields decoded, one `name = value` per line: easy to read and copy.
    case decoded = "Decoded"
    /// Pretty-printed JSON.
    case json = "JSON"
    case image = "Image"
    /// The body exactly as sent.
    case raw = "Raw"
    /// Offset, hex bytes and ASCII, for binary or unusual encodings.
    case hex = "Hex"
}

/// Works out what a body contains and renders it in each format.
public struct BodyContent: Sendable {
    public let data: Data
    public let contentType: String?

    /// The decoded form fields, when the body is `application/x-www-form-urlencoded` or looks like it.
    public let formFields: [KeyValue]?
    /// The parsed JSON object or array, when the body is JSON.
    private let jsonBox: SendableBox?
    public let text: String?

    public var isJSON: Bool { jsonBox != nil }

    public init(data: Data, contentType: String?) {
        self.data = data
        self.contentType = contentType
        let text = String(data: data, encoding: .utf8)
        self.text = text
        if let object = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]),
           object is [Any] || object is [String: Any] {
            jsonBox = SendableBox(value: object)
        } else {
            jsonBox = nil
        }
        let declaredForm = contentType?.lowercased().contains("x-www-form-urlencoded") == true
        if jsonBox == nil, let text, declaredForm || FormEncoding.looksLikeForm(text) {
            formFields = FormEncoding.parse(text)
        } else {
            formFields = nil
        }
    }

    public var isImage: Bool { contentType?.lowercased().hasPrefix("image/") == true }

    /// The formats that make sense for this body, best first.
    public var availableFormats: [BodyFormat] {
        if data.isEmpty { return [] }
        if isImage { return [.image, .hex] }
        if isJSON { return [.json, .table, .raw, .hex] }
        if formFields != nil { return [.table, .decoded, .raw, .hex] }
        if text != nil { return [.raw, .hex] }
        return [.hex]
    }

    /// Key/value rows for the Table format.
    public var tableRows: [KeyValue] {
        if let formFields { return formFields }
        if let jsonBox { return JSONFlattener.flatten(jsonBox.value) }
        return []
    }

    public func text(for format: BodyFormat) -> String? {
        switch format {
        case .table, .decoded:
            return tableRows.map { "\($0.name) = \($0.value)" }.joined(separator: "\n")
        case .json:
            guard let jsonBox,
                  let pretty = try? JSONSerialization.data(withJSONObject: jsonBox.value, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
            else { return text }
            return String(data: pretty, encoding: .utf8)
        case .raw:
            return text
        case .hex:
            return HexDump.render(data)
        case .image:
            return nil
        }
    }

    /// The table rows as a JSON object, for pasting into tools or tests.
    public var tableAsJSON: String? { KeyValue.jsonObjectString(tableRows) }
}

/// Wraps a JSONSerialization result so `BodyContent` can be `Sendable`: it only holds immutable
/// property-list values.
struct SendableBox: @unchecked Sendable {
    let value: Any
}

public enum FormEncoding {
    /// Splits `a=1&b=two%20words` into decoded fields, keeping order and duplicates. `+` means a space.
    public static func parse(_ text: String) -> [KeyValue] {
        text.split(separator: "&", omittingEmptySubsequences: true).map { pair in
            let parts = pair.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
            let name = decode(String(parts[0]))
            let value = parts.count > 1 ? decode(String(parts[1])) : ""
            return KeyValue(name, value)
        }
    }

    /// The query string of a URL as fields, decoded the same way as a form body.
    public static func queryParameters(of url: URL) -> [KeyValue] {
        guard let query = URLComponents(url: url, resolvingAgainstBaseURL: false)?.percentEncodedQuery, !query.isEmpty
        else { return [] }
        return parse(query)
    }

    /// True for text shaped like `name=value&name=value` with no spaces or line breaks, so a form body sent
    /// without the right Content-Type is still shown as a table.
    public static func looksLikeForm(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.contains("="), !trimmed.contains(where: { $0 == " " || $0.isNewline }) else { return false }
        return trimmed.split(separator: "&").allSatisfy { $0.contains("=") && !$0.hasPrefix("=") }
    }

    static func decode(_ component: String) -> String {
        let spaced = component.replacingOccurrences(of: "+", with: " ")
        return spaced.removingPercentEncoding ?? spaced
    }
}

public enum JSONFlattener {
    /// Turns nested JSON into rows of paths and leaf values: `user.name`, `items[0].id`.
    public static func flatten(_ json: Any) -> [KeyValue] {
        var rows: [KeyValue] = []
        walk(json, path: "", into: &rows)
        return rows
    }

    private static func walk(_ value: Any, path: String, into rows: inout [KeyValue]) {
        switch value {
        case let object as [String: Any]:
            if object.isEmpty { rows.append(KeyValue(path.isEmpty ? "(root)" : path, "{}")); return }
            for key in object.keys.sorted() {
                walk(object[key]!, path: path.isEmpty ? key : "\(path).\(key)", into: &rows)
            }
        case let array as [Any]:
            if array.isEmpty { rows.append(KeyValue(path.isEmpty ? "(root)" : path, "[]")); return }
            for (index, element) in array.enumerated() {
                walk(element, path: "\(path)[\(index)]", into: &rows)
            }
        default:
            rows.append(KeyValue(path.isEmpty ? "(root)" : path, describe(value)))
        }
    }

    private static func describe(_ value: Any) -> String {
        switch value {
        case is NSNull: return "null"
        case let number as NSNumber:
            // JSONSerialization returns booleans as NSNumber; tell them apart from 0 and 1.
            if CFGetTypeID(number) == CFBooleanGetTypeID() { return number.boolValue ? "true" : "false" }
            return number.stringValue
        case let string as String: return string
        default: return "\(value)"
        }
    }
}

public enum HexDump {
    /// Longer bodies are cut: a hex dump of megabytes is unreadable and slow to show.
    public static let byteLimit = 64 * 1024

    /// Classic `offset  hex bytes  |ascii|` rows, 16 bytes each.
    public static func render(_ data: Data) -> String {
        let bytes = [UInt8](data.prefix(byteLimit))
        var lines: [String] = []
        lines.reserveCapacity(bytes.count / 16 + 2)
        var offset = 0
        while offset < bytes.count {
            let row = bytes[offset..<min(offset + 16, bytes.count)]
            var hex = row.map { String(format: "%02x", $0) }
            hex += Array(repeating: "  ", count: 16 - row.count)
            let left = hex[0..<8].joined(separator: " ")
            let right = hex[8..<16].joined(separator: " ")
            let ascii = String(row.map { (0x20...0x7e).contains($0) ? Character(UnicodeScalar($0)) : "." })
            lines.append(String(format: "%08x  ", offset) + left + "  " + right + "  |" + ascii + "|")
            offset += 16
        }
        if data.count > byteLimit {
            lines.append("… first \(byteLimit / 1024) KB of \(ByteCountFormatter.string(fromByteCount: Int64(data.count), countStyle: .file)) shown")
        }
        return lines.joined(separator: "\n")
    }
}
