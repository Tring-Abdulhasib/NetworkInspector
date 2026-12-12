import CodeEditor
import SwiftUI

/// Maps color schemes and content types to `CodeEditor` themes and languages.
enum CodeAppearance {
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

/// Read-only syntax-highlighted code viewer backed by AppKit `NSTextView`.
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
