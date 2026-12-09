import Foundation

/// Finds the GraphQL operation name of a call. Every GraphQL call goes to the same URL, so the operation
/// name is what tells them apart, in the list and in override rules.
public enum GraphQL {

    public static func operationName(url: URL, body: Data) -> String? {
        // GET requests (including Apollo persisted queries) carry it in the query string.
        if let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems {
            if let name = items.first(where: { $0.name == "operationName" })?.value, !name.isEmpty {
                return name
            }
            if let query = items.first(where: { $0.name == "query" })?.value, let name = nameFromDocument(query) {
                return name
            }
        }

        guard !body.isEmpty, let json = try? JSONSerialization.jsonObject(with: body) else { return nil }
        if let object = json as? [String: Any] {
            return name(in: object)
        }
        if let batch = json as? [[String: Any]] {
            let names = batch.compactMap(name(in:))
            return names.isEmpty ? nil : names.joined(separator: ", ")
        }
        return nil
    }

    private static func name(in object: [String: Any]) -> String? {
        if let name = object["operationName"] as? String, !name.isEmpty { return name }
        if let query = object["query"] as? String { return nameFromDocument(query) }
        return nil
    }

    /// `query Foo(...)` / `mutation Foo` / `subscription Foo` → `Foo`.
    static func nameFromDocument(_ document: String) -> String? {
        let pattern = #"\b(query|mutation|subscription)\s+([_A-Za-z][_0-9A-Za-z]*)"#
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: document, range: NSRange(document.startIndex..., in: document)),
              let range = Range(match.range(at: 2), in: document) else { return nil }
        return String(document[range])
    }
}
