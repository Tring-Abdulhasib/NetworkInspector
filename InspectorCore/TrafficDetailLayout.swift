import CoreGraphics
import Foundation

public struct TrafficDetailLayout: Codable, Equatable, Identifiable {
    public enum Part: String, Codable, CaseIterable, Identifiable, Sendable {
        case response, request, query, headers, timing, summary
        /// The request's body, headers and query parameters as tabs of one panel.
        case mergedRequest

        public var id: Self { self }

        public var title: String {
            switch self {
            case .response: "Response"
            case .request: "Request"
            case .query: "Query parameters"
            case .headers: "Headers"
            case .timing: "Timing"
            case .summary: "Call summary"
            case .mergedRequest: "Merged request"
            }
        }

    }

    public enum Placement: String, Codable, CaseIterable, Identifiable, Sendable {
        case left, full, right

        public var id: Self { self }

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

    /// How far across the pane the gap between the two columns sits.
    public static let columnSplitRange: ClosedRange<Double> = 0.3...0.7

    public let id: UUID
    public var name: String
    public private(set) var cards: [Card]
    public private(set) var columnSplit: Double

    public init(id: UUID = UUID(), name: String, cards: [Card], columnSplit: Double = 0.5) {
        self.id = id
        self.name = name
        var seen = Set<Part>()
        self.cards = cards.filter { seen.insert($0.part).inserted }
        self.columnSplit = Self.boundedSplit(columnSplit)
    }

    private enum CodingKeys: String, CodingKey { case id, name, cards, columnSplit }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init(id: try values.decode(UUID.self, forKey: .id),
                  name: try values.decode(String.self, forKey: .name),
                  cards: try values.decode([Card].self, forKey: .cards),
                  columnSplit: try values.decodeIfPresent(Double.self, forKey: .columnSplit) ?? 0.5)
    }

    public static func boundedSplit(_ split: Double) -> Double {
        split.isFinite ? min(max(split, columnSplitRange.lowerBound), columnSplitRange.upperBound) : 0.5
    }

    public mutating func setColumnSplit(_ split: Double) {
        columnSplit = Self.boundedSplit(split)
    }

    public func includes(_ part: Part) -> Bool {
        cards.contains { $0.part == part }
    }

    public func sections(showing availableParts: Set<Part> = Set(Part.allCases)) -> [Section] {
        Self.sections(of: cards.filter { availableParts.contains($0.part) })
    }

    private static func sections(of cards: [Card]) -> [Section] {
        var result: [Section] = []
        var columns: [Card] = []
        for card in cards {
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

    /// Where a dragged card would land, and the line or slot that shows it.
    public struct Drop: Equatable {
        public let part: Part
        public let placement: Placement
        /// A thin line between cards, or a taller slot when the card would fill an empty column.
        public let indicator: CGRect
        fileprivate let cards: [Card]

        /// The order of the cards after the drop.
        public var parts: [Part] { cards.map(\.part) }
    }

    /// The pane the cards are laid out in, in the same coordinates as their frames.
    public struct Pane: Equatable {
        public var minX: CGFloat
        public var width: CGFloat
        public var spacing: CGFloat

        public init(minX: CGFloat, width: CGFloat, spacing: CGFloat) {
            self.minX = minX
            self.width = max(1, width)
            self.spacing = spacing
        }
    }

    /// The share of the pane, either side of the column gap, that still means full width.
    public static let fullWidthBand: CGFloat = 0.1

    /// The x range a card at this placement covers.
    public func lane(_ placement: Placement, in pane: Pane) -> ClosedRange<CGFloat> {
        let leftWidth = max(0, (pane.width - pane.spacing) * CGFloat(columnSplit))
        switch placement {
        case .full: return pane.minX...(pane.minX + pane.width)
        case .left: return pane.minX...(pane.minX + leftWidth)
        case .right: return (pane.minX + leftWidth + pane.spacing)...(pane.minX + pane.width)
        }
    }

    /// The width a dragged card's center asks for: the side it is over, or full width around the column gap.
    public func placement(atCenter x: CGFloat, in pane: Pane) -> Placement {
        let fraction = (x - pane.minX) / pane.width
        let split = CGFloat(columnSplit)
        if fraction < split - Self.fullWidthBand { return .left }
        if fraction > split + Self.fullWidthBand { return .right }
        return .full
    }

    /// Where `part` lands when its center is at `centerX` and the pointer is at `y`. Frames are the cards' frames as
    /// rendered now; the dragged card's own frame is ignored, so the cards around it decide where it goes.
    public func drop(_ part: Part, centerX: CGFloat, y: CGFloat, frames: [Part: CGRect], pane: Pane) -> Drop? {
        guard var card = cards.first(where: { $0.part == part }) else { return nil }
        let placement = placement(atCenter: centerX, in: pane)
        card.placement = placement
        let others = cards.filter { $0.part != part }
        let lane = lane(placement, in: pane)
        let gap = pane.spacing / 2

        func line(_ y: CGFloat) -> CGRect {
            CGRect(x: lane.lowerBound, y: y - 2, width: lane.upperBound - lane.lowerBound, height: 4)
        }
        func slot(_ top: CGFloat) -> CGRect {
            CGRect(x: lane.lowerBound, y: top, width: lane.upperBound - lane.lowerBound, height: 48)
        }
        func result(_ order: [Card], _ indicator: CGRect) -> Drop {
            Drop(part: part, placement: placement, indicator: indicator, cards: order)
        }
        func inserting(at index: Int) -> [Card] {
            var order = others
            order.insert(card, at: min(max(index, 0), order.endIndex))
            return order
        }
        func offset(of part: Part) -> Int { others.firstIndex { $0.part == part } ?? others.endIndex }

        struct Region {
            let section: Section
            let frames: [Part: CGRect]
            let bounds: CGRect
            func lane(_ placement: Placement) -> [(card: Card, frame: CGRect)] {
                section.cards.filter { $0.placement == placement }.compactMap { card in frames[card.part].map { (card, $0) } }
            }
        }
        let regions: [Region] = Self.sections(of: others).compactMap { section in
            let visible = section.cards.reduce(into: [Part: CGRect]()) { $0[$1.part] = frames[$1.part] }
            guard let first = visible.values.first else { return nil }
            let bounds = visible.values.reduce(first) { $0.union($1) }
            return Region(section: section, frames: visible, bounds: bounds)
        }

        guard let regionIndex = regions.firstIndex(where: { y < $0.bounds.maxY + gap }) ?? regions.indices.last else {
            let top = frames[part]?.minY ?? 0
            return result([card], line(top - gap))
        }
        let region = regions[regionIndex]
        let previous = regionIndex > 0 ? regions[regionIndex - 1] : nil
        let next = regionIndex + 1 < regions.count ? regions[regionIndex + 1] : nil

        if region.section.isFullWidth {
            let full = region.section.cards[0]
            let frame = region.bounds
            let before = y < frame.midY
            let position = offset(of: full.part) + (before ? 0 : 1)
            guard placement != .full else {
                return result(inserting(at: position), line(before ? frame.minY - gap : frame.maxY + gap))
            }
            // A half-width card beside a full one joins the columns next to it, if there are any.
            if before, let previous, !previous.section.isFullWidth {
                let cardsInLane = previous.lane(placement)
                let indicator = cardsInLane.last.map { line($0.frame.maxY + gap) } ?? slot(previous.bounds.minY)
                return result(inserting(at: position), indicator)
            }
            if !before, let next, !next.section.isFullWidth {
                let cardsInLane = next.lane(placement)
                let indicator = cardsInLane.first.map { line($0.frame.minY - gap) } ?? slot(next.bounds.minY)
                return result(inserting(at: position), indicator)
            }
            return result(inserting(at: position), line(before ? frame.minY - gap : frame.maxY + gap))
        }

        // Columns: a full-width card splits them where the pointer is, keeping each column's order.
        guard placement != .full else {
            let above = region.section.cards.filter { (region.frames[$0.part]?.midY ?? .infinity) < y }
            let below = region.section.cards.filter { card in !above.contains { $0.part == card.part } }
            let start = offset(of: region.section.cards[0].part)
            var order = others
            order.replaceSubrange(start..<(start + region.section.cards.count), with: above + [card] + below)
            let edge: CGFloat
            if above.isEmpty {
                edge = region.bounds.minY - gap
            } else if below.isEmpty {
                edge = region.bounds.maxY + gap
            } else {
                edge = (above.compactMap { region.frames[$0.part]?.maxY }.max() ?? region.bounds.minY) + gap
            }
            return result(order, line(edge))
        }

        let cardsInLane = region.lane(placement)
        if let following = cardsInLane.first(where: { y < $0.frame.midY }) {
            return result(inserting(at: offset(of: following.card.part)), line(following.frame.minY - gap))
        }
        if let last = cardsInLane.last {
            return result(inserting(at: offset(of: last.card.part) + 1), line(last.frame.maxY + gap))
        }
        // An empty column belongs to this section even when the other column runs far below it.
        return result(inserting(at: offset(of: region.section.cards[0].part)), slot(region.bounds.minY))
    }

    /// Whether dropping here would change what the layout looks like. The order of cards in different columns
    /// of one section can change without moving anything.
    public func changes(_ drop: Drop) -> Bool {
        Self.arrangement(of: drop.cards) != Self.arrangement(of: cards)
    }

    private static func arrangement(of cards: [Card]) -> [[[Part]]] {
        sections(of: cards).map { section in
            Placement.allCases.map { placement in section.cards.filter { $0.placement == placement }.map(\.part) }
        }
    }

    public mutating func apply(_ drop: Drop) {
        guard Set(drop.cards.map(\.part)) == Set(cards.map(\.part)) else { return }
        // Keep heights resized since the drop was worked out.
        cards = drop.cards.map { dropped in
            guard var current = cards.first(where: { $0.part == dropped.part }) else { return dropped }
            current.placement = dropped.placement
            return current
        }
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
