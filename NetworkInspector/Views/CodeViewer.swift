import AppKit
import CodeEditor
import InspectorCore
import SwiftUI

/// Maps color schemes and content types to `CodeEditor` themes and languages.
enum CodeAppearance {
    static let highlightrCharacterLimit = 50_000

    static func theme(for colorScheme: ColorScheme) -> CodeEditor.ThemeName {
        CodeEditor.ThemeName(rawValue: colorScheme == .dark ? "xcode-dark" : "xcode")
    }

    static func language(contentType: String?, body: String? = nil, isJSON: Bool = false) -> CodeEditor.Language {
        if isJSON { return .json }
        let lowered = contentType?.lowercased() ?? ""
        if lowered.contains("json") { return .json }
        if lowered.contains("xml") || lowered.contains("html") || lowered.contains("svg") { return .xml }
        if lowered.contains("javascript") || lowered.contains("ecmascript") { return .javascript }
        if lowered.contains("css") { return .css }
        if let trimmed = body?.trimmingCharacters(in: .whitespacesAndNewlines) {
            if trimmed.hasPrefix("{") || trimmed.hasPrefix("[") { return .json }
            if trimmed.hasPrefix("<") { return .xml }
        }
        return CodeEditor.Language(rawValue: "plaintext")
    }
}

/// Read-only syntax-highlighted code viewer backed by AppKit `NSTextView` for small non-JSON snippets.
/// `Equatable` avoids re-triggering Highlightr when unrelated parent state updates.
struct HighlightedCodeView: View, Equatable {
    let source: String
    let language: CodeEditor.Language
    let theme: CodeEditor.ThemeName

    var body: some View {
        CodeEditor(
            source: source,
            language: language,
            theme: theme,
            fontSize: .constant(12),
            flags: [.selectable]
        )
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .overlay(RoundedRectangle(cornerRadius: 6).stroke(.separator, lineWidth: 1))
    }
}

/// Dynamic Xcode Light/Dark colors matching `xcode.min.css` and `xcode-dark.min.css` so appearance
/// changes do not require re-tokenizing large documents.
enum JSONCodeTheme {
    private static func dynamicColor(light: (CGFloat, CGFloat, CGFloat), dark: (CGFloat, CGFloat, CGFloat)) -> NSColor {
        NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            let rgb = isDark ? dark : light
            return NSColor(srgbRed: rgb.0 / 255, green: rgb.1 / 255, blue: rgb.2 / 255, alpha: 1)
        }
    }

    static let background = dynamicColor(light: (255, 255, 255), dark: (31, 32, 36))
    static let plain = dynamicColor(light: (0, 0, 0), dark: (255, 255, 255))
    static let key = dynamicColor(light: (131, 108, 40), dark: (191, 133, 85))
    static let string = dynamicColor(light: (196, 26, 22), dark: (252, 106, 93))
    static let number = dynamicColor(light: (28, 0, 207), dark: (65, 161, 192))
    static let literal = dynamicColor(light: (170, 13, 145), dark: (252, 95, 163))
}

/// Pre-built attributed text passed from a background rendering task to the main thread (`NSAttributedString`
/// is built once and never mutated after construction).
struct AttributedCodeBox: @unchecked Sendable, Equatable {
    let id = UUID()
    let attributedString: NSAttributedString
    let wrapsLines: Bool

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.id == rhs.id && lhs.wrapsLines == rhs.wrapsLines
    }
}

enum JSONCodeRenderer {
    /// Highlights `text` with `JSONSyntaxHighlighter` when `highlightJSON` is true, or wraps plain monospaced
    /// text otherwise. Safe to call off the main actor.
    nonisolated static func render(text: String, highlightJSON: Bool) -> AttributedCodeBox {
        let font = NSFont.monospacedSystemFont(ofSize: 12, weight: .regular)
        let result = NSMutableAttributedString(
            string: text,
            attributes: [.font: font, .foregroundColor: JSONCodeTheme.plain]
        )

        if highlightJSON {
            let keyColor = JSONCodeTheme.key
            let stringColor = JSONCodeTheme.string
            let numberColor = JSONCodeTheme.number
            let literalColor = JSONCodeTheme.literal

            result.beginEditing()
            JSONSyntaxHighlighter.forEachToken(in: text) { location, length, kind in
                let color: NSColor
                switch kind {
                case .key: color = keyColor
                case .string: color = stringColor
                case .number: color = numberColor
                case .literal: color = literalColor
                }
                result.addAttribute(.foregroundColor, value: color, range: NSRange(location: location, length: length))
            }
            result.endEditing()
        }

        return AttributedCodeBox(
            attributedString: NSAttributedString(attributedString: result),
            wrapsLines: shouldWrapLines(in: text)
        )
    }

    /// Minified payloads without newlines wrap tens of thousands of lines on every split resize; scroll horizontally instead.
    nonisolated private static func shouldWrapLines(in text: String) -> Bool {
        let sampleLimit = 8_192
        guard text.utf8.count > sampleLimit else { return true }
        return text.utf8.prefix(sampleLimit).contains(0x0A)
    }
}

/// Fast read-only code viewer using non-contiguous TextKit layout so multi-megabyte JSON renders smoothly.
struct FastCodeTextView: NSViewRepresentable, Equatable {
    let content: AttributedCodeBox

    final class Coordinator {
        var renderedID: UUID?
        var renderedWrapsLines: Bool?
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> NSScrollView {
        let textStorage = NSTextStorage()
        let layoutManager = NSLayoutManager()
        layoutManager.allowsNonContiguousLayout = true
        textStorage.addLayoutManager(layoutManager)

        let textContainer = NSTextContainer(
            size: NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        )
        textContainer.widthTracksTextView = content.wrapsLines
        layoutManager.addTextContainer(textContainer)

        let textView = NSTextView(frame: .zero, textContainer: textContainer)
        textView.isEditable = false
        textView.isSelectable = true
        textView.isRichText = false
        textView.allowsUndo = false
        textView.usesFindBar = true
        textView.isIncrementalSearchingEnabled = true
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.isAutomaticSpellingCorrectionEnabled = false
        textView.isContinuousSpellCheckingEnabled = false
        textView.isGrammarCheckingEnabled = false
        textView.isAutomaticLinkDetectionEnabled = false
        textView.textContainerInset = NSSize(width: 8, height: 8)
        textView.drawsBackground = true
        textView.backgroundColor = JSONCodeTheme.background
        textView.isVerticallyResizable = true
        textView.minSize = NSSize(width: 0, height: 0)
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)

        let scrollView = NSScrollView()
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.borderType = .noBorder
        scrollView.drawsBackground = true
        scrollView.backgroundColor = JSONCodeTheme.background
        scrollView.documentView = textView

        applyContent(to: scrollView, coordinator: context.coordinator)
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        applyContent(to: scrollView, coordinator: context.coordinator)
    }

    private func applyContent(to scrollView: NSScrollView, coordinator: Coordinator) {
        guard let textView = scrollView.documentView as? NSTextView else { return }

        if coordinator.renderedWrapsLines != content.wrapsLines {
            coordinator.renderedWrapsLines = content.wrapsLines
            scrollView.hasHorizontalScroller = !content.wrapsLines
            textView.isHorizontallyResizable = !content.wrapsLines
            textView.autoresizingMask = content.wrapsLines ? [.width] : []
            textView.textContainer?.widthTracksTextView = content.wrapsLines
            if content.wrapsLines {
                let width = scrollView.contentSize.width
                if width > 0 {
                    textView.frame.size.width = width
                    textView.textContainer?.containerSize = NSSize(width: width, height: CGFloat.greatestFiniteMagnitude)
                }
            } else {
                textView.textContainer?.containerSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
            }
        }

        guard coordinator.renderedID != content.id else { return }
        coordinator.renderedID = content.id
        textView.textStorage?.setAttributedString(content.attributedString)
        textView.scrollToBeginningOfDocument(nil)
    }
}

/// Framed container around `FastCodeTextView` matching `HighlightedCodeView`.
struct FramedCodeTextView: View, Equatable {
    let content: AttributedCodeBox

    var body: some View {
        FastCodeTextView(content: content)
            .equatable()
            .clipShape(RoundedRectangle(cornerRadius: 6))
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(.separator, lineWidth: 1))
    }
}
