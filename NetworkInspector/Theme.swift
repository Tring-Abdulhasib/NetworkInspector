import AppKit
import InspectorCore
import SwiftUI

/// Pigeon's colours, taken from its icon: ivory, ash (the slate behind the pigeon) and white.
/// Light mode is white with ivory panels and ash text; dark mode is ash with ivory text.
enum Theme {
    // Icon colours: ivory F2EDE0, ivory shade D4CFC2, ash 4D5969, deep ash 2B3340, ink 333B47.
    static let bg = dynamic(0xFFFFFF, 0x20262F)
    static let chrome = dynamic(0xFAF8F2, 0x262D37)
    static let rail = dynamic(0x2B3340, 0x181D24)
    static let card = dynamic(0xFFFFFF, 0x2B3340)
    static let card2 = dynamic(0xF7F4EC, 0x282F3A)
    static let field = dynamic(0xF2EDE0, 0x333B47)
    static let line = dynamic(0xE7E2D6, 0x363E4A)
    static let line2 = dynamic(0xCFC9BB, 0x4D5969)
    static let text = dynamic(0x2B3340, 0xF2EDE0)
    static let text2 = dynamic(0x5B6573, 0xC4BFB3)
    static let text3 = dynamic(0x7A828D, 0x959AA0)
    /// Selected chips, links and other emphasised text: ash in light mode, ivory in dark mode.
    static let accent = dynamic(0x4D5969, 0xF2EDE0)
    /// Filled buttons: deep ash with ivory text, or ivory with ash text.
    static let primary = dynamic(0x2B3340, 0xF2EDE0)
    static let onPrimary = dynamic(0xF7F3E8, 0x2B3340)
    static let ok = dynamic(0x2F7D55, 0x7FC69A)
    static let warn = dynamic(0xA86412, 0xE8B865)
    static let bad = dynamic(0xC2413A, 0xEE8A80)
    static let info = dynamic(0x3767A6, 0x8FB5E6)
    static let selection = dynamic(0xF2EDE0, 0x3A4352)
    static let string = dynamic(0x2F7D55, 0x9FD4B0)
    static let number = dynamic(0x3767A6, 0x9DBFEA)
    static let literal = dynamic(0x8A4FB8, 0xC9A8E6)
    static let spark = dynamic(0x4D5969, 0xD4CFC2)
    static let railText = Color(hex: 0xB9B4A8)
    static let railOn = Color(hex: 0xF2EDE0)
    static let railOnBackground = Color(hex: 0xF2EDE0).opacity(0.13)

    /// The text colour and the soft background for a status: green, blue, amber or red.
    static func tone(for record: HTTPRecord) -> (fg: Color, bg: Color) {
        if case .failed = record.state { return tone(status: 500) }
        guard record.state == .completed, let status = record.statusCode else { return (text2, field) }
        return tone(status: status)
    }

    static func tone(status: Int) -> (fg: Color, bg: Color) {
        switch status {
        case 500...: (bad, dynamic(0xFBE9E6, 0x3E2A2C))
        case 400..<500: (warn, dynamic(0xFAF0DC, 0x3B3426))
        case 300..<400: (info, dynamic(0xE6EEF8, 0x26344A))
        default: (ok, dynamic(0xE6F2EA, 0x243A31))
        }
    }

    static func dynamic(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? NSColor(hex: dark) : NSColor(hex: light)
        })
    }
}

extension NSColor {
    convenience init(hex: UInt32) {
        self.init(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}

extension Color {
    init(hex: UInt32) { self.init(nsColor: NSColor(hex: hex)) }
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

/// A round-cornered on/off filter chip: outlined in ash (or ivory) when on.
struct Chip: View {
    let title: String
    var systemImage: String?
    @Binding var isOn: Bool
    var help: String = ""

    var body: some View {
        Button {
            isOn.toggle()
        } label: {
            HStack(spacing: 4) {
                if let systemImage { Image(systemName: systemImage).imageScale(.small) }
                Text(title)
            }
            .font(.system(size: 11.5, weight: .medium))
            .padding(.horizontal, 9)
            .frame(height: 22)
            .foregroundStyle(isOn ? Theme.accent : Theme.text2)
            .overlay(Capsule().strokeBorder(isOn ? Theme.accent : Theme.line2))
            .pigeonGlass(in: Capsule(), fallback: isOn ? Theme.selection : .clear,
                         tint: isOn ? Theme.accent.opacity(0.18) : nil, interactive: true)
            .contentShape(Capsule())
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
        Group {
            if #available(macOS 27, *) {
                pickerStyle(.tabs)
            } else {
                pickerStyle(.segmented).tint(Theme.accent)
            }
        }
        .labelsHidden()
        .controlSize(.small)
        .fixedSize()
    }
}

/// A row of choices with a raised selection, such as Tree / JSON / Raw.
struct Segmented<Value: Hashable>: View {
    let options: [(label: String, value: Value)]
    @Binding var selection: Value
    var height: CGFloat = 22
    var fontSize: CGFloat = 11.5

    var body: some View {
        HStack(spacing: 0) {
            ForEach(options.indices, id: \.self) { index in
                let option = options[index]
                let selected = option.value == selection
                Button {
                    selection = option.value
                } label: {
                    Text(option.label)
                        .font(.system(size: fontSize, weight: selected ? .medium : .regular))
                        .lineLimit(1)
                        .padding(.horizontal, fontSize < 11 ? 6 : 9)
                        .frame(height: height)
                        .foregroundStyle(selected ? Theme.text : Theme.text2)
                        .background(selected ? Theme.bg : Color.clear, in: RoundedRectangle(cornerRadius: 5))
                        .shadow(color: selected ? Color.black.opacity(0.08) : .clear, radius: 1, y: 0.5)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(2)
        .pigeonGlass(in: RoundedRectangle(cornerRadius: 7), fallback: Theme.field)
        .fixedSize()
    }
}

/// A bordered panel with a title bar: each part of a call's details, each Setup group, each override group.
struct Panel<Accessory: View, Content: View>: View {
    let title: String
    var meta: String?
    var metaColor: Color = Theme.text2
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
            content()
        }
        .background(Theme.card)
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.line))
    }
}

extension Panel where Accessory == EmptyView {
    init(title: String, meta: String? = nil, metaColor: Color = Theme.text2, @ViewBuilder content: @escaping () -> Content) {
        self.init(title: title, meta: meta, metaColor: metaColor, accessory: { EmptyView() }, content: content)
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
