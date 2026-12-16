import Foundation

/// The URL path hierarchy for one host. Intermediate segments are folders and captured calls are leaves.
public struct TrafficPathTree {
    public struct Call {
        public let record: HTTPRecord
        public let title: String
    }

    public final class Folder: Identifiable {
        public struct ID: Hashable {
            public let baseURL: String
            public let path: Substring
        }

        public let id: ID
        public let title: String
        public fileprivate(set) var calls: [Call] = []
        public fileprivate(set) var callCount = 0
        fileprivate var children: [Substring: Folder] = [:]

        fileprivate init(id: ID, title: String) {
            self.id = id
            self.title = title
        }

        public var folders: [Folder] {
            children.values.sorted { lhs, rhs in
                let order = lhs.title.localizedStandardCompare(rhs.title)
                return order == .orderedSame ? lhs.id.path < rhs.id.path : order == .orderedAscending
            }
        }

        public var descendantIDs: [ID] {
            var pending = Array(children.values)
            var ids: [ID] = []
            while let folder = pending.popLast() {
                ids.append(folder.id)
                pending.append(contentsOf: folder.children.values)
            }
            return ids
        }

        fileprivate func child(_ segment: Substring, path: Substring) -> Folder {
            if let folder = children[segment] { return folder }
            let folder = Folder(id: ID(baseURL: id.baseURL, path: path), title: TrafficPathTree.title(for: segment))
            children[segment] = folder
            return folder
        }
    }

    private let root: Folder
    public var folders: [Folder] { root.folders }
    public var calls: [Call] { root.calls }

    public init(baseURL: String, records: [HTTPRecord]) {
        root = Folder(id: Folder.ID(baseURL: baseURL, path: ""), title: "")
        for record in records {
            let encoded = URLComponents(url: record.url, resolvingAgainstBaseURL: true)?.percentEncodedPath ?? record.url.path
            let path = encoded.hasPrefix("/") ? encoded : "/" + encoded
            // Split the encoded path so an escaped slash stays in its own segment.
            let segments = path.split(separator: "/", omittingEmptySubsequences: false).dropFirst()
            let hasTrailingSlash = path.hasSuffix("/") && segments.count > 1
            let endpoint = hasTrailingSlash ? segments.dropLast() : segments

            var folder = root
            for segment in endpoint.dropLast() {
                folder = folder.child(segment, path: path[..<segment.endIndex])
                folder.callCount += 1
            }
            let title = Self.title(for: endpoint.last ?? "") + (hasTrailingSlash ? "/" : "")
            folder.calls.append(Call(record: record, title: title))
        }
    }

    public var folderIDs: [Folder.ID] { root.descendantIDs }

    private static func title(for segment: Substring) -> String {
        segment.isEmpty ? "/" : (segment.removingPercentEncoding ?? String(segment))
    }
}
