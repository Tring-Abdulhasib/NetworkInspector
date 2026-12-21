import CoreGraphics
import Foundation

public struct TrafficDetailLayout: Codable, Equatable, Identifiable {
    public enum Part: String, Codable, CaseIterable, Identifiable, Sendable {
        case response, request, query, headers, timing, summary

        public var id: Self { self }

        public var title: String {
            switch self {
            case .response: "Response"
            case .request: "Request"
            case .query: "Query parameters"
            case .headers: "Headers"
            case .timing: "Timing"
            case .summary: "Call summary"
            }
        }

    }

    public enum Placement: String, Codable, CaseIterable, Identifiable, Sendable {
        case left, full, right

        public var id: Self { self }

        /// The outer quarters of the detail pane snap to half-width columns.
        public static func snap(at fraction: CGFloat) -> Self {
            if fraction <= 0.25 { return .left }
            if fraction >= 0.75 { return .right }
            return .full
        }

        public var title: String {
            switch self {
            case .left: "Left half"
            case .full: "Full width"
            case .right: "Right half"
            }
        }
    }

    public struct Card: Codable, Equatable, Identifiable {
        public static let heightRange = 120...960
        public let part: Part
        public fileprivate(set) var placement: Placement
        private var savedHeight: Int?

        public var id: Part { part }
        public var height: Int? {
            savedHeight.map { min(max($0, Self.heightRange.lowerBound), Self.heightRange.upperBound) }
        }

        public init(_ part: Part, placement: Placement = .full, height: Int? = nil) {
            self.part = part
            self.placement = placement
            savedHeight = height
        }

        fileprivate mutating func setHeight(_ height: Int?) {
            savedHeight = height
        }
    }

    /// A full-width card, or a run of cards arranged in two independent columns.
    public struct Section: Identifiable, Equatable {
        public let id: Part
        public let cards: [Card]
        public var isFullWidth: Bool { cards.first?.placement == .full }

        fileprivate init(first: Card, remaining: [Card] = []) {
            id = first.id
            cards = [first] + remaining
        }
    }

    public let id: UUID
    public var name: String
    public private(set) var cards: [Card]

    public init(id: UUID = UUID(), name: String, cards: [Card]) {
        self.id = id
        self.name = name
        var seen = Set<Part>()
        self.cards = cards.filter { seen.insert($0.part).inserted }
    }

    private enum CodingKeys: String, CodingKey { case id, name, cards }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init(id: try values.decode(UUID.self, forKey: .id),
                  name: try values.decode(String.self, forKey: .name),
                  cards: try values.decode([Card].self, forKey: .cards))
    }

    public func includes(_ part: Part) -> Bool {
        cards.contains { $0.part == part }
    }

    public func sections(showing availableParts: Set<Part> = Set(Part.allCases)) -> [Section] {
        var result: [Section] = []
        var columns: [Card] = []
        for card in cards where availableParts.contains(card.part) {
            if card.placement == .full {
                if let first = columns.first {
                    result.append(Section(first: first, remaining: Array(columns.dropFirst())))
                    columns.removeAll(keepingCapacity: true)
                }
                result.append(Section(first: card))
            } else {
                columns.append(card)
            }
        }
        if let first = columns.first {
            result.append(Section(first: first, remaining: Array(columns.dropFirst())))
        }
        return result
    }

    /// Finds the insertion point at a vertical position in the rendered detail pane.
    public func insertionAnchor(at y: CGFloat, for placement: Placement, frames: [Part: CGRect]) -> Part? {
        let regions = sections()
        for (index, region) in regions.enumerated() {
            let visible = region.cards.compactMap { card in frames[card.part].map { (card, $0) } }
            guard let top = visible.map({ $0.1.minY }).min(),
                  let bottom = visible.map({ $0.1.maxY }).max(), y <= bottom else { continue }
            if y <= top { return region.id }

            let lane = visible.filter { placement == .full || region.isFullWidth || $0.0.placement == placement }
            if let next = lane.filter({ y < $0.1.midY }).min(by: { $0.1.midY < $1.1.midY }) {
                return next.0.part
            }
            // An empty lane belongs to this section even when the other lane extends far below it.
            if lane.isEmpty { return region.id }
            return regions.dropFirst(index + 1).first?.id
        }
        return nil
    }

    /// Adds or moves a card at a drop target. A nil anchor means the end of the layout.
    @discardableResult
    public mutating func place(_ part: Part, at placement: Placement, before anchor: Part? = nil) -> Bool {
        let current = cards.firstIndex { $0.part == part }
        if part == anchor, let current {
            cards[current].placement = placement
            return true
        }
        guard anchor == nil || cards.contains(where: { $0.part == anchor }) else { return false }
        var card = current.map { cards.remove(at: $0) } ?? Card(part)
        card.placement = placement
        let destination = cards.firstIndex { $0.part == anchor } ?? cards.endIndex
        cards.insert(card, at: destination)
        return true
    }

    public mutating func resize(_ part: Part, height: Int?) {
        guard let index = cards.firstIndex(where: { $0.part == part }) else { return }
        cards[index].setHeight(height)
    }

    public mutating func remove(_ part: Part) {
        cards.removeAll { $0.part == part }
    }
}
