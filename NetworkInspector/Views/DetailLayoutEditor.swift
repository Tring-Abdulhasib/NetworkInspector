import AppKit
import InspectorCore
import SwiftUI

enum DetailEditorSpace: Hashable {
    case viewport
}

struct DetailLayoutEditingBar: View {
    @Binding var name: String
    let available: [TrafficDetailLayout.Part]
    let add: (TrafficDetailLayout.Part) -> Void
    let cancel: () -> Void
    let save: () -> Void
    let delete: (() -> Void)?
    @State private var confirmsDeletion = false

    var body: some View {
        HStack(spacing: 8) {
            TextField("Layout name", text: $name)
                .textFieldStyle(.roundedBorder)
                .frame(maxWidth: 220)
            Menu {
                if available.isEmpty {
                    Text("All panels added")
                }
                ForEach(available) { part in
                    Button(part.title) { add(part) }
                }
                if delete != nil {
                    Divider()
                    Button("Delete Layout…", role: .destructive) { confirmsDeletion = true }
                }
            } label: {
                Label("Add Panel", systemImage: "plus")
                    .font(.system(size: 11.5))
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            Spacer(minLength: 0)
            Button("Cancel", action: cancel)
                .buttonStyle(.header)
                .keyboardShortcut(.cancelAction)
            Button("Save Layout", action: save)
                .buttonStyle(.headerProminent)
                .keyboardShortcut(.defaultAction)
                .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 8)
        .background(Theme.bg)
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.line).frame(height: 1) }
        .confirmationDialog("Delete “\(name)”?", isPresented: $confirmsDeletion, titleVisibility: .visible) {
            Button("Delete Layout", role: .destructive) { delete?() }
        }
    }
}

struct DetailEditorFrames: PreferenceKey {
    static let defaultValue: [TrafficDetailLayout.Part: CGRect] = [:]

    static func reduce(value: inout [TrafficDetailLayout.Part: CGRect],
                       nextValue: () -> [TrafficDetailLayout.Part: CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { _, new in new })
    }
}

/// Controls around a live detail panel while a layout is being edited.
struct EditableDetailPanel<Content: View>: View {
    let card: TrafficDetailLayout.Card
    let dragged: Bool
    let onDrag: (DragGesture.Value) -> Void
    let finishDrag: (DragGesture.Value) -> Void
    let place: (TrafficDetailLayout.Placement) -> Void
    let move: (Bool) -> Void
    let resize: (Int?) -> Void
    let remove: () -> Void
    @ViewBuilder var content: (CGFloat?) -> Content

    @GestureState private var heightDelta: CGFloat?
    @State private var automaticHeight = 180

    private var baseHeight: Int { card.height ?? automaticHeight }

    private func boundedHeight(_ height: Int) -> Int {
        let range = TrafficDetailLayout.Card.heightRange
        return min(max(height, range.lowerBound), range.upperBound)
    }

    var body: some View {
        let height = heightDelta.map { boundedHeight(baseHeight + Int($0)) } ?? card.height
        VStack(spacing: 0) {
            controls
            content(height.map { CGFloat($0) })
                .frame(maxWidth: .infinity, alignment: .leading)
                .allowsHitTesting(false)
                .onGeometryChange(for: Int.self) { Int($0.size.height.rounded()) } action: { measuredHeight in
                    if card.height == nil && heightDelta == nil {
                        automaticHeight = measuredHeight
                    }
                }
            resizeHandle
        }
        .background(Theme.chrome, in: RoundedRectangle(cornerRadius: 8))
        .overlay {
            RoundedRectangle(cornerRadius: 8)
                .strokeBorder(dragged ? Theme.accent : Theme.line2,
                              style: StrokeStyle(lineWidth: 1, dash: dragged ? [5, 4] : []))
                .allowsHitTesting(false)
        }
        .opacity(dragged ? 0.35 : 1)
        // The whole panel is a handle; its buttons, menu and resize bar keep their own clicks and drags.
        .contentShape(RoundedRectangle(cornerRadius: 8))
        .gesture(DragGesture(minimumDistance: 4, coordinateSpace: .named(DetailEditorSpace.viewport))
            .onChanged(onDrag)
            .onEnded(finishDrag))
        .pointer(.grab)
        .help("Drag \(card.part.title) anywhere. Drop it over a column to fit that column, or over the gap between columns for full width.")
        .background {
            GeometryReader { geometry in
                Color.clear.preference(key: DetailEditorFrames.self,
                                       value: [card.part: geometry.frame(in: .named(DetailEditorSpace.viewport))])
            }
        }
    }

    private var controls: some View {
        HStack(spacing: 8) {
            Image(systemName: "line.3.horizontal")
                .frame(maxWidth: .infinity, alignment: .leading)
                .frame(height: 24)
            Menu {
                ForEach(TrafficDetailLayout.Placement.allCases) { placement in
                    Button(placement.title) { place(placement) }
                }
                Divider()
                Button("Move to Top") { move(true) }
                Button("Move to Bottom") { move(false) }
                Divider()
                Button("Increase Height") { resize(boundedHeight(baseHeight + 40)) }
                Button("Decrease Height") { resize(boundedHeight(baseHeight - 40)) }
                Button("Automatic Height") { resize(nil) }
            } label: {
                Image(systemName: "ellipsis")
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .accessibilityLabel("Options for \(card.part.title)")
            Button(action: remove) {
                Image(systemName: "xmark.circle.fill")
            }
            .buttonStyle(.plain)
            .help("Remove \(card.part.title)")
            .accessibilityLabel("Remove \(card.part.title)")
        }
        .font(.system(size: 11, weight: .medium))
        .foregroundStyle(Theme.text2)
        .padding(.horizontal, 9)
    }

    private var resizeHandle: some View {
        Image(systemName: "line.horizontal.3")
            .font(.system(size: 9, weight: .semibold))
            .foregroundStyle(Theme.text2)
            .frame(maxWidth: .infinity)
            .frame(height: 16)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 1, coordinateSpace: .global)
                .updating($heightDelta) { value, delta, _ in delta = value.translation.height }
                .onEnded { value in resize(boundedHeight(baseHeight + Int(value.translation.height))) })
            .onTapGesture(count: 2) { resize(nil) }
            .pointer(.rowResize)
            .help("Drag to resize \(card.part.title). Double-click for automatic height.")
            .accessibilityLabel("Height of \(card.part.title)")
            .accessibilityAdjustableAction { direction in
                if direction == .increment { resize(boundedHeight(baseHeight + 40)) }
                if direction == .decrement { resize(boundedHeight(baseHeight - 40)) }
            }
    }
}

/// The handle in the gap between two columns: drag it to change their widths, double-click for equal widths.
struct ColumnSplitHandle: View {
    let onChanged: (CGFloat) -> Void
    let onEnded: (CGFloat) -> Void
    let reset: () -> Void
    @State private var isHovered = false

    var body: some View {
        ZStack {
            Rectangle()
                .fill(isHovered ? Theme.accent.opacity(0.5) : Color.clear)
                .frame(width: 2)
            Capsule()
                .fill(isHovered ? Theme.accent : Theme.line2)
                .frame(width: 4, height: 36)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .onHover { isHovered = $0 }
        .gesture(DragGesture(minimumDistance: 1, coordinateSpace: .global)
            .onChanged { onChanged($0.translation.width) }
            .onEnded { onEnded($0.translation.width) })
        .onTapGesture(count: 2, perform: reset)
        .pointer(.columnResize)
        .help("Drag to change the column widths. Double-click for equal widths.")
        .accessibilityLabel("Column widths")
    }
}

/// Scrolls the detail pane while a panel is dragged near its top or bottom edge.
@MainActor
final class DetailScrollDriver {
    fileprivate weak var scrollView: NSScrollView?

    /// Scrolls by `distance` points (positive is down); false at either end.
    @discardableResult
    func scroll(by distance: CGFloat) -> Bool {
        guard let scrollView, let document = scrollView.documentView else { return false }
        let clip = scrollView.contentView
        let range = max(0, document.frame.height - clip.bounds.height)
        var origin = clip.bounds.origin
        let target = min(max(origin.y + (document.isFlipped ? distance : -distance), 0), range)
        guard abs(target - origin.y) >= 0.5 else { return false }
        origin.y = target
        clip.scroll(to: origin)
        scrollView.reflectScrolledClipView(clip)
        return true
    }
}

/// Finds the scroll view around the detail panels for `DetailScrollDriver`.
struct DetailScrollViewLocator: NSViewRepresentable {
    let driver: DetailScrollDriver

    func makeNSView(context: Context) -> LocatorView {
        let view = LocatorView()
        view.driver = driver
        return view
    }

    func updateNSView(_ view: LocatorView, context: Context) {
        view.driver = driver
        driver.scrollView = view.enclosingScrollView
    }

    final class LocatorView: NSView {
        weak var driver: DetailScrollDriver?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            driver?.scrollView = enclosingScrollView
        }

        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }
}

private enum EditorPointer {
    case grab, rowResize, columnResize
}

private extension View {
    @ViewBuilder
    func pointer(_ pointer: EditorPointer) -> some View {
        if #available(macOS 15.0, *) {
            switch pointer {
            case .grab: pointerStyle(.grabIdle)
            case .rowResize: pointerStyle(.rowResize)
            case .columnResize: pointerStyle(.columnResize)
            }
        } else {
            self
        }
    }
}
