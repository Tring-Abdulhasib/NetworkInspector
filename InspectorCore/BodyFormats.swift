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
    /// JSON as a folding outline of keys and values.
    case tree = "Tree"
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
        if isJSON { return [.tree, .json, .table, .raw, .hex] }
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
        case .json, .tree:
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

    /// The JSON as an outline, for the Tree format.
    public var jsonTree: [JSONNode] {
        guard let jsonBox else { return [] }
        var builder = JSONNode.Builder()
        return builder.children(of: jsonBox.value, depth: 0, path: "")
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

/// Fast single-pass UTF-8 JSON tokenizer producing UTF-16 ranges (`NSRange`-compatible) for syntax coloring.
public enum JSONSyntaxHighlighter {
    public enum TokenKind: Sendable, Equatable {
        case key
        case string
        case number
        case literal
    }

    public struct Token: Sendable, Equatable {
        public let location: Int
        public let length: Int
        public let kind: TokenKind

        public init(location: Int, length: Int, kind: TokenKind) {
            self.location = location
            self.length = length
            self.kind = kind
        }
    }

    /// Collects all syntax tokens in `text`. Useful for tests or callers needing random-access spans.
    public static func tokenize(_ text: String) -> [Token] {
        var tokens: [Token] = []
        forEachToken(in: text) { location, length, kind in
            tokens.append(Token(location: location, length: length, kind: kind))
        }
        return tokens
    }

    /// Visits every JSON syntax token in `text`, yielding `(utf16Location, utf16Length, kind)`.
    public static func forEachToken(in text: String, _ body: (Int, Int, TokenKind) -> Void) {
        let didUseContiguous = text.utf8.withContiguousStorageIfAvailable { buffer in
            scan(buffer, body)
        } != nil
        if !didUseContiguous {
            let bytes = Array(text.utf8)
            bytes.withUnsafeBufferPointer { buffer in
                scan(buffer, body)
            }
        }
    }

    private static func scan(_ bytes: UnsafeBufferPointer<UInt8>, _ body: (Int, Int, TokenKind) -> Void) {
        let count = bytes.count
        var index = 0
        var utf16Offset = 0

        while index < count {
            let byte = bytes[index]
            if byte == 0x22 { // '"'
                let startU16 = utf16Offset
                index += 1
                utf16Offset += 1
                while index < count {
                    let current = bytes[index]
                    index += 1
                    utf16Offset += utf16Increment(for: current)
                    if current == 0x5C { // '\'
                        if index < count {
                            utf16Offset += utf16Increment(for: bytes[index])
                            index += 1
                        }
                        continue
                    }
                    if current == 0x22 {
                        break
                    }
                }
                var lookahead = index
                while lookahead < count {
                    let ws = bytes[lookahead]
                    if ws == 0x20 || ws == 0x09 || ws == 0x0A || ws == 0x0D {
                        lookahead += 1
                    } else {
                        break
                    }
                }
                let isKey = lookahead < count && bytes[lookahead] == 0x3A // ':'
                body(startU16, utf16Offset - startU16, isKey ? .key : .string)
            } else if (byte >= 0x30 && byte <= 0x39)
                        || (byte == 0x2D && index + 1 < count && bytes[index + 1] >= 0x30 && bytes[index + 1] <= 0x39) {
                let startU16 = utf16Offset
                index += 1
                utf16Offset += 1
                while index < count {
                    let c = bytes[index]
                    if (c >= 0x30 && c <= 0x39) || c == 0x2E || c == 0x65 || c == 0x45 || c == 0x2B || c == 0x2D {
                        index += 1
                        utf16Offset += 1
                    } else {
                        break
                    }
                }
                body(startU16, utf16Offset - startU16, .number)
            } else if let keywordLength = matchLiteral(in: bytes, at: index) {
                body(utf16Offset, keywordLength, .literal)
                index += keywordLength
                utf16Offset += keywordLength
            } else {
                index += 1
                utf16Offset += utf16Increment(for: byte)
            }
        }
    }

    @inline(__always)
    private static func utf16Increment(for byte: UInt8) -> Int {
        if byte < 0x80 { return 1 }
        if (byte & 0xC0) == 0x80 { return 0 }
        return byte >= 0xF0 ? 2 : 1
    }

    @inline(__always)
    private static func isIdentifierByte(_ byte: UInt8) -> Bool {
        (byte >= 0x61 && byte <= 0x7A) || (byte >= 0x41 && byte <= 0x5A) || (byte >= 0x30 && byte <= 0x39) || byte == 0x5F
    }

    private static func matchLiteral(in bytes: UnsafeBufferPointer<UInt8>, at index: Int) -> Int? {
        let count = bytes.count
        guard index == 0 || !isIdentifierByte(bytes[index - 1]) else { return nil }
        let byte = bytes[index]
        let length: Int
        let matches: Bool
        switch byte {
        case 0x74 where index + 4 <= count: // "true"
            length = 4
            matches = bytes[index + 1] == 0x72 && bytes[index + 2] == 0x75 && bytes[index + 3] == 0x65
        case 0x66 where index + 5 <= count: // "false"
            length = 5
            matches = bytes[index + 1] == 0x61 && bytes[index + 2] == 0x6C && bytes[index + 3] == 0x73 && bytes[index + 4] == 0x65
        case 0x6E where index + 4 <= count: // "null"
            length = 4
            matches = bytes[index + 1] == 0x75 && bytes[index + 2] == 0x6C && bytes[index + 3] == 0x6C
        default:
            return nil
        }
        guard matches else { return nil }
        let end = index + length
        guard end == count || !isIdentifierByte(bytes[end]) else { return nil }
        return length
    }
}

/// One key or array item of a JSON body, for the Tree format.
public struct JSONNode: Identifiable, Sendable, Equatable {
    public enum Kind: Sendable { case object, array, string, number, literal }

    public let id: Int
    public let key: String
    /// `data.items[0].id`, for copying.
    public let path: String
    public let kind: Kind
    /// The value as shown: `"text"`, `42`, `true`, `null`, or `{ 3 fields }` / `[ 12 items ]` for containers.
    public let value: String
    public let depth: Int
    public let children: [JSONNode]?

    /// Builds at most `limit` nodes, so a huge body can't stall the window; the rest is cut.
    struct Builder {
        static let limit = 20_000
        var next = 0

        mutating func children(of value: Any, depth: Int, path: String) -> [JSONNode] {
            if let object = value as? [String: Any] {
                return object.keys.sorted().compactMap { key in
                    node(key: key, path: path.isEmpty ? key : "\(path).\(key)", value: object[key]!, depth: depth)
                }
            }
            if let array = value as? [Any] {
                return array.enumerated().compactMap { index, item in
                    node(key: "[\(index)]", path: "\(path)[\(index)]", value: item, depth: depth)
                }
            }
            return []
        }

        private mutating func node(key: String, path: String, value: Any, depth: Int) -> JSONNode? {
            guard next < Self.limit else { return nil }
            let id = next
            next += 1
            if let object = value as? [String: Any] {
                return JSONNode(id: id, key: key, path: path, kind: .object,
                                value: "{ \(object.count) field\(object.count == 1 ? "" : "s") }", depth: depth,
                                children: children(of: object, depth: depth + 1, path: path))
            }
            if let array = value as? [Any] {
                return JSONNode(id: id, key: key, path: path, kind: .array,
                                value: "[ \(array.count) item\(array.count == 1 ? "" : "s") ]", depth: depth,
                                children: children(of: array, depth: depth + 1, path: path))
            }
            if let string = value as? String {
                return JSONNode(id: id, key: key, path: path, kind: .string, value: "\"\(string)\"", depth: depth, children: nil)
            }
            if value is NSNull { return JSONNode(id: id, key: key, path: path, kind: .literal, value: "null", depth: depth, children: nil) }
            if let number = value as? NSNumber {
                if CFGetTypeID(number) == CFBooleanGetTypeID() {
                    return JSONNode(id: id, key: key, path: path, kind: .literal, value: number.boolValue ? "true" : "false", depth: depth, children: nil)
                }
                return JSONNode(id: id, key: key, path: path, kind: .number, value: number.stringValue, depth: depth, children: nil)
            }
            return JSONNode(id: id, key: key, path: path, kind: .literal, value: String(describing: value), depth: depth, children: nil)
        }
    }
}
