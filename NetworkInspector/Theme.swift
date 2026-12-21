import AppKit
import InspectorCore
import SwiftUI

/// Pigeon's semantic colours from the asset catalog.
enum Theme {
    static let bg = Color.Palette.background
    static let chrome = Color.Palette.chrome
    static let rail = Color.Palette.rail
    static let card = Color.Palette.card
    static let card2 = Color.Palette.secondaryCard
    static let field = Color.Palette.field
    static let line = Color.Palette.divider
    static let line2 = Color.Palette.strongDivider
    static let text = Color.Palette.primaryText
    static let text2 = Color.Palette.secondaryText
    static let text3 = Color.Palette.tertiaryText
    static let accent = Color.accent
    static let primary = Color.Palette.primaryButton
    static let onPrimary = Color.Palette.primaryButtonText
    static let ok = Color.Palette.success
    static let warn = Color.Palette.warning
    static let bad = Color.Palette.error
    static let info = Color.Palette.info
    static let selection = Color.Palette.selection
    static let string = Color.Palette.syntaxString
    static let number = Color.Palette.syntaxNumber
    static let literal = Color.Palette.syntaxLiteral
    static let spark = Color.Palette.sparkline

    static let railText = Color.Palette.railText
    static let railOn = Color.Palette.railSelectedText
    static let railOnBackground = Color.Palette.railSelection
    static let railBadgeText = Color.Palette.railBadgeText
    static let railAlertBadge = Color.Palette.railAlertBadge
    static let railSuccess = Color.Palette.railSuccess
    static let railError = Color.Palette.railError

    /// The text colour and the soft background for a status: green, blue, amber or red.
    static func tone(for record: HTTPRecord) -> (fg: Color, bg: Color) {
        if case .failed = record.state { return tone(status: 500) }
        guard record.state == .completed, let status = record.statusCode else { return (text2, field) }
        return tone(status: status)
    }

    static func tone(status: Int) -> (fg: Color, bg: Color) {
        switch status {
        case 500...: (bad, Color.Palette.errorBackground)
        case 400..<500: (warn, Color.Palette.warningBackground)
        case 300..<400: (info, Color.Palette.infoBackground)
        default: (ok, Color.Palette.successBackground)
        }
    }
}

/// Light, dark, or following the Mac. Saved between launches.
enum Appearance: String, CaseIterable, Identifiable {
    case system = "System"
    case light = "Light"
    case dark = "Dark"

    var id: String { rawValue }

    var systemImage: String {
        switch self {
        case .system: "circle.lefthalf.filled"
        case .light: "sun.max"
        case .dark: "moon"
        }
    }

    @MainActor
    func apply() {
        NSApp.appearance = switch self {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }
}

// MARK: - Shared pieces

private struct NumericTextTransition<Value: Equatable>: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var lastChange: ContinuousClock.Instant?
    let value: Value

    func body(content: Content) -> some View {
        let now = ContinuousClock.now
        let wasQuiet = lastChange.map { $0.duration(to: now) >= .seconds(3) } ?? true
        content
            .contentTransition(reduceMotion ? .identity : .numericText())
            .animation(!reduceMotion && wasQuiet ? .easeOut(duration: 0.16) : nil, value: value)
            .onChange(of: value) { lastChange = .now }
    }
}

extension View {
    /// Animates a changed number after a quiet interval.
    func numericTextTransition(for value: some Equatable) -> some View {
        modifier(NumericTextTransition(value: value))
    }
}

private struct PigeonGlass<Surface: Shape>: ViewModifier {
    let shape: Surface
    let fallback: Color
    let tint: Color?
    let interactive: Bool
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    func body(content: Content) -> some View {
        if #available(macOS 26, *), !reduceTransparency {
            content.glassEffect(.regular.tint(tint).interactive(interactive), in: shape)
        } else {
            content.background(fallback, in: shape)
        }
    }
}

extension View {
    /// Native glass with a themed background for older macOS versions or Reduce Transparency.
    func pigeonGlass(in shape: some Shape, fallback: Color, tint: Color? = nil, interactive: Bool = false) -> some View {
        modifier(PigeonGlass(shape: shape, fallback: fallback, tint: tint, interactive: interactive))
    }

    @ViewBuilder
    func pigeonGlassGroup() -> some View {
        if #available(macOS 26, *) {
            GlassEffectContainer(spacing: 0) { self }
        } else {
            self
        }
    }
}

/// A glass card with an outline that marks selection.
struct CardBackground: ViewModifier {
    var padding: CGFloat = 14
    var selected = false
    var interactive = false

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 10)
        content
            .padding(padding)
            .overlay(shape.strokeBorder(selected ? Theme.accent : Theme.line, lineWidth: selected ? 1.5 : 1))
            .pigeonGlass(in: shape, fallback: Theme.card, interactive: interactive)
    }
}

extension View {
    func card(padding: CGFloat = 14, selected: Bool = false, interactive: Bool = false) -> some View {
        modifier(CardBackground(padding: padding, selected: selected, interactive: interactive))
    }
}

/// A capsule-shaped filter toggle with a filled selected state.
struct Chip: View {
    let title: String
    var systemImage: String?
    @Binding var isOn: Bool
    var help: String = ""

    var body: some View {
        let shape = Capsule()
        Button {
            isOn.toggle()
        } label: {
            let label = HStack(spacing: 4) {
                if let systemImage { Image(systemName: systemImage).imageScale(.small) }
                Text(title)
            }
            .font(.system(size: 11.5, weight: .medium))
            .padding(.horizontal, 9)
            .frame(height: 22)

            Group {
                if isOn {
                    label.foregroundStyle(Theme.onPrimary)
                        .background(Theme.primary, in: shape)
                } else {
                    label.foregroundStyle(Theme.text2)
                        .overlay(shape.strokeBorder(Theme.line2))
                        .pigeonGlass(in: shape, fallback: .clear, interactive: true)
                }
            }
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .help(help)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// A small outlined button, used in screen headers.
struct HeaderButtonStyle: ButtonStyle {
    var prominent = false
    var height: CGFloat = 26
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 6)
        let opacity = configuration.isPressed ? 0.7 : isEnabled ? 1.0 : 0.45
        let label = configuration.label
            .font(.system(size: height > 28 ? 12.5 : 12, weight: prominent ? .semibold : .regular))
            .padding(.horizontal, height > 28 ? 14 : 10)
            .frame(height: height)
        Group {
            if prominent {
                label.foregroundStyle(Theme.onPrimary)
                    .background(Theme.primary, in: shape)
                    .opacity(opacity)
            } else {
                label.overlay(shape.strokeBorder(Theme.line2))
                    .opacity(opacity)
                    .pigeonGlass(in: shape, fallback: Theme.card.opacity(opacity), interactive: isEnabled)
                    .foregroundStyle(Theme.text)
            }
        }
        .contentShape(shape)
    }
}

extension ButtonStyle where Self == HeaderButtonStyle {
    static var header: HeaderButtonStyle { HeaderButtonStyle() }
    static var headerProminent: HeaderButtonStyle { HeaderButtonStyle(prominent: true) }
    /// The taller buttons beside text fields.
    static var field: HeaderButtonStyle { HeaderButtonStyle(height: 32) }
    static var fieldProminent: HeaderButtonStyle { HeaderButtonStyle(prominent: true, height: 32) }
    /// The row of actions under a call: Open in Composer, Copy cURL…
    static var action: HeaderButtonStyle { HeaderButtonStyle(height: 30) }
    static var actionProminent: HeaderButtonStyle { HeaderButtonStyle(prominent: true, height: 30) }
}

extension Picker {
    func pigeonTabs() -> some View {
        let segmented = pickerStyle(.segmented).tint(Theme.accent)
        return Group {
            // Native tabs require SwiftUI 8 from the macOS 27 SDK.
            #if compiler(>=6.3) && canImport(SwiftUI, _version: 8.0)
            if #available(macOS 27, *) {
                pickerStyle(.tabs)
            } else {
                segmented
            }
            #else
            segmented
            #endif
        }
        .labelsHidden()
        .controlSize(.small)
        .fixedSize()
    }
}

/// A bordered panel with a title bar: each part of a call's details, each Setup group, each override group.
struct Panel<Accessory: View, Content: View>: View {
    let title: String
    var meta: String?
    var metaColor: Color = Theme.text2
    var height: CGFloat? = nil
    @ViewBuilder var accessory: () -> Accessory
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                Text(title).font(.system(size: 12, weight: .semibold))
                if let meta { Text(meta).font(.system(size: 11.5)).foregroundStyle(metaColor).lineLimit(1) }
                Spacer(minLength: 6)
                accessory()
            }
            .padding(.leading, 12)
            .padding(.trailing, 8)
            .frame(minHeight: 34)
            .background(Theme.card2)
            .overlay(alignment: .bottom) { Rectangle().fill(Theme.line).frame(height: 1) }
            if height != nil {
                ScrollView {
                    content()
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            } else {
                content()
            }
        }
        .frame(height: height, alignment: .top)
        .background(Theme.card)
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.line))
    }
}

extension Panel where Accessory == EmptyView {
    init(title: String, meta: String? = nil, metaColor: Color = Theme.text2, height: CGFloat? = nil,
         @ViewBuilder content: @escaping () -> Content) {
        self.init(title: title, meta: meta, metaColor: metaColor, height: height, accessory: { EmptyView() }, content: content)
    }
}

/// One line inside a panel: a label on the left, its value or control on the right, a hairline below.
struct PanelRow<Trailing: View>: View {
    let label: String
    var note: String?
    var labelWidth: CGFloat?
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(label).font(.system(size: 12))
                if let note { Text(note).font(.system(size: 11)).foregroundStyle(Theme.text2).fixedSize(horizontal: false, vertical: true) }
            }
            .frame(width: labelWidth, alignment: .leading)
            .frame(maxWidth: labelWidth == nil ? .infinity : nil, alignment: .leading)
            trailing()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .frame(minHeight: 34)
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.line).frame(height: 1) }
    }
}

/// A short explanation at the bottom of a panel.
struct PanelNote: View {
    let text: String
    var color: Color = Theme.text2

    init(_ text: String, color: Color = Theme.text2) {
        self.text = text
        self.color = color
    }

    var body: some View {
        Text(text)
            .font(.system(size: 11.5))
            .foregroundStyle(color)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A value shown in a small bordered box, as in the override editor and Setup.
struct ValueBox: View {
    let text: String
    var color: Color = Theme.text

    var body: some View {
        Text(text)
            .font(.system(size: 11.5, design: .monospaced))
            .foregroundStyle(color)
            .lineLimit(1)
            .truncationMode(.middle)
            .textSelection(.enabled)
    }
}

/// A line chart of counts, newest on the right.
struct Sparkline: View {
    let values: [Int]
    var color: Color = Theme.spark

    var body: some View {
        GeometryReader { geometry in
            let peak = max(values.max() ?? 0, 1)
            let step = values.count > 1 ? geometry.size.width / CGFloat(values.count - 1) : 0
            let point = { (index: Int) -> CGPoint in
                CGPoint(x: CGFloat(index) * step,
                        y: geometry.size.height - 1 - CGFloat(values[index]) / CGFloat(peak) * (geometry.size.height - 2))
            }
            if values.count > 1 {
                Path { path in
                    path.move(to: point(0))
                    for index in values.indices.dropFirst() { path.addLine(to: point(index)) }
                }
                .stroke(color, style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
                Path { path in
                    path.move(to: CGPoint(x: 0, y: geometry.size.height))
                    for index in values.indices { path.addLine(to: point(index)) }
                    path.addLine(to: CGPoint(x: geometry.size.width, y: geometry.size.height))
                    path.closeSubpath()
                }
                .fill(color.opacity(0.10))
            }
        }
        .accessibilityLabel("Calls per minute, most recent \(values.last ?? 0)")
    }
}

/// The status code in its colour, or a spinner, cross or lock.
struct StatusText: View {
    let record: HTTPRecord

    var body: some View {
        switch record.state {
        case .pending:
            ProgressView().controlSize(.mini)
        case .failed:
            Image(systemName: "xmark.octagon.fill").foregroundStyle(Theme.bad).help("No answer: the connection failed")
        case .tunneled:
            Image(systemName: "lock.fill").foregroundStyle(Theme.text3).help("Passed through without decryption")
        case .completed:
            Text(record.statusCode.map(String.init) ?? "–")
                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                .foregroundStyle(Theme.tone(for: record).fg)
        }
    }
}

/// A small uppercase heading for groups inside a screen.
struct SectionLabel: View {
    let title: String

    init(_ title: String) { self.title = title }

    var body: some View {
        Text(title.uppercased())
            .font(.system(size: 10.5, weight: .semibold))
            .tracking(0.6)
            .foregroundStyle(Theme.text3)
    }
}

enum Format {
    static func milliseconds(_ duration: TimeInterval?) -> String {
        guard let duration else { return "" }
        return duration < 10 ? "\(Int((duration * 1000).rounded())) ms" : String(format: "%.1f s", duration)
    }

    static func bytes(_ count: Int) -> String {
        count == 0 ? "0 bytes" : ByteCountFormatter.string(fromByteCount: Int64(count), countStyle: .file)
    }

    static let clock: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss"
        return formatter
    }()
}

/// The title row of a screen: the title, a line about it, and the screen's buttons on the right.
struct ScreenHeader<Actions: View>: View {
    let title: String
    let subtitle: String
    @ViewBuilder var actions: () -> Actions

    var body: some View {
        HStack(spacing: 8) {
            Text(title).font(.system(size: 16, weight: .semibold))
            Text(subtitle).font(.system(size: 12)).foregroundStyle(Theme.text2).lineLimit(1)
            Spacer(minLength: 12)
            actions()
        }
        .padding(.horizontal, 18)
        .frame(height: 50)
    }
}
