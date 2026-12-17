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
    let destination: Bool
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
                .strokeBorder(destination ? Theme.accent : Theme.line2, lineWidth: destination ? 2 : 1)
                .allowsHitTesting(false)
        }
        .opacity(dragged ? 0.28 : 1)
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
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 4, coordinateSpace: .named(DetailEditorSpace.viewport))
                    .onChanged(onDrag)
                    .onEnded(finishDrag))
                .help("Drag \(card.part.title) to the center or an edge to change its width")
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
            .help("Drag to resize \(card.part.title)")
            .accessibilityLabel("Height of \(card.part.title)")
            .accessibilityAdjustableAction { direction in
                if direction == .increment { resize(boundedHeight(baseHeight + 40)) }
                if direction == .decrement { resize(boundedHeight(baseHeight - 40)) }
            }
    }
}
