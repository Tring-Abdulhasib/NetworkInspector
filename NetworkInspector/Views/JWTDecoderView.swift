import AppKit
import InspectorCore
import SwiftUI

/// A JWT decoder, as on jwt.io: the encoded token on the left, coloured by part, and on the right its
/// header and payload decoded, the time limits, and a check of the signature with a secret or public key.
struct JWTDecoderView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let decoder = model.jwtDecoder
        VStack(spacing: 0) {
            ScreenHeader(title: "JWT", subtitle: "Decode a JSON Web Token and check its signature. Nothing leaves this Mac.") {
                Button("Paste") {
                    if let text = NSPasteboard.general.string(forType: .string) { decoder.open(text, source: nil) }
                }
                .buttonStyle(.header)
                .help("Decode the token on the clipboard")
                Button("Sample") { decoder.loadSample() }
                    .buttonStyle(.header)
                    .help("Load a sample token signed with a known secret")
                Button("Clear") { decoder.clear() }
                    .buttonStyle(.header)
                    .disabled(decoder.token.isEmpty)
            }
            .overlay(alignment: .bottom) { Rectangle().fill(Theme.line).frame(height: 1) }
            HSplitView {
                EncodedPane(decoder: decoder)
                    .frame(minWidth: 300, maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                DecodedPane(decoder: decoder)
                    .frame(minWidth: 380, maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        }
        .background(Theme.bg)
    }
}

/// The colours jwt.io gives each part, used for the token and for the matching panels.
enum JWTColors {
    private static func dynamic(light: (CGFloat, CGFloat, CGFloat), dark: (CGFloat, CGFloat, CGFloat)) -> NSColor {
        NSColor(name: nil) { appearance in
            let rgb = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
            return NSColor(srgbRed: rgb.0 / 255, green: rgb.1 / 255, blue: rgb.2 / 255, alpha: 1)
        }
    }

    static let header = dynamic(light: (0xD9, 0x1A, 0x5B), dark: (0xFF, 0x6B, 0x9A))
    static let payload = dynamic(light: (0x9B, 0x3F, 0xC8), dark: (0xD3, 0x96, 0xF5))
    static let signature = dynamic(light: (0x0A, 0x86, 0xB8), dark: (0x5C, 0xC8, 0xF0))
    static let dot = dynamic(light: (0x8A, 0x91, 0x9C), dark: (0x9A, 0x96, 0x8C))

    static func color(_ part: JWT.Part) -> Color {
        switch part {
        case .header: Color(nsColor: header)
        case .payload: Color(nsColor: payload)
        case .signature: Color(nsColor: signature)
        }
    }
}

// MARK: - Encoded

private struct EncodedPane: View {
    @Bindable var decoder: JWTDecoderModel

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                SectionLabel("Encoded token")
                Spacer()
                if decoder.jwt != nil {
                    Button("Copy") { Clipboard.copy(decoder.jwt?.token ?? decoder.token) }
                        .buttonStyle(.action)
                }
            }
            ZStack(alignment: .topLeading) {
                JWTTokenEditor(text: $decoder.token)
                if decoder.token.isEmpty {
                    Text("Paste a JWT here: eyJhbGciOi…\nA “Bearer ” prefix and line breaks are fine.")
                        .font(.system(size: 13, design: .monospaced))
                        .foregroundStyle(Theme.text3)
                        .padding(.horizontal, 15)
                        .padding(.vertical, 12)
                        .allowsHitTesting(false)
                }
            }
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.line))
            DecodeStatus(decoder: decoder)
        }
        .padding(18)
    }
}

private struct DecodeStatus: View {
    let decoder: JWTDecoderModel

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            switch decoder.decoded {
            case .success(let jwt):
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.ok)
                    Text("Decoded").font(.system(size: 12, weight: .semibold))
                    Text([jwt.algorithm, jwt.type].compactMap { $0 }.joined(separator: " · "))
                        .font(.system(size: 12, design: .monospaced)).foregroundStyle(Theme.text2)
                    Spacer()
                    Text(Format.bytes(jwt.token.utf8.count)).font(.system(size: 11.5)).foregroundStyle(Theme.text3)
                }
                HStack(spacing: 12) {
                    ForEach(JWT.Part.allCases, id: \.self) { part in
                        HStack(spacing: 5) {
                            Circle().fill(JWTColors.color(part)).frame(width: 7, height: 7)
                            Text(part.rawValue.capitalized).font(.system(size: 11.5)).foregroundStyle(Theme.text2)
                        }
                    }
                }
            case .failure(let error):
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Theme.bad)
                    Text(error.localizedDescription).font(.system(size: 12)).foregroundStyle(Theme.bad)
                        .fixedSize(horizontal: false, vertical: true)
                }
            case nil:
                EmptyView()
            }
            if let source = decoder.source {
                Text(source).font(.system(size: 11.5)).foregroundStyle(Theme.text2).lineLimit(2)
            }
        }
    }
}

/// An editable text view that colours the token's header, payload and signature, and wraps it anywhere.
private struct JWTTokenEditor: NSViewRepresentable {
    @Binding var text: String

    func makeCoordinator() -> Coordinator { Coordinator(text: $text) }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSTextView.scrollableTextView()
        scrollView.drawsBackground = false
        scrollView.hasVerticalScroller = true
        guard let textView = scrollView.documentView as? NSTextView else { return scrollView }
        textView.delegate = context.coordinator
        textView.isRichText = false
        textView.allowsUndo = true
        textView.drawsBackground = false
        textView.font = Self.font
        textView.textContainerInset = NSSize(width: 10, height: 12)
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.isAutomaticSpellingCorrectionEnabled = false
        textView.isContinuousSpellCheckingEnabled = false
        textView.isGrammarCheckingEnabled = false
        textView.smartInsertDeleteEnabled = false
        textView.string = text
        Self.colorize(textView)
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        context.coordinator.text = $text
        guard let textView = scrollView.documentView as? NSTextView, textView.string != text else { return }
        textView.string = text
        Self.colorize(textView)
    }

    static let font = NSFont.monospacedSystemFont(ofSize: 13, weight: .regular)

    static func colorize(_ textView: NSTextView) {
        guard let storage = textView.textStorage else { return }
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakMode = .byCharWrapping
        paragraph.lineSpacing = 3
        let colors = [JWTColors.header, JWTColors.payload, JWTColors.signature]
        let string = storage.string as NSString
        storage.beginEditing()
        storage.setAttributes([.font: font, .paragraphStyle: paragraph, .foregroundColor: colors[0]],
                              range: NSRange(location: 0, length: string.length))
        var part = 0
        var start = 0
        for index in 0..<string.length where string.character(at: index) == 0x2E { // "."
            storage.addAttribute(.foregroundColor, value: colors[min(part, 2)],
                                 range: NSRange(location: start, length: index - start))
            storage.addAttribute(.foregroundColor, value: JWTColors.dot, range: NSRange(location: index, length: 1))
            part += 1
            start = index + 1
        }
        storage.addAttribute(.foregroundColor, value: colors[min(part, 2)],
                             range: NSRange(location: start, length: string.length - start))
        storage.endEditing()
        textView.typingAttributes = [.font: font, .paragraphStyle: paragraph, .foregroundColor: colors[min(part, 2)]]
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var text: Binding<String>

        init(text: Binding<String>) { self.text = text }

        func textDidChange(_ notification: Notification) {
            guard let textView = notification.object as? NSTextView else { return }
            text.wrappedValue = textView.string
            JWTTokenEditor.colorize(textView)
        }
    }
}

// MARK: - Decoded

private struct DecodedPane: View {
    let decoder: JWTDecoderModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if let jwt = decoder.jwt {
                    ValidityBanner(jwt: jwt)
                    PartPanel(part: .header, title: "Header", meta: "Algorithm and token type",
                              json: jwt.headerJSON, fields: jwt.headerFields)
                    PartPanel(part: .payload, title: "Payload",
                              meta: "\(jwt.claims.count) claim\(jwt.claims.count == 1 ? "" : "s")",
                              json: jwt.payloadJSON, fields: jwt.claims)
                    SignaturePanel(decoder: decoder, jwt: jwt)
                } else {
                    EmptyDecoded()
                }
            }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

private struct EmptyDecoded: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionLabel("Decoded")
            Text("The header and payload appear here, with each claim explained and the expiry checked. "
                 + "Enter the secret or public key to verify the signature.")
                .font(.system(size: 12.5))
                .foregroundStyle(Theme.text2)
                .fixedSize(horizontal: false, vertical: true)
            Text("Tip: in a call's details, click the JWT ▸ tag before any token to open it here.")
                .font(.system(size: 12))
                .foregroundStyle(Theme.text3)
        }
        .padding(.top, 2)
    }
}

/// Expired, not yet valid, or valid until when, from `exp` and `nbf`.
private struct ValidityBanner: View {
    let jwt: JWT

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let (icon, text, fg, bg) = describe(jwt.validity(at: context.date), now: context.date)
            HStack(spacing: 8) {
                Image(systemName: icon)
                Text(text).font(.system(size: 12.5, weight: .medium))
                Spacer()
            }
            .foregroundStyle(fg)
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(bg, in: RoundedRectangle(cornerRadius: 8))
        }
    }

    private func describe(_ validity: JWT.Validity, now: Date) -> (String, String, Color, Color) {
        switch validity {
        case .expired(let date):
            ("clock.badge.xmark", "Expired \(Self.relative(date, now)) · \(Self.absolute(date))",
             Theme.bad, Color.Palette.errorBackground)
        case .notYetValid(let date):
            ("clock.badge.exclamationmark", "Not valid until \(Self.absolute(date)) (\(Self.relative(date, now)))",
             Theme.warn, Color.Palette.warningBackground)
        case .valid(let until?):
            ("clock.badge.checkmark", "Valid · expires \(Self.relative(until, now)) · \(Self.absolute(until))",
             Theme.ok, Color.Palette.successBackground)
        case .valid(nil):
            ("clock.badge.checkmark", "Valid · no expiry time", Theme.ok, Color.Palette.successBackground)
        case .noLimit:
            ("clock", "No expiry time (exp): the token doesn't run out by itself", Theme.info, Color.Palette.infoBackground)
        }
    }

    static func relative(_ date: Date, _ now: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .full
        return formatter.localizedString(for: date, relativeTo: now)
    }

    static func absolute(_ date: Date) -> String {
        date.formatted(date: .abbreviated, time: .standard)
    }
}

private enum PartView: String, CaseIterable, Identifiable {
    case json = "JSON"
    case claims = "Claims"
    var id: String { rawValue }
}

/// The decoded header or payload: as JSON, or as a table of claims with what each one means.
private struct PartPanel: View {
    let part: JWT.Part
    let title: String
    let meta: String
    let json: String
    let fields: [JWT.Claim]
    @State private var view: PartView = .json
    @State private var rendered: AttributedCodeBox?

    var body: some View {
        Panel(title: title, meta: meta) {
            HStack(spacing: 6) {
                Picker("View", selection: $view) {
                    ForEach(PartView.allCases) { Text($0.rawValue).tag($0) }
                }
                .pigeonTabs()
                .disabled(fields.isEmpty)
                Button { Clipboard.copy(json) } label: { Text("Copy").font(.system(size: 11)).lineLimit(1) }
                    .buttonStyle(.borderless)
                    .fixedSize()
                    .help("Copy the decoded \(title.lowercased())")
            }
        } content: {
            VStack(spacing: 0) {
                Rectangle().fill(JWTColors.color(part)).frame(height: 2)
                if view == .claims, !fields.isEmpty {
                    ClaimsTable(fields: fields)
                } else if let rendered {
                    FramedCodeTextView(content: rendered)
                        .equatable()
                        .frame(height: min(360, CGFloat(json.components(separatedBy: "\n").count) * 15 + 18))
                        .padding(8)
                }
            }
        }
        .onChange(of: json, initial: true) {
            rendered = JSONCodeRenderer.render(text: json, highlightJSON: json.hasPrefix("{"))
        }
    }
}

private struct ClaimsTable: View {
    let fields: [JWT.Claim]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(fields) { field in
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text(field.name)
                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                        .frame(width: 110, alignment: .leading)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(field.value)
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundStyle(field.stringValue != nil ? Theme.string : Theme.number)
                            .textSelection(.enabled)
                            .lineLimit(4)
                        if let date = field.date {
                            Text("\(date.formatted(date: .abbreviated, time: .standard)) · \(ValidityBanner.relative(date, .now))")
                                .font(.system(size: 11.5))
                                .foregroundStyle(Theme.text)
                        }
                        if let meaning = field.meaning {
                            Text(meaning).font(.system(size: 11.5)).foregroundStyle(Theme.text2)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .overlay(alignment: .bottom) { Rectangle().fill(Theme.line).frame(height: 1) }
                .contextMenu {
                    Button("Copy Value") { Clipboard.copy(field.stringValue ?? field.value) }
                    Button("Copy Name") { Clipboard.copy(field.name) }
                }
            }
        }
    }
}

/// Verify Signature: a secret for HS algorithms, a public key for RS, PS, ES and EdDSA.
private struct SignaturePanel: View {
    @Bindable var decoder: JWTDecoderModel
    let jwt: JWT

    var body: some View {
        Panel(title: "Signature", meta: jwt.algorithm.map { "Verify · \($0)" } ?? "Verify") {
            VStack(alignment: .leading, spacing: 0) {
                Rectangle().fill(JWTColors.color(.signature)).frame(height: 2)
                VStack(alignment: .leading, spacing: 10) {
                    formula
                    keyInput
                    result
                }
                .padding(12)
                PanelNote("The secret and key stay on this Mac and are not saved.")
            }
        }
    }

    private var hashName: String {
        guard let algorithm = jwt.algorithm, algorithm.count >= 5 else { return "SHA256" }
        return "SHA" + algorithm.suffix(3)
    }

    /// jwt.io's reminder of what is signed: `HMACSHA256(base64UrlEncode(header) + "." + base64UrlEncode(payload), secret)`.
    @ViewBuilder
    private var formula: some View {
        let function = switch jwt.keyKind {
        case .secret: "HMAC\(hashName)"
        case .rsa: (jwt.algorithm?.hasPrefix("PS") == true ? "RSASSA-PSS-" : "RSA") + hashName
        case .ec: "ECDSA\(hashName)"
        case .eddsa: "Ed25519"
        case .none, .unknown: jwt.algorithm ?? "?"
        }
        if jwt.keyKind != .none {
            (Text(function + "(\n  ")
                + Text("base64UrlEncode(header)").foregroundColor(JWTColors.color(.header))
                + Text(" + \".\" +\n  ")
                + Text("base64UrlEncode(payload)").foregroundColor(JWTColors.color(.payload))
                + Text(",\n  " + (jwt.keyKind == .secret ? "secret" : "publicKey") + "\n)"))
                .font(.system(size: 11.5, design: .monospaced))
                .foregroundStyle(Theme.text2)
                .textSelection(.enabled)
        }
    }

    @ViewBuilder
    private var keyInput: some View {
        switch jwt.keyKind {
        case .secret:
            VStack(alignment: .leading, spacing: 6) {
                TextField("", text: $decoder.secret, prompt: Text("Shared secret"))
                    .textFieldStyle(.plain)
                    .font(.system(size: 12.5, design: .monospaced))
                    .autocorrectionDisabled()
                    .padding(.horizontal, 9)
                    .frame(height: 30)
                    .background(Theme.field, in: RoundedRectangle(cornerRadius: 6))
                    .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Theme.line2))
                Toggle("Secret is base64 encoded", isOn: $decoder.secretIsBase64)
                    .toggleStyle(.checkbox)
                    .font(.system(size: 12))
            }
        case .rsa, .ec, .eddsa:
            ZStack(alignment: .topLeading) {
                TextEditor(text: $decoder.publicKey)
                    .font(.system(size: 11.5, design: .monospaced))
                    .autocorrectionDisabled()
                    .scrollContentBackground(.hidden)
                    .padding(6)
                if decoder.publicKey.isEmpty {
                    Text("-----BEGIN PUBLIC KEY-----\n…\n-----END PUBLIC KEY-----\n\nOr a certificate, a JWK, or a JWK Set (the key with the token's kid is used).")
                        .font(.system(size: 11.5, design: .monospaced))
                        .foregroundStyle(Theme.text3)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 6)
                        .allowsHitTesting(false)
                }
            }
            .frame(height: 150)
            .background(Theme.field, in: RoundedRectangle(cornerRadius: 6))
            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Theme.line2))
        case .none, .unknown:
            EmptyView()
        }
    }

    @ViewBuilder
    private var result: some View {
        let (icon, text, color): (String, String, Color) = switch decoder.verification {
        case .verified: ("checkmark.seal.fill", "Signature verified", Theme.ok)
        case .invalid: ("xmark.seal.fill", "Invalid signature", Theme.bad)
        case .unsigned: ("exclamationmark.shield", "Unsigned token (alg: none): anyone could have written it", Theme.warn)
        case .needsKey:
            ("key", jwt.keyKind == .secret ? "Enter the secret to check the signature"
                : "Paste the public key to check the signature", Theme.text2)
        case .unsupported(let message): ("questionmark.circle", message, Theme.text2)
        case .keyError(let message): ("exclamationmark.triangle.fill", message, Theme.warn)
        }
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: icon)
            Text(text).font(.system(size: 12.5, weight: .medium)).fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(color)
        if let keyID = jwt.keyID, jwt.keyKind != .secret {
            Text("Signed with key ID “\(keyID)”").font(.system(size: 11.5)).foregroundStyle(Theme.text2).textSelection(.enabled)
        }
    }
}

// MARK: - Decode tags

/// The small "JWT" tag shown just before a token wherever one appears: headers, query parameters, table
/// rows, the JSON tree and the code view. A click opens the token in the JWT screen.
struct JWTDecodeTag: View {
    @Environment(AppModel.self) private var model
    let token: String
    /// Where the token was seen, shown in the decoder: "Header Authorization".
    var source: String?

    var body: some View {
        Button {
            model.openInDecoder(token, source: source)
        } label: {
            Text(JWTDecodeTag.label)
                .font(.system(size: 9.5, weight: .bold))
                .tracking(0.3)
                .foregroundStyle(Color(nsColor: JWTColors.payload))
                .padding(.horizontal, 5)
                .frame(height: 15)
                .background(Color(nsColor: JWTColors.payload).opacity(0.12), in: RoundedRectangle(cornerRadius: 4))
                .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Color(nsColor: JWTColors.payload).opacity(0.45)))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .fixedSize()
        .help("Decode this JWT")
        .accessibilityLabel("Decode JWT")
    }

    static let label = "JWT ▸"

    /// The same tag drawn as an image, for text views: placed before each token as a clickable attachment.
    /// Drawn when shown, so it follows light and dark.
    nonisolated static func attachmentImage() -> NSImage {
        let tagFont = NSFont.systemFont(ofSize: 9.5, weight: .bold)
        let text = label as NSString
        let textSize = text.size(withAttributes: [.font: tagFont, .kern: 0.3])
        let size = NSSize(width: ceil(textSize.width) + 10, height: 15)
        let image = NSImage(size: NSSize(width: size.width + 4, height: size.height), flipped: false) { _ in
            let rect = NSRect(origin: .zero, size: size).insetBy(dx: 0.5, dy: 0.5)
            let path = NSBezierPath(roundedRect: rect, xRadius: 4, yRadius: 4)
            JWTColors.payload.withAlphaComponent(0.12).setFill()
            path.fill()
            JWTColors.payload.withAlphaComponent(0.45).setStroke()
            path.lineWidth = 1
            path.stroke()
            text.draw(at: NSPoint(x: 5, y: (size.height - textSize.height) / 2),
                      withAttributes: [.font: tagFont, .kern: 0.3, .foregroundColor: JWTColors.payload])
            return true
        }
        image.accessibilityDescription = "Decode JWT"
        return image
    }

    /// The link a code-view tag carries. It is handled in the app and never leaves it.
    nonisolated static func link(for token: String) -> URL? {
        var components = URLComponents()
        components.scheme = "pigeon-jwt"
        components.host = "decode"
        components.queryItems = [URLQueryItem(name: "token", value: token)]
        return components.url
    }

    nonisolated static func token(fromLink url: URL) -> String? {
        guard url.scheme == "pigeon-jwt" else { return nil }
        return URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "token" }?.value
    }
}
