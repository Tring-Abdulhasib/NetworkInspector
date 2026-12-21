import AppKit
import CodeEditor
import InspectorCore
import SwiftUI

/// The call header and actions, followed by panels in the active detail layout.
struct RecordDetailView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var panelGeometry
    let record: HTTPRecord
    /// The response being edited in place, until Override saves it or Cancel drops it. Kept non-optional:
    /// a binding unwrapped from an optional crashes when the editor closes and sets it to nil.
    @State private var overrideDraft = OverrideDraft(statusCode: 200, body: "")
    @State private var isEditingOverride = false
    @State private var layoutToEdit: TrafficDetailLayout?
    @State private var viewportSize = CGSize.zero
    @State private var editorFrames: [Part: CGRect] = [:]
    @State private var drag: PanelDrag?
    @State private var scrollDriver = DetailScrollDriver()
    /// How far the column gap has been dragged, in points, until the drag ends.
    @State private var splitDrag: CGFloat?

    typealias Part = TrafficDetailLayout.Part
    private static let panelInset: CGFloat = 18
    private static let panelSpacing: CGFloat = 12
    private static let previewMaxHeight: CGFloat = 220
    /// How close to the top or bottom of the pane a dragged panel starts scrolling it.
    private static let autoScrollEdge: CGFloat = 56

    private var pane: TrafficDetailLayout.Pane {
        .init(minX: Self.panelInset, width: viewportSize.width - 2 * Self.panelInset, spacing: Self.panelSpacing)
    }

    private var needsCompactBodyHeader: Bool {
        let split = columnSplit(for: layoutToEdit ?? model.customDetailLayout)
        return (pane.width - Self.panelSpacing) * CGFloat(min(split, 1 - split)) < 480
    }

    private var overrideAnimation: Animation? {
        reduceMotion ? nil : .snappy(duration: 0.28)
    }

    private struct PanelGeometryID: Hashable {
        let record: UUID
        let part: Part
    }

    private struct PanelDrag {
        let part: Part
        /// The pointer's distance from the panel's center when the drag started, so the panel moves with it.
        let centerOffset: CGFloat
        let grabOffset: CGFloat
        var location: CGPoint
        var target: TrafficDetailLayout.Drop?
    }

    var body: some View {
        let query = FormEncoding.queryParameters(of: record.url)
        let parts = parts(query: query)
        let available = Set(parts + [.summary, .mergedRequest])
        let custom = layoutToEdit ?? model.customDetailLayout
        let jumpParts = custom?.cards.map(\.part).filter { available.contains($0) } ?? parts
        ScrollViewReader { proxy in
            VStack(spacing: 0) {
                if let draft = layoutToEdit {
                    editingBar(for: draft, proxy: proxy)
                } else {
                    JumpBar(record: record, parts: jumpParts, edit: { layoutToEdit = $0 }) { part in
                        withAnimation(.snappy) { proxy.scrollTo(part, anchor: .top) }
                    }
                }
                ScrollView {
                    VStack(alignment: .leading, spacing: Self.panelSpacing) {
                        CallTitle(record: record)
                            .id(record.id)
                        CallActions(record: record, isEditing: isEditingOverride,
                                    showsResponse: custom?.includes(.response) ?? true) { startEditingOverride() }
                            .disabled(layoutToEdit != nil)
                        if let custom {
                            customPanels(custom, available: available, query: query)
                        } else {
                            builtInPanels(parts, query: query)
                            CallFacts(record: record)
                        }
                    }
                    .padding(.horizontal, Self.panelInset)
                    .padding(.top, 14)
                    .padding(.bottom, 22)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background { DetailScrollViewLocator(driver: scrollDriver) }
                }
                .background(Theme.bg)
                .coordinateSpace(name: DetailEditorSpace.viewport)
                .onGeometryChange(for: CGSize.self) { $0.size } action: { viewportSize = $0 }
                .onPreferenceChange(DetailEditorFrames.self) { frames in
                    editorFrames = frames
                    // Scrolling moves the panels under a still pointer, so the drop target can change.
                    if drag != nil { updateDropTarget() }
                }
                .overlay(alignment: .topLeading) { dragPreview(query: query, available: available) }
                .task(id: drag?.part) { await autoScrollWhileDragging() }
            }
            .onChange(of: record.id) {
                if model.inlineOverrideRequest != record.id { isEditingOverride = false }
            }
            .onChange(of: model.showsDetailResponse) { _, visible in
                if !visible { isEditingOverride = false }
            }
            .onChange(of: model.inlineOverrideRequest, initial: true) {
                guard model.inlineOverrideRequest == record.id else { return }
                model.inlineOverrideRequest = nil
                guard model.showsDetailResponse, layoutToEdit == nil else { return }
                startEditingOverride()
                withAnimation(overrideAnimation) { proxy.scrollTo(Part.response, anchor: .top) }
            }
        }
    }

    private func editingBar(for draft: TrafficDetailLayout, proxy: ScrollViewProxy) -> some View {
        let exists = model.customDetailLayouts.contains { $0.id == draft.id }
        let name = Binding(get: { layoutToEdit?.name ?? "" }, set: { layoutToEdit?.name = $0 })
        return DetailLayoutEditingBar(
            name: name,
            available: Part.allCases.filter { !draft.includes($0) },
            add: { part in
                editLayout { $0.place(part, at: .full) }
                Task { @MainActor in withAnimation(.snappy) { proxy.scrollTo(part, anchor: .bottom) } }
            },
            cancel: closeLayoutEditor,
            save: {
                guard var layout = layoutToEdit else { return }
                layout.name = layout.name.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !layout.name.isEmpty else { return }
                model.saveDetailLayout(layout)
                closeLayoutEditor()
            },
            delete: exists ? {
                model.deleteDetailLayout(draft.id)
                closeLayoutEditor()
            } : nil
        )
    }

    private func closeLayoutEditor() {
        drag = nil
        splitDrag = nil
        layoutToEdit = nil
    }

    private func editLayout(_ change: (inout TrafficDetailLayout) -> Void) {
        guard var draft = layoutToEdit else { return }
        change(&draft)
        withAnimation(reduceMotion ? nil : .snappy(duration: 0.22)) { layoutToEdit = draft }
    }

    private func dragPanel(_ part: Part, value: DragGesture.Value) {
        guard layoutToEdit != nil, let frame = editorFrames[part], viewportSize.width > 0 else { return }
        var current = drag ?? PanelDrag(
            part: part,
            centerOffset: value.startLocation.x - frame.midX,
            // A tall panel's preview is cut short, so keep the pointer on the part of it that shows.
            grabOffset: min(max(0, value.startLocation.y - frame.minY), Self.previewMaxHeight - 28),
            location: value.location,
            target: nil
        )
        current.location = value.location
        drag = current
        updateDropTarget()
    }

    private func updateDropTarget() {
        guard var current = drag, let draft = layoutToEdit, viewportSize.width > 0 else { return }
        let target = draft.drop(current.part, centerX: current.location.x - current.centerOffset,
                                y: current.location.y, frames: editorFrames, pane: pane)
        if target?.placement != current.target?.placement || target?.parts != current.target?.parts {
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
        }
        current.target = target
        drag = current
    }

    private func finishDraggingPanel(_ part: Part, value: DragGesture.Value) {
        defer { drag = nil }
        // Letting go beside the pane cancels the move; above or below it still drops, since the pane scrolls there.
        guard value.location.x >= 0, value.location.x <= viewportSize.width else { return }
        dragPanel(part, value: value)
        guard let target = drag?.target, layoutToEdit?.changes(target) == true else { return }
        editLayout { $0.apply(target) }
    }

    /// Scrolls the pane while a dragged panel is held near its top or bottom, faster the closer it gets.
    private func autoScrollWhileDragging() async {
        while drag != nil, !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(16))
            guard let y = drag?.location.y, viewportSize.height > 2 * Self.autoScrollEdge else { continue }
            let edge = Self.autoScrollEdge
            let depth = y < edge ? y - edge : max(0, y - (viewportSize.height - edge))
            guard depth != 0 else { continue }
            scrollDriver.scroll(by: min(max(depth / edge, -1.5), 1.5) * 16)
        }
    }

    private func columnSplit(for layout: TrafficDetailLayout?) -> Double {
        let split = layout?.columnSplit ?? 0.5
        guard layoutToEdit != nil, let splitDrag else { return split }
        return TrafficDetailLayout.boundedSplit(split + Double(splitDrag / max(1, pane.width - Self.panelSpacing)))
    }

    @ViewBuilder
    private func dragPreview(query: [KeyValue], available: Set<Part>) -> some View {
        if let drag, let layout = layoutToEdit, let card = layout.cards.first(where: { $0.part == drag.part }),
           viewportSize.width > 0 {
            let placement = drag.target?.placement ?? card.placement
            let lane = layout.lane(placement, in: pane)
            let width = lane.upperBound - lane.lowerBound
            let center = drag.location.x - drag.centerOffset
            let left = min(max(center - width / 2, 0), max(0, viewportSize.width - width))
            ZStack(alignment: .topLeading) {
                if let indicator = drag.target?.indicator {
                    dropIndicator(indicator)
                }
                panelContent(card.part, query: query, available: available,
                             height: card.height.map { CGFloat($0) }, compact: placement != .full)
                    .frame(width: width, alignment: .leading)
                    .frame(maxHeight: Self.previewMaxHeight, alignment: .top)
                    .clipped()
                    .mask(LinearGradient(stops: [.init(color: .black, location: 0.75), .init(color: .black.opacity(0.35), location: 1)],
                                         startPoint: .top, endPoint: .bottom))
                    .background(Theme.card, in: RoundedRectangle(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.accent, lineWidth: 1.5))
                    .shadow(color: .black.opacity(0.28), radius: 10, y: 5)
                    .offset(x: left, y: drag.location.y - drag.grabOffset)
                    .animation(reduceMotion ? nil : .snappy(duration: 0.18), value: placement)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .clipped()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }

    /// A line where the panel will go, or a slot when it fills an empty column.
    private func dropIndicator(_ rect: CGRect) -> some View {
        Group {
            if rect.height > 6 {
                RoundedRectangle(cornerRadius: 8)
                    .fill(Theme.accent.opacity(0.12))
                    .overlay(RoundedRectangle(cornerRadius: 8)
                        .strokeBorder(Theme.accent, style: StrokeStyle(lineWidth: 1.5, dash: [5, 4])))
            } else {
                Capsule().fill(Theme.accent)
            }
        }
        .frame(width: rect.width, height: rect.height)
        .offset(x: rect.minX, y: rect.minY)
        .animation(reduceMotion ? nil : .snappy(duration: 0.15), value: rect)
    }

    private func startEditingOverride() {
        guard model.showsDetailResponse else { return }
        if let rule = model.overrideRule(for: record) {
            overrideDraft = OverrideDraft(ruleID: rule.id, ruleName: rule.name,
                                          statusCode: rule.statusCode, body: rule.body)
        } else {
            let rule = OverrideRule.from(record)
            overrideDraft = OverrideDraft(ruleID: nil, ruleName: nil, statusCode: rule.statusCode, body: rule.body)
        }
        withAnimation(overrideAnimation) { isEditingOverride = true }
    }

    private func closeOverride() {
        withAnimation(overrideAnimation) { isEditingOverride = false }
    }

    private func parts(query: [KeyValue]) -> [Part] {
        if case .tunneled = record.state { return [.response, .headers, .timing] }
        return [.response, .request, .query, .headers, .timing].filter { $0 != .query || !query.isEmpty }
    }

    @ViewBuilder
    private func builtInPanels(_ parts: [Part], query: [KeyValue]) -> some View {
        if model.detailLayout == .sideBySide {
            HStack(alignment: .top, spacing: 12) {
                ForEach(0..<2) { column in
                    VStack(alignment: .leading, spacing: 12) {
                        ForEach(stride(from: column, to: parts.count, by: 2).map { parts[$0] }) {
                            section($0, query: query)
                        }
                    }
                    .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
                }
            }
        } else {
            ForEach(parts) { section($0, query: query) }
        }
    }

    @ViewBuilder
    private func customPanels(_ layout: TrafficDetailLayout, available: Set<Part>, query: [KeyValue]) -> some View {
        // The inline editor needs the full pane while the override is being edited.
        var displayLayout: TrafficDetailLayout {
            var display = layout
            if isEditingOverride && layoutToEdit == nil && display.includes(.response) {
                display.place(.response, at: .full, before: .response)
            }
            return display
        }
        let sections = layoutToEdit == nil ? displayLayout.sections(showing: available) : displayLayout.sections()
        if sections.isEmpty {
            Text("No panels from this layout are available for this call.")
                .font(.callout)
                .foregroundStyle(Theme.text2)
        }
        let split = CGFloat(columnSplit(for: layout))
        let leftWidth = viewportSize.width > 0 ? max(0, (pane.width - Self.panelSpacing) * split) : nil
        ForEach(sections) { group in
            if (layoutToEdit != nil || viewportSize.width >= 620) && !group.isFullWidth {
                HStack(alignment: .top, spacing: Self.panelSpacing) {
                    customColumn(group.cards.filter { $0.placement == .left }, query: query, available: available)
                        .frame(width: leftWidth)
                    customColumn(group.cards.filter { $0.placement == .right }, query: query, available: available)
                }
                .overlay(alignment: .topLeading) {
                    if layoutToEdit != nil, let leftWidth {
                        columnSplitHandle(layout)
                            .frame(width: Self.panelSpacing + 6)
                            .offset(x: leftWidth - 3)
                    }
                }
            } else {
                ForEach(group.cards) { card in
                    customCard(card, query: query, available: available, compact: false)
                }
            }
        }
    }

    private func columnSplitHandle(_ layout: TrafficDetailLayout) -> some View {
        ColumnSplitHandle(
            onChanged: { splitDrag = $0 },
            onEnded: { translation in
                splitDrag = translation
                let split = columnSplit(for: layout)
                splitDrag = nil
                layoutToEdit?.setColumnSplit(split)
            },
            reset: { editLayout { $0.setColumnSplit(0.5) } }
        )
    }

    private func customColumn(_ cards: [TrafficDetailLayout.Card], query: [KeyValue], available: Set<Part>) -> some View {
        VStack(alignment: .leading, spacing: Self.panelSpacing) {
            ForEach(cards) { card in
                customCard(card, query: query, available: available, compact: true)
            }
        }
        .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func customCard(_ card: TrafficDetailLayout.Card, query: [KeyValue], available: Set<Part>, compact: Bool) -> some View {
        if layoutToEdit != nil {
            EditableDetailPanel(
                card: card,
                dragged: drag?.part == card.part,
                onDrag: { dragPanel(card.part, value: $0) },
                finishDrag: { finishDraggingPanel(card.part, value: $0) },
                place: { placement in editLayout { $0.place(card.part, at: placement, before: card.part) } },
                move: { toTop in
                    let anchor = toTop ? layoutToEdit?.cards.first?.part : nil
                    editLayout { $0.place(card.part, at: card.placement, before: anchor) }
                },
                resize: { height in layoutToEdit?.resize(card.part, height: height) },
                remove: { editLayout { $0.remove(card.part) } }
            ) { height in
                panelContent(card.part, query: query, available: available, height: height, compact: compact)
            }
        } else {
            section(card.part, query: query, height: card.height.map { CGFloat($0) }, compact: compact)
                .matchedGeometryEffect(
                    id: PanelGeometryID(record: record.id, part: card.part),
                    in: panelGeometry,
                    properties: card.part == .response ? .frame : .position,
                    anchor: .topLeading
                )
        }
    }

    @ViewBuilder
    private func panelContent(_ part: Part, query: [KeyValue], available: Set<Part>,
                              height: CGFloat?, compact: Bool) -> some View {
        if available.contains(part) {
            section(part, query: query, height: height, compact: compact)
        } else {
            Panel(title: part.title, height: height) {
                PanelNote("Unavailable for this call")
            }
        }
    }

    @ViewBuilder
    private func section(_ part: Part, query: [KeyValue], height: CGFloat? = nil, compact: Bool = false) -> some View {
        Group {
            switch part {
            case .response:
                if isEditingOverride && layoutToEdit == nil {
                    InlineOverrideEditor(record: record, draft: $overrideDraft, close: closeOverride)
                } else {
                    responseSection(height: height, compact: compact)
                }
            case .request: requestSection(height: height, compact: compact)
            case .query:
                Panel(title: "Query parameters", meta: "\(query.count) field\(query.count == 1 ? "" : "s")", height: height) {
                    KeyValueTable(rows: query, maxNameWidth: compact ? 110 : 200).padding(8)
                }
            case .headers: HeadersSection(record: record, height: height)
            case .timing:
                Panel(title: "Timing", meta: record.duration.map { Format.milliseconds($0) }, height: height) {
                    TimingBars(record: record)
                }
            case .summary:
                Panel(title: "Call summary", height: height) {
                    CallFacts(record: record, compact: compact).padding(8)
                }
            case .mergedRequest:
                MergedRequestPanel(record: record, query: query, height: height,
                                   compactHeader: compact && needsCompactBodyHeader)
            }
        }
        .id(part)
    }

    @ViewBuilder
    private func responseSection(height: CGFloat?, compact: Bool) -> some View {
        switch record.state {
        case .completed:
            BodyView(data: record.responseBody, contentType: record.responseContentType, totalSize: record.responseSize,
                     title: "Response", meta: Self.meta(type: record.responseContentType, size: record.responseSize,
                                                        extra: record.overrideName == nil ? nil : "mocked"),
                     compactHeader: compact && needsCompactBodyHeader)
                .equatable()
                .frame(height: height ?? Self.bodyHeight(record.responseBody) + 34)
                .panelFrame()
        case .tunneled(let reason):
            Panel(title: "Tunnel", meta: "Not decrypted", height: height) {
                VStack(alignment: .leading, spacing: 4) {
                    TreeLine(key: "host", value: "\"\(record.host):\(record.url.port ?? 443)\"")
                    TreeLine(key: "reason", value: "\"\(reason)\"")
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
            }
        default:
            Panel(title: "Response", meta: record.state == .pending ? "Waiting" : "None", height: height) {
                PanelNote(stateMessage, color: record.state == .pending ? Theme.text2 : Theme.bad)
            }
        }
    }

    @ViewBuilder
    private func requestSection(height: CGFloat?, compact: Bool) -> some View {
        if record.requestBody.isEmpty {
            Panel(title: "Request", meta: "No body", height: height) {
                TreeLine(key: "body", value: "none").padding(.horizontal, 12).padding(.vertical, 8)
            }
        } else {
            BodyView(data: record.requestBody, contentType: record.requestContentType, totalSize: record.requestBody.count,
                     title: "Request", meta: record.graphQLOperation != nil ? "GraphQL · \(Format.bytes(record.requestBody.count))"
                        : Self.meta(type: record.requestContentType, size: record.requestBody.count, extra: nil),
                     compactHeader: compact && needsCompactBodyHeader)
                .equatable()
                .frame(height: height ?? Self.bodyHeight(record.requestBody) + 34)
                .panelFrame()
        }
    }

    /// "JSON · 6.2 KB · mocked"
    static func meta(type: String?, size: Int, extra: String?) -> String {
        [CallTitle.shortType(type), size > 0 ? Format.bytes(size) : "empty", extra].compactMap { $0 }.joined(separator: " · ")
    }

    /// Tall enough for most bodies without one huge body pushing the rest far down; the body scrolls inside.
    static func bodyHeight(_ data: Data) -> CGFloat {
        min(460, max(150, CGFloat(data.count / 40) * 16 + 70))
    }

    private var stateMessage: String {
        switch record.state {
        case .pending: return "Waiting for the server…"
        case .failed(let reason): return "No response: \(reason)"
        case .tunneled(let reason): return reason
        case .completed: return ""
        }
    }
}

extension View {
    /// The border of a part of the details, for views that draw their own title bar.
    func panelFrame() -> some View {
        background(Theme.card)
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.line))
    }
}

/// The sticky panel shortcuts and layout menu above call details.
private struct JumpBar: View {
    @Environment(AppModel.self) private var model
    let record: HTTPRecord
    let parts: [RecordDetailView.Part]
    let edit: (TrafficDetailLayout) -> Void
    let jump: (RecordDetailView.Part) -> Void

    var body: some View {
        HStack(spacing: 4) {
            ViewThatFits(in: .horizontal) {
                jumpButtons.fixedSize(horizontal: true, vertical: false)
                ScrollView(.horizontal) { jumpButtons }
                    .scrollIndicators(.hidden)
            }
            Spacer(minLength: 8)
            layoutMenu
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 8)
        .background(Theme.bg)
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.line).frame(height: 1) }
    }

    private var jumpButtons: some View {
        HStack(spacing: 4) {
            ForEach(parts) { part in
                Button(part == .response && record.state.isTunneled ? "Tunnel" : part.title) { jump(part) }
                    .buttonStyle(.plain)
                    .font(.system(size: 11.5))
                    .foregroundStyle(Theme.text2)
                    .padding(.horizontal, 9)
                    .frame(height: 24)
                    .background(Theme.field, in: Capsule())
                    .contentShape(Capsule())
            }
        }
    }

    private var layoutMenu: some View {
        let custom = model.customDetailLayout
        return Menu {
            ForEach(AppModel.DetailLayout.allCases, id: \.self) { layout in
                Button {
                    model.selectDetailLayout(layout)
                } label: {
                    layoutLabel(layout.title, selected: custom == nil && model.detailLayout == layout)
                }
            }
            if !model.customDetailLayouts.isEmpty {
                Divider()
                ForEach(model.customDetailLayouts) { layout in
                    Button {
                        model.selectCustomDetailLayout(layout.id)
                    } label: {
                        layoutLabel(layout.name, selected: custom?.id == layout.id)
                    }
                }
            }
            Divider()
            Button("New Custom Layout…") { edit(model.newDetailLayout()) }
            if let custom {
                Button("Edit Current Layout…") { edit(custom) }
            }
        } label: {
            HStack(spacing: 5) {
                Text(custom?.name ?? model.detailLayout.title)
                    .lineLimit(1)
                    .frame(maxWidth: 150)
                Image(systemName: "chevron.down").font(.system(size: 8, weight: .semibold))
            }
            .font(.system(size: 11.5))
            .padding(.horizontal, 8)
            .frame(height: 24)
            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Theme.line2))
            .pigeonGlass(in: RoundedRectangle(cornerRadius: 6), fallback: Theme.card, interactive: true)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .accessibilityLabel("Detail layout")
        .accessibilityValue(custom?.name ?? model.detailLayout.title)
    }

    @ViewBuilder
    private func layoutLabel(_ title: String, selected: Bool) -> some View {
        if selected { Label(title, systemImage: "checkmark") }
        else { Text(title) }
    }
}

private extension HTTPRecord.State {
    var isTunneled: Bool { if case .tunneled = self { true } else { false } }
}

struct StatusPill: View {
    let record: HTTPRecord

    var body: some View {
        let tone = Theme.tone(for: record)
        Text(label)
            .font(.system(size: 12, weight: .bold, design: .monospaced))
            .padding(.horizontal, 8)
            .padding(.vertical, 2)
            .foregroundStyle(tone.fg)
            .background(tone.bg, in: RoundedRectangle(cornerRadius: 5))
    }

    private var label: String {
        switch record.state {
        case .pending: "Waiting"
        case .failed: "Failed"
        case .tunneled: "Tunnel"
        case .completed: record.statusCode.map { "\($0) \(HTTPStatus.reason($0))" } ?? "Done"
        }
    }
}

/// The status, a title, and what happened in one sentence.
private struct CallTitle: View {
    @Environment(AppModel.self) private var model
    let record: HTTPRecord
    @State private var summaryExpanded = false
    @State private var summaryOverflows = false

    private static let summaryLineLimit = 3

    var body: some View {
        let summary = Text(sentence).font(.system(size: 12.5))
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                StatusPill(record: record)
                Text(title)
                    .font(.system(size: 17, weight: .semibold))
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .textSelection(.enabled)
                    .help(record.url.absoluteString)
                if summaryOverflows || summaryExpanded {
                    Button {
                        summaryExpanded.toggle()
                    } label: {
                        HStack(spacing: 5) {
                            Text(summaryExpanded ? "Show less" : "Show more")
                            Image(systemName: summaryExpanded ? "chevron.up" : "chevron.down")
                                .imageScale(.small)
                        }
                        .fontWeight(.semibold)
                    }
                    .buttonStyle(HeaderButtonStyle(height: 24))
                    .fixedSize()
                    .accessibilityLabel(summaryExpanded ? "Collapse call summary" : "Expand call summary")
                }
            }
            summary
                .foregroundStyle(Theme.text2)
                .lineLimit(summaryExpanded ? nil : Self.summaryLineLimit)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(alignment: .topLeading) {
                    if !summaryExpanded {
                        GeometryReader { preview in
                            let previewHeight = preview.size.height
                            // One more line is enough to detect overflow at the current width.
                            summary.lineLimit(Self.summaryLineLimit + 1)
                                .fixedSize(horizontal: false, vertical: true)
                                .hidden()
                                .onGeometryChange(for: Bool.self) { geometry in
                                    geometry.size.height > previewHeight
                                } action: { overflows in
                                    summaryOverflows = overflows
                                }
                        }
                    }
                }
                .help(model.appExplanation(for: record) ?? "")
        }
    }

    private var title: String {
        if let operation = record.graphQLOperation { return operation }
        if case .tunneled = record.state { return "\(record.host), not decrypted" }
        return "\(record.method) \(record.url.path.isEmpty ? "/" : record.url.path)"
    }

    private var sentence: String {
        let device = model.deviceLabel(for: DeviceName.group(for: record))
        let app = model.appLabel(for: record)
        var target = record.host + (record.url.path.isEmpty ? "/" : record.url.path)
        if let query = record.url.query, !query.isEmpty { target += "?" + query }
        if let operation = record.graphQLOperation { target += " (GraphQL \(operation))" }
        let who = [app.map { " from \($0)" }, " on \(device)"].compactMap { $0 }.joined()
        let asked = "\(record.method) \(target)\(who) at \(Format.clock.string(from: record.startedAt))."
        switch record.state {
        case .pending:
            return asked + " Waiting for the answer…"
        case .failed(let reason):
            return asked + " It failed after \(Format.milliseconds(record.duration)): \(reason)."
        case .tunneled(let reason):
            return "Passed through without decryption: \(reason). Only the host and timing are known. Setup › Decryption can try again."
        case .completed:
            let status = record.statusCode.map { "\($0) \(HTTPStatus.reason($0))" } ?? "a response"
            let source = record.overrideName.map { " The override “\($0)” answered it, not the server." } ?? ""
            let type = Self.shortType(record.responseContentType)
            let body = record.responseSize > 0 ? " with \(Format.bytes(record.responseSize))\(type.map { " of \($0)" } ?? "")" : " with no body"
            return asked + " It got \(status) in \(Format.milliseconds(record.duration))\(body).\(source)"
        }
    }

    static func shortType(_ contentType: String?) -> String? {
        guard let type = contentType?.split(separator: ";").first.map(String.init)?.lowercased() else { return nil }
        if type.contains("json") { return "JSON" }
        if type.contains("html") { return "HTML" }
        if type.contains("xml") { return "XML" }
        if type.contains("protobuf") || type.contains("proto") { return "Protobuf" }
        if type.hasPrefix("image/") { return "Image" }
        if type.hasPrefix("text/") { return "Text" }
        if type.contains("form") { return "Form" }
        return type
    }
}

/// Duration, size, override and how this endpoint did today, in four small boxes.
private struct CallFacts: View {
    @Environment(AppModel.self) private var model
    let record: HTTPRecord
    var compact = false

    var body: some View {
        let stats = model.endpointStats(for: record)
        let failedNote = stats.failures > 0 ? "\(stats.failures) failed" : "all OK"
        let duration = Fact(title: "Duration", value: record.duration.map { Format.milliseconds($0) } ?? "—", note: timingNote)
        let size = Fact(title: "Size", value: record.state == .completed ? Format.bytes(record.responseSize) : "—",
                        note: record.requestBody.isEmpty ? "No request body" : "Request body \(Format.bytes(record.requestBody.count))")
        let overrideFact = Fact(title: "Override",
                                value: record.overrideName == nil ? "None" : "Mocked \(record.statusCode.map(String.init) ?? "")",
                                note: record.overrideName.map { "Answered by the override “\($0)”" } ?? "Answered by the real server",
                                color: record.overrideName == nil ? Theme.text2 : Theme.warn)
        let endpoint = Fact(title: "Same endpoint today", value: "\(stats.count)× · \(failedNote)",
                            note: stats.p50.map { "p50 \(Format.milliseconds($0))" } ?? "",
                            color: stats.failures > 0 ? Theme.bad : Theme.ok)
        if compact {
            VStack(spacing: 8) {
                HStack(spacing: 8) {
                    duration
                    size
                }
                HStack(spacing: 8) {
                    overrideFact
                    endpoint
                }
            }
        } else {
            HStack(spacing: 8) {
                duration
                size
                overrideFact
                endpoint
            }
        }
    }

    private var timingNote: String {
        guard let duration = record.duration else { return "Not finished" }
        guard let wait = record.waitDuration else { return "Total time" }
        return "Waited \(Format.milliseconds(wait)), received \(Format.milliseconds(max(0, duration - wait)))"
    }
}

private struct Fact: View {
    let title: String
    let value: String
    let note: String
    var color: Color = Theme.text

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.system(size: 11)).foregroundStyle(Theme.text2).lineLimit(1)
            Text(value).font(.system(size: 12, design: .monospaced)).foregroundStyle(color).lineLimit(1).truncationMode(.middle)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.line))
        .help(note.isEmpty ? "\(title): \(value)" : "\(title): \(value). \(note)")
    }
}

/// The actions under a call: Open in Composer, the override switch or Override response, Copy cURL,
/// Pin endpoint, More.
private struct CallActions: View {
    @Environment(AppModel.self) private var model
    let record: HTTPRecord
    let isEditing: Bool
    let showsResponse: Bool
    let editOverride: () -> Void
    @State private var copied = false

    var body: some View {
        HStack(spacing: 8) {
            Button("Open in Composer") { model.openInComposer(record) }
                .buttonStyle(.actionProminent)
                .help("Edit and resend this call")
            if showsResponse {
                if let rule = model.overrideRule(for: record) {
                    OverrideSwitch(rule: rule)
                    Button("Edit override") { editOverride() }
                        .buttonStyle(.action)
                        .disabled(isEditing)
                        .help("Edit the response of “\(rule.name)” here")
                } else {
                    Button("Override response") { editOverride() }
                        .buttonStyle(.action)
                        .disabled(record.state != .completed || isEditing)
                        .help("Edit this response here, then click Override to answer matching calls with it")
                }
            }
            Button(copied ? "Copied" : "Copy cURL") {
                Clipboard.copy(record.curlCommand)
                copied = true
                Task { try? await Task.sleep(for: .seconds(1.5)); copied = false }
            }
            .buttonStyle(.action)
            let pinned = model.isPinned(.endpoint, record.endpointKey)
            Button(pinned ? "Unpin endpoint" : "Pin endpoint") { model.togglePin(.endpoint, record.endpointKey) }
                .buttonStyle(.action)
                .help("Keep calls to this endpoint at the top of the list")
            Menu {
                RecordActions(record: record)
                Divider()
                Text("Right-click any row for the same menu")
            } label: {
                Text("More ▾")
                    .font(.system(size: 12.5))
                    .padding(.horizontal, 12)
                    .frame(height: 30)
                    .foregroundStyle(Theme.text)
                    .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Theme.line2))
                    .pigeonGlass(in: RoundedRectangle(cornerRadius: 6), fallback: Theme.card, interactive: true)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
        }
        .pigeonGlassGroup()
    }
}

/// The switch for the override that covers this endpoint, in the action row.
private struct OverrideSwitch: View {
    @Environment(AppModel.self) private var model
    let rule: OverrideRule

    var body: some View {
        let isOn = Binding(get: { rule.isEnabled }, set: { model.setRuleEnabled(rule.id, $0) })
        HStack(spacing: 7) {
            Toggle("", isOn: isOn).labelsHidden().toggleStyle(.switch).controlSize(.mini)
            Text(rule.isEnabled ? "Override on" : "Override off")
                .font(.system(size: 12.5))
                .foregroundStyle(rule.isEnabled ? Theme.warn : Theme.text2)
        }
        .padding(.horizontal, 10)
        .frame(height: 30)
        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(rule.isEnabled ? Theme.warn.opacity(0.6) : Theme.line2))
        .contentShape(Rectangle())
        .onTapGesture { model.setRuleEnabled(rule.id, !rule.isEnabled) }
        .help(rule.isEnabled ? "“\(rule.name)” answers matching calls. Turn off to use the real server."
                             : "“\(rule.name)” is off: calls go to the real server. Turn on to answer them locally.")
    }
}

/// An edited response not yet saved as an override.
struct OverrideDraft: Equatable {
    /// The override being edited, or nil to make a new one from the call.
    var ruleID: UUID?
    var ruleName: String?
    var statusCode: Int
    var body: String
}

/// The Response part while it is being edited: status, body, and Override to save and turn it on.
private struct InlineOverrideEditor: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme
    let record: HTTPRecord
    @Binding var draft: OverrideDraft
    let close: () -> Void

    var body: some View {
        Panel(title: draft.ruleID == nil ? "Override response" : "Edit override",
              meta: draft.ruleName.map { "“\($0)”" } ?? "New override for this endpoint",
              metaColor: Theme.warn) {
            Button("Format JSON") { formatBody() }
                .buttonStyle(.plain)
                .font(.system(size: 11.5))
                .foregroundStyle(Theme.accent)
            Button("Open in Overrides") { model.createOverride(from: record) }
                .buttonStyle(.plain)
                .font(.system(size: 11.5))
                .foregroundStyle(Theme.accent)
                .help("Edit the match, headers and delay too")
        } content: {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 6) {
                    Text("Status").font(.system(size: 12))
                    TextField("", value: $draft.statusCode, format: .number.grouping(.never))
                        .textFieldStyle(.plain)
                        .font(.system(size: 12, design: .monospaced))
                        .padding(.horizontal, 8)
                        .frame(width: 64, height: 24)
                        .background(Theme.bg, in: RoundedRectangle(cornerRadius: 5))
                        .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(Theme.line2))
                    if !OverrideRule.statusRange.contains(draft.statusCode) {
                        Text("Use 100–599").font(.system(size: 11.5)).foregroundStyle(Theme.bad)
                    }
                    Spacer()
                    ForEach([200, 401, 404, 500], id: \.self) { code in
                        Button(String(code)) { draft.statusCode = code }.buttonStyle(.header)
                    }
                }
                bodyEditor
                HStack(spacing: 8) {
                    Text("Matching calls will get this response instead of the server's.")
                        .font(.system(size: 11.5))
                        .foregroundStyle(Theme.text2)
                    Spacer()
                    Button("Cancel", action: close)
                        .buttonStyle(.action)
                        .keyboardShortcut(.cancelAction)
                    Button("Override") {
                        model.applyOverride(for: record, ruleID: draft.ruleID,
                                            statusCode: draft.statusCode, body: draft.body)
                        close()
                    }
                    .buttonStyle(.actionProminent)
                    .disabled(!OverrideRule.statusRange.contains(draft.statusCode))
                    .help("Save and turn on: matching calls get this response")
                }
            }
            .padding(12)
        }
    }

    @ViewBuilder
    private var bodyEditor: some View {
        if draft.body.count > CodeAppearance.highlightrCharacterLimit {
            TextEditor(text: $draft.body)
                .font(.system(size: 12, design: .monospaced))
                .scrollContentBackground(.hidden)
                .padding(4)
                .frame(minHeight: 280, maxHeight: 460)
                .background(Theme.bg, in: RoundedRectangle(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Theme.line2))
        } else {
            CodeEditor(
                source: $draft.body,
                language: CodeAppearance.language(contentType: record.responseContentType, body: draft.body),
                theme: CodeAppearance.theme(for: colorScheme),
                fontSize: .constant(12),
                flags: [.selectable, .editable, .smartIndent]
            )
            .frame(minHeight: 280, maxHeight: 460)
            .clipShape(RoundedRectangle(cornerRadius: 6))
            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Theme.line2))
        }
    }

    private func formatBody() {
        guard let data = draft.body.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]),
              let pretty = try? JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]),
              let text = String(data: pretty, encoding: .utf8) else { return }
        draft.body = text
    }
}

/// `key: value` in the tree's colours, for the small fixed lists in the details.
private struct TreeLine: View {
    let key: String
    let value: String

    var body: some View {
        HStack(spacing: 0) {
            Text(key).foregroundStyle(Theme.text)
            Text(": ").foregroundStyle(Theme.text3)
            Text(value).foregroundStyle(value.hasPrefix("\"") ? Theme.string : Theme.literal).textSelection(.enabled)
        }
        .font(.system(size: 12, design: .monospaced))
        .lineLimit(1)
        .truncationMode(.middle)
    }
}

/// Sent and received headers, each with a Copy button.
private struct HeadersSection: View {
    let record: HTTPRecord
    var height: CGFloat? = nil

    var body: some View {
        let received = record.state == .completed || !record.responseHeaders.isEmpty
        Panel(title: "Headers",
              meta: "\(record.requestHeaders.count) sent" + (received ? " · \(record.responseHeaders.count) received" : ""),
              height: height) {
            Menu {
                Button("Copy Sent Headers") { Clipboard.copy(Self.text(record.requestHeaders)) }
                    .disabled(record.requestHeaders.isEmpty)
                Button("Copy Received Headers") { Clipboard.copy(Self.text(record.responseHeaders)) }
                    .disabled(record.responseHeaders.isEmpty)
            } label: {
                CopyLabel()
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
        } content: {
            VStack(alignment: .leading, spacing: 12) {
                HeadersBlock(title: "Sent", headers: record.requestHeaders)
                if received { HeadersBlock(title: "Received", headers: record.responseHeaders) }
            }
            .padding(12)
        }
    }

    static func text(_ headers: [HeaderField]) -> String {
        headers.map { "\($0.name): \($0.value)" }.joined(separator: "\n")
    }
}

/// The Merged request panel of custom layouts: the request's body, headers and query parameters as switchable tabs.
private struct MergedRequestPanel: View {
    enum Tab: String, CaseIterable, Identifiable {
        case body, headers, query
        var id: Self { self }
    }

    let record: HTTPRecord
    let query: [KeyValue]
    /// A height set in a custom layout; otherwise each tab takes the height it needs.
    var height: CGFloat?
    /// In a narrow column the tabs and the body's formats become menus.
    var compactHeader = false
    /// The tab stays picked from one call to the next.
    @AppStorage("mergedRequestTab") private var tab = Tab.body

    var body: some View {
        Panel(title: "Request", meta: compactHeader ? nil : meta, height: height) {
            HStack(spacing: 6) {
                // Before the tabs, so they stay put when Copy comes and goes.
                if tab == .headers { headersCopyMenu }
                if compactHeader {
                    tabPicker.pickerStyle(.menu).labelsHidden().controlSize(.small).fixedSize()
                } else {
                    ViewThatFits(in: .horizontal) {
                        tabPicker.pigeonTabs()
                        tabPicker.pickerStyle(.menu).labelsHidden().controlSize(.small).fixedSize()
                    }
                }
            }
        } content: {
            switch tab {
            case .body: requestBody
            case .headers: headers
            case .query: queryParameters
            }
        }
    }

    /// Its label stays as the accessibility label where the label is hidden.
    private var tabPicker: Picker<Text, Tab, some View> {
        Picker("Request part", selection: $tab) {
            Text("Body").tag(Tab.body)
            Text("Headers \(record.requestHeaders.count)").tag(Tab.headers)
            Text("Query \(query.count)").tag(Tab.query)
        }
    }

    private var meta: String {
        switch tab {
        case .body:
            if record.requestBody.isEmpty { return "No body" }
            if record.graphQLOperation != nil { return "GraphQL · \(Format.bytes(record.requestBody.count))" }
            return RecordDetailView.meta(type: record.requestContentType, size: record.requestBody.count, extra: nil)
        case .headers:
            let received = hasReceivedHeaders ? " · \(record.responseHeaders.count) received" : ""
            return "\(record.requestHeaders.count) sent" + received
        case .query:
            return "\(query.count) field\(query.count == 1 ? "" : "s")"
        }
    }

    private var hasReceivedHeaders: Bool {
        record.state == .completed || !record.responseHeaders.isEmpty
    }

    @ViewBuilder
    private var requestBody: some View {
        if record.requestBody.isEmpty {
            TreeLine(key: "body", value: "none").padding(.horizontal, 12).padding(.vertical, 8)
        } else {
            BodyView(data: record.requestBody, contentType: record.requestContentType, totalSize: record.requestBody.count,
                     compactHeader: compactHeader)
                .equatable()
                // A set height leaves room for the panel's title bar; the body scrolls inside.
                .frame(height: height.map { max(80, $0 - 35) } ?? RecordDetailView.bodyHeight(record.requestBody) + 34)
        }
    }

    private var headers: some View {
        // Received headers stay here too, so this layout leaves none out.
        VStack(alignment: .leading, spacing: 12) {
            HeadersBlock(title: "Sent", headers: record.requestHeaders)
            if hasReceivedHeaders { HeadersBlock(title: "Received", headers: record.responseHeaders) }
        }
        .padding(12)
    }

    @ViewBuilder
    private var queryParameters: some View {
        if query.isEmpty {
            PanelNote("No query parameters")
        } else {
            KeyValueTable(rows: query, maxNameWidth: 200).padding(8)
        }
    }

    private var headersCopyMenu: some View {
        Menu {
            Button("Copy Sent Headers") { Clipboard.copy(HeadersSection.text(record.requestHeaders)) }
                .disabled(record.requestHeaders.isEmpty)
            Button("Copy Received Headers") { Clipboard.copy(HeadersSection.text(record.responseHeaders)) }
                .disabled(record.responseHeaders.isEmpty)
        } label: {
            CopyLabel()
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
    }
}

/// The small outlined "Copy ▾" of a panel's title bar.
struct CopyLabel: View {
    var body: some View {
        Text("Copy ▾")
            .font(.system(size: 11))
            .padding(.horizontal, 7)
            .frame(height: 22)
            .foregroundStyle(Theme.text2)
            .background(Theme.bg, in: RoundedRectangle(cornerRadius: 5))
            .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(Theme.line2))
    }
}

private struct HeadersBlock: View {
    let title: String
    let headers: [HeaderField]

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("\(title) · \(headers.count)").font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.text2)
            if headers.isEmpty {
                Text("None").font(.system(size: 12)).foregroundStyle(Theme.text3)
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(headers.enumerated()), id: \.offset) { _, header in
                        let expiry = header.bearerTokenExpiry
                        HStack(alignment: .firstTextBaseline, spacing: 0) {
                            VStack(alignment: .leading, spacing: 4) {
                                HStack(alignment: .firstTextBaseline, spacing: 0) {
                                    Text(header.name.lowercased()).foregroundStyle(Theme.text)
                                    Text(": ").foregroundStyle(Theme.text3)
                                }
                                .fixedSize(horizontal: expiry != nil, vertical: false)
                                if let expiry {
                                    TokenExpiryPill(expiry: expiry)
                                }
                            }
                            if let token = JWTScanner.firstToken(in: header.value) {
                                JWTDecodeTag(token: token, source: "\(title) header \(header.name)")
                                    .padding(.trailing, 5)
                            }
                            Text("\"\(header.value)\"").foregroundStyle(Theme.string).textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .font(.system(size: 12, design: .monospaced))
                        .padding(.vertical, 2)
                        .contextMenu {
                            Button("Copy Value") { Clipboard.copy(header.value) }
                            Button("Copy Name") { Clipboard.copy(header.name) }
                            Button("Copy \"\(header.name): …\"") { Clipboard.copy("\(header.name): \(header.value)") }
                        }
                    }
                }
            }
        }
    }
}

private struct TokenExpiryPill: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showsDetails = false
    let expiry: Date

    private static let day = formatter("d MMM")
    private static let time = formatter("h:mm a")
    private static let fullDate = formatter("d MMM yyyy")
    private static let fullTime = formatter("h:mm:ss a")

    private static let duration: DateComponentsFormatter = {
        let formatter = DateComponentsFormatter()
        formatter.allowedUnits = [.day, .hour, .minute, .second]
        formatter.unitsStyle = .abbreviated
        return formatter
    }()

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let remaining = expiry.timeIntervalSince(context.date)
            let expired = remaining <= 0
            let seconds = expired ? (-remaining).rounded(.down) : remaining.rounded(.up)
            let duration = showsDetails ? Self.duration.string(from: seconds) : nil
            let timing = duration.map { expired ? "\($0) ago" : "\($0) left" }
            let shape = RoundedRectangle(cornerRadius: showsDetails ? 8 : 17)

            Button {
                showsDetails.toggle()
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    if showsDetails {
                        Text(expired ? "Expired" : "Expires")
                            .fontWeight(.semibold)
                        Text(Self.fullDate.string(from: expiry))
                        Text(Self.fullTime.string(from: expiry))

                        if let timing {
                            Text(timing)
                                .fontWeight(.semibold)
                                .lineLimit(2)
                                .contentTransition(.numericText(countsDown: !expired))
                                .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: seconds)
                        }
                    } else {
                        let day = Self.day.string(from: expiry)
                        Text(expired ? "Expired: \(day)" : "Ex in: \(day)")
                            .fontWeight(.semibold)
                        Text(Self.time.string(from: expiry))
                    }
                }
                .font(.system(size: 10.5))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .padding(.horizontal, 6)
                .padding(.vertical, showsDetails ? 7 : 4)
                .frame(width: 90, alignment: .leading)
                .foregroundStyle(Theme.bg)
                .background(expired ? Theme.bad : Theme.ok, in: shape)
                .contentShape(shape)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(expired ? "Expired token" : "Token expiry")
            .accessibilityValue([expiry.formatted(), timing].compactMap { $0 }.joined(separator: ", "))
            .accessibilityHint(showsDetails ? "Hides expiry details" : "Shows expiry details")
        }
        .onHover { showsDetails = $0 }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.18), value: showsDetails)
    }

    private static func formatter(_ format: String) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = .autoupdatingCurrent
        formatter.dateFormat = format
        return formatter
    }
}

/// How the call's time was spent: waiting for the server, then receiving the body.
private struct TimingBars: View {
    let record: HTTPRecord

    var body: some View {
        let total = record.duration ?? 0
        let wait = min(record.waitDuration ?? total, total)
        VStack(alignment: .leading, spacing: 7) {
            if total <= 0 {
                Text(record.state == .pending ? "Still waiting." : "No timing for this call.").font(.system(size: 12)).foregroundStyle(Theme.text3)
            } else {
                if record.overrideName != nil {
                    bar("Override", start: 0, length: total, total: total, color: Theme.warn)
                } else {
                    bar("Waiting", start: 0, length: wait, total: total, color: Theme.spark)
                    bar("Download", start: wait, length: total - wait, total: total, color: Theme.spark)
                }
                Text("Measured from when the request reached Pigeon. Waiting includes connecting to the server and TLS.")
                    .font(.system(size: 11)).foregroundStyle(Theme.text3)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
    }

    private func bar(_ label: String, start: TimeInterval, length: TimeInterval, total: TimeInterval, color: Color) -> some View {
        HStack(spacing: 8) {
            Text(label).font(.system(size: 12)).foregroundStyle(Theme.text2).frame(width: 70, alignment: .leading)
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.field)
                    Capsule()
                        .fill(color)
                        .frame(width: max(3, geometry.size.width * length / total))
                        .offset(x: geometry.size.width * start / total)
                }
            }
            .frame(height: 7)
            Text(Format.milliseconds(length)).font(.system(size: 11, design: .monospaced))
                .frame(width: 54, alignment: .trailing)
        }
    }
}

private enum PreparedBodyDisplay: Equatable, Sendable {
    case empty
    case image(Data)
    case fastCode(box: AttributedCodeBox, isCut: Bool)
    case smallCode(source: String, contentType: String?, isCut: Bool)
    case table([KeyValue])
    case tree([JSONNode])
    case plainText(String, isCut: Bool)
}

struct BodyView: View, Equatable {
    let data: Data
    let contentType: String?
    let totalSize: Int
    /// With a title, the view draws a panel's title bar: title, meta, field filter, formats and Copy.
    var title: String?
    var meta: String?
    var compactHeader = false
    @State private var fieldFilter = ""
    @Environment(\.colorScheme) private var colorScheme
    @AppStorage("preferredBodyFormat") private var preferredFormat = ""
    @State private var chosenFormat: BodyFormat?
    @State private var parsedContent: BodyContent?
    @State private var parsedKey: BodyInputKey?
    @State private var preparedDisplay: PreparedBodyDisplay?
    @State private var preparedKey: RenderTaskKey?

    private struct BodyInputKey: Equatable {
        let data: Data
        let contentType: String?
    }

    private struct RenderTaskKey: Equatable {
        let data: Data
        let contentType: String?
        let chosenFormat: BodyFormat?
        let preferredFormat: String
    }

    /// Payloads up to this byte size parse and render inline to avoid a loading flash on typical requests.
    private static let syncThreshold = 32_768
    /// Maximum characters rendered in `NSTextView` (10x previous limit; Copy keeps the entire captured body).
    nonisolated private static let displayLimit = 4_000_000
    /// SwiftUI `Text` layout slows down on megabytes of text; `.decoded` / `.hex` cut at 400k chars.
    nonisolated private static let textDisplayLimit = 400_000

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.data == rhs.data &&
        lhs.contentType == rhs.contentType &&
        lhs.totalSize == rhs.totalSize &&
        lhs.title == rhs.title &&
        lhs.meta == rhs.meta &&
        lhs.compactHeader == rhs.compactHeader
    }

    private var currentInputKey: BodyInputKey {
        BodyInputKey(data: data, contentType: contentType)
    }

    private var currentTaskKey: RenderTaskKey {
        RenderTaskKey(
            data: data,
            contentType: contentType,
            chosenFormat: chosenFormat,
            preferredFormat: preferredFormat
        )
    }

    /// The format picked for this body, else the last one picked anywhere if it applies, else the best fit.
    private static func selectedFormat(
        from available: [BodyFormat],
        chosenFormat: BodyFormat?,
        preferredFormat: String
    ) -> BodyFormat? {
        if let chosenFormat, available.contains(chosenFormat) { return chosenFormat }
        if let preferred = BodyFormat(rawValue: preferredFormat), available.contains(preferred) { return preferred }
        return available.first
    }

    nonisolated private static func buildDisplay(content: BodyContent, format: BodyFormat?) -> PreparedBodyDisplay {
        switch format {
        case nil:
            return .empty
        case .image:
            return .image(content.data)
        case .table:
            return .table(content.tableRows)
        case .tree:
            return .tree(content.jsonTree)
        case .decoded, .hex:
            let full = content.text(for: format!) ?? ""
            let isCut = full.count > textDisplayLimit
            let shown = isCut ? String(full.prefix(textDisplayLimit)) + "\n… (cut for display)" : full
            return .plainText(shown, isCut: isCut)
        case .json, .raw:
            let full = content.text(for: format!) ?? ""
            let isCut = full.count > displayLimit
            let shown = isCut ? String(full.prefix(displayLimit)) + "\n… (cut for display)" : full
            let isJSON = format == .json || content.isJSON || looksLikeJSON(contentType: content.contentType, body: shown)
            let hasToken = shown.count <= JWTScanner.bodyLimit && JWTScanner.firstToken(in: shown) != nil
            if isJSON || hasToken || shown.count > CodeAppearance.highlightrCharacterLimit {
                return .fastCode(box: JSONCodeRenderer.render(text: shown, highlightJSON: isJSON, decodeTags: true),
                                 isCut: isCut)
            }
            return .smallCode(source: shown, contentType: content.contentType, isCut: isCut)
        }
    }

    nonisolated private static func looksLikeJSON(contentType: String?, body: String) -> Bool {
        if contentType?.lowercased().contains("json") == true { return true }
        let prefix = body.prefix(64).trimmingCharacters(in: .whitespacesAndNewlines)
        return prefix.hasPrefix("{") || prefix.hasPrefix("[")
    }

    var body: some View {
        let syncContent = data.count <= Self.syncThreshold ? BodyContent(data: data, contentType: contentType) : nil
        let activeContent = syncContent ?? (parsedKey == currentInputKey ? parsedContent : nil)
        let activeFormat = activeContent.flatMap {
            Self.selectedFormat(from: $0.availableFormats, chosenFormat: chosenFormat, preferredFormat: preferredFormat)
        }
        let activeDisplay: PreparedBodyDisplay? = if let syncContent {
            Self.buildDisplay(content: syncContent, format: activeFormat)
        } else if preparedKey == currentTaskKey {
            preparedDisplay
        } else {
            nil
        }

        VStack(alignment: .leading, spacing: title == nil ? 8 : 6) {
            HStack(spacing: 6) {
                if let title {
                    Text(title)
                        .font(.system(size: 12, weight: .semibold))
                        .lineLimit(1)
                        .fixedSize(horizontal: compactHeader, vertical: false)
                    if let meta { Text(meta).font(.system(size: 11.5)).foregroundStyle(Theme.text2).lineLimit(1) }
                }
                Spacer(minLength: 6)
                if activeFormat == .tree || activeFormat == .table {
                    TextField("Filter fields", text: $fieldFilter)
                        .textFieldStyle(.plain)
                        .font(.system(size: 11))
                        .padding(.horizontal, 6)
                        .frame(maxWidth: 110)
                        .frame(height: 22)
                        .background(Theme.bg, in: RoundedRectangle(cornerRadius: 5))
                        .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(Theme.line2))
                }
                if let activeContent, let activeFormat, activeContent.availableFormats.count > 1 {
                    let formatSelection = Binding(
                        get: { activeFormat },
                        set: { format in
                            chosenFormat = format
                            preferredFormat = format.rawValue
                        }
                    )
                    let picker = Picker("Body format", selection: formatSelection) {
                        ForEach(activeContent.availableFormats, id: \.self) { format in
                            Text(format.rawValue).tag(format)
                        }
                    }
                    if compactHeader {
                        picker.pickerStyle(.menu).labelsHidden().controlSize(.small).fixedSize()
                    } else {
                        ViewThatFits(in: .horizontal) {
                            picker.pigeonTabs()
                            picker.pickerStyle(.menu).labelsHidden().controlSize(.small).fixedSize()
                        }
                        .layoutPriority(1)
                    }
                }
                if let activeContent, !activeContent.data.isEmpty {
                    CopyMenu(
                        hasShownText: activeFormat != nil && activeFormat != .image,
                        hasRawText: activeContent.text != nil,
                        hasRows: activeContent.isJSON || activeContent.formFields != nil,
                        makeShownText: { activeFormat.flatMap { activeContent.text(for: $0) } },
                        makeRawText: { activeContent.text },
                        makeRows: { activeContent.tableRows }
                    )
                }
            }
            .padding(.leading, 12)
            .padding(.trailing, 8)
            .frame(minHeight: title == nil ? nil : 34)
            .background(title == nil ? Color.clear : Theme.card2)
            .overlay(alignment: .bottom) { if title != nil { Rectangle().fill(Theme.line).frame(height: 1) } }
            .padding(.top, title == nil ? 12 : 0)

            if data.isEmpty {
                Text("No body")
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 12)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            } else if let activeDisplay {
                displayView(activeDisplay)
            } else {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("Formatting \(ByteCountFormatter.string(fromByteCount: Int64(totalSize), countStyle: .file))…")
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 12)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        }
        .task(id: currentTaskKey) {
            guard data.count > Self.syncThreshold else { return }
            let inputKey = currentInputKey
            let taskKey = currentTaskKey

            let content: BodyContent
            if parsedKey == inputKey, let cached = parsedContent {
                content = cached
            } else {
                let rawData = data
                let rawType = contentType
                content = await Task.detached(priority: .userInitiated) {
                    BodyContent(data: rawData, contentType: rawType)
                }.value
                guard !Task.isCancelled else { return }
                parsedContent = content
                parsedKey = inputKey
            }

            let format = Self.selectedFormat(
                from: content.availableFormats,
                chosenFormat: chosenFormat,
                preferredFormat: preferredFormat
            )
            let display = await Task.detached(priority: .userInitiated) {
                Self.buildDisplay(content: content, format: format)
            }.value
            guard !Task.isCancelled else { return }
            preparedDisplay = display
            preparedKey = taskKey
        }
    }

    @ViewBuilder
    private func displayView(_ display: PreparedBodyDisplay) -> some View {
        switch display {
        case .empty:
            Text("No body")
                .foregroundStyle(.secondary)
                .padding(.horizontal, 12)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        case .fastCode(let box, let isCut):
            VStack(alignment: .leading, spacing: 6) {
                if isCut {
                    Text("Showing first \(Self.displayLimit.formatted()) characters — use Copy for the full body.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                FramedCodeTextView(content: box)
                    .equatable()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .padding([.horizontal, .bottom], 12)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .smallCode(let source, let bodyType, let isCut):
            VStack(alignment: .leading, spacing: 6) {
                if isCut {
                    Text("Showing first \(Self.displayLimit.formatted()) characters — use Copy for the full body.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                HighlightedCodeView(
                    source: source,
                    language: CodeAppearance.language(contentType: bodyType, body: source, isJSON: false),
                    theme: CodeAppearance.theme(for: colorScheme)
                )
                .equatable()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .padding([.horizontal, .bottom], 12)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .tree(let nodes):
            JSONTreeView(nodes: nodes, filter: fieldFilter)
                .padding([.horizontal, .bottom], 12)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .image, .table, .plainText:
            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    switch display {
                    case .image(let imageData):
                        if let image = NSImage(data: imageData) {
                            Image(nsImage: image).resizable().scaledToFit().frame(maxWidth: 320, maxHeight: 320, alignment: .leading)
                        } else {
                            Text("Couldn't show this image").foregroundStyle(.secondary)
                        }
                    case .table(let rows):
                        KeyValueTable(rows: rows, externalFilter: fieldFilter)
                    case .plainText(let text, let isCut):
                        if isCut {
                            Text("Showing first \(Self.textDisplayLimit.formatted()) characters — use Copy for the full body.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Text(text)
                            .font(.system(.callout, design: .monospaced))
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    default:
                        EmptyView()
                    }
                }
                .padding([.horizontal, .bottom], 12)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

/// Name/value rows with a filter, for form fields, query parameters and flattened JSON.
struct KeyValueTable: View {
    let rows: [KeyValue]
    var maxNameWidth: CGFloat = 300
    /// A filter typed somewhere else, such as a panel's "Filter fields"; replaces this table's own.
    var externalFilter: String?
    @State private var ownFilter = ""

    private var filter: String { externalFilter ?? ownFilter }

    private static let displayRowLimit = 3_000

    private var filtered: (rows: [(offset: Int, element: KeyValue)], totalMatches: Int) {
        let query = filter.trimmingCharacters(in: .whitespaces)
        if query.isEmpty {
            return (Array(rows.prefix(Self.displayRowLimit).enumerated()), rows.count)
        }
        var matches: [(offset: Int, element: KeyValue)] = []
        var total = 0
        for (index, row) in rows.enumerated() {
            if row.name.localizedCaseInsensitiveContains(query) || row.value.localizedCaseInsensitiveContains(query) {
                total += 1
                if matches.count < Self.displayRowLimit {
                    matches.append((index, row))
                }
            }
        }
        return (matches, total)
    }

    /// Wide enough for most names, so values line up, without letting one long name squeeze the values.
    private var nameWidth: CGFloat {
        var longest = 0
        for row in rows.prefix(2_000) {
            longest = max(longest, row.name.count)
        }
        return min(max(CGFloat(longest) * 7.5 + 12, 80), maxNameWidth)
    }

    var body: some View {
        let result = filtered
        VStack(alignment: .leading, spacing: 4) {
            if rows.count > 8, externalFilter == nil {
                TextField("Filter \(rows.count.formatted()) fields", text: $ownFilter)
                    .textFieldStyle(.roundedBorder)
                    .frame(maxWidth: 280)
                    .controlSize(.small)
            }
            if result.totalMatches > Self.displayRowLimit {
                Text("Showing first \(Self.displayRowLimit.formatted()) of \(result.totalMatches.formatted()) fields — filter to narrow or use Copy.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            LazyVStack(alignment: .leading, spacing: 0) {
                ForEach(result.rows, id: \.offset) { index, row in
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text(row.name.isEmpty ? "(empty)" : row.name)
                            .foregroundStyle(.secondary)
                            .frame(width: nameWidth, alignment: .leading)
                            .lineLimit(2)
                            .help(row.name)
                        HStack(alignment: .firstTextBaseline, spacing: 5) {
                            if let token = JWTScanner.firstToken(in: row.value) {
                                JWTDecodeTag(token: token, source: row.name.isEmpty ? nil : "Field \(row.name)")
                            }
                            Text(row.value.isEmpty ? "—" : row.value)
                                .foregroundStyle(row.value.isEmpty ? .tertiary : .primary)
                                .textSelection(.enabled)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .font(.system(.callout, design: .monospaced))
                    .padding(.vertical, 3)
                    .padding(.horizontal, 6)
                    .background(index.isMultiple(of: 2) ? Color.primary.opacity(0.04) : .clear)
                    .contextMenu {
                        Button("Copy Value") { Clipboard.copy(row.value) }
                        Button("Copy Name") { Clipboard.copy(row.name) }
                        Button("Copy \"name=value\"") { Clipboard.copy("\(row.name)=\(row.value)") }
                    }
                }
            }
            if result.rows.isEmpty {
                Text("No fields match “\(filter)”").foregroundStyle(.secondary).font(.callout)
            }
        }
    }
}

private struct CopyMenu: View {
    let hasShownText: Bool
    let hasRawText: Bool
    let hasRows: Bool
    let makeShownText: () -> String?
    let makeRawText: () -> String?
    let makeRows: () -> [KeyValue]

    var body: some View {
        Menu {
            if hasShownText {
                Button("Copy as Shown") {
                    if let text = makeShownText() { Clipboard.copy(text) }
                }
            }
            if hasRawText {
                Button("Copy Raw") {
                    if let text = makeRawText() { Clipboard.copy(text) }
                }
            }
            if hasRows {
                Button("Copy as JSON") {
                    Clipboard.copy(KeyValue.jsonObjectString(makeRows()) ?? "")
                }
                Button("Copy as Table (tab-separated)") {
                    Clipboard.copy(makeRows().map { "\($0.name)\t\($0.value)" }.joined(separator: "\n"))
                }
            }
        } label: {
            CopyLabel()
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Copy as shown, raw, as JSON or as a table")
    }
}

enum Clipboard {
    static func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }
}

/// JSON as a folding outline: keys in the text colour, strings green, numbers blue, true/false/null purple.
struct JSONTreeView: View {
    let nodes: [JSONNode]
    /// Shows only fields whose key, value or path contains this, with the containers above them.
    var filter = ""
    /// Containers the user closed (top two levels start open) or opened (deeper ones start closed).
    @State private var toggled: Set<Int> = []

    private func isOpen(_ node: JSONNode) -> Bool { (node.depth < 2) != toggled.contains(node.id) }

    private var visible: [JSONNode] {
        let query = filter.trimmingCharacters(in: .whitespaces)
        if !query.isEmpty {
            func matches(_ node: JSONNode) -> Bool {
                node.key.localizedCaseInsensitiveContains(query) || node.path.localizedCaseInsensitiveContains(query)
                    || (node.children == nil && node.value.localizedCaseInsensitiveContains(query))
            }
            func filtered(_ node: JSONNode) -> [JSONNode] {
                let below = node.children?.flatMap(filtered) ?? []
                if !below.isEmpty { return [node] + below }
                return matches(node) ? [node] : []
            }
            return nodes.flatMap(filtered)
        }
        var rows: [JSONNode] = []
        func add(_ nodes: [JSONNode]) {
            for node in nodes {
                rows.append(node)
                if let children = node.children, isOpen(node) { add(children) }
            }
        }
        add(nodes)
        return rows
    }

    var body: some View {
        // A two-axis ScrollView proposes no width, so small content would centre and the lazy stack would take
        // its width from the first rows it measures, wrapping keys and cutting values in later ones. Pin the
        // content to at least the viewport, top-leading, and let each row keep its natural one-line width.
        GeometryReader { viewport in
            ScrollView([.vertical, .horizontal]) {
                rows
                    .frame(minWidth: viewport.size.width, minHeight: viewport.size.height, alignment: .topLeading)
            }
        }
    }

    private var rows: some View {
        LazyVStack(alignment: .leading, spacing: 0) {
            ForEach(visible) { node in
                HStack(spacing: 4) {
                    Color.clear.frame(width: CGFloat(node.depth) * 14, height: 1)
                    if node.children != nil {
                        Image(systemName: isOpen(node) ? "chevron.down" : "chevron.right")
                            .font(.system(size: 8.5, weight: .bold))
                            .foregroundStyle(Theme.text3)
                            .frame(width: 10)
                    } else {
                        Color.clear.frame(width: 10, height: 1)
                    }
                    Text(node.key).fontWeight(.medium).lineLimit(1)
                    Text(":").foregroundStyle(Theme.text3)
                    if node.kind == .string, let token = JWTScanner.firstToken(in: node.value) {
                        JWTDecodeTag(token: token, source: "Field \(node.path)")
                    }
                    Text(node.value).foregroundStyle(color(node.kind)).lineLimit(1)
                        .textSelection(.enabled)
                }
                .fixedSize(horizontal: true, vertical: false)
                .font(.system(size: 12, design: .monospaced))
                .padding(.vertical, 2)
                .contentShape(Rectangle())
                .onTapGesture {
                    guard node.children != nil else { return }
                    if toggled.contains(node.id) { toggled.remove(node.id) } else { toggled.insert(node.id) }
                }
                .contextMenu {
                    Button("Copy Value") { Clipboard.copy(node.kind == .string ? String(node.value.dropFirst().dropLast()) : node.value) }
                        .disabled(node.children != nil)
                    Button("Copy Path") { Clipboard.copy(node.path) }
                    Button("Copy Key") { Clipboard.copy(node.key) }
                }
            }
        }
        .padding(.top, 4)
    }

    private func color(_ kind: JSONNode.Kind) -> Color {
        switch kind {
        case .string: Theme.string
        case .number: Theme.number
        case .literal: Theme.literal
        case .object, .array: Theme.text3
        }
    }
}
