import AppKit
import InspectorCore
import SwiftUI

/// A small request builder, as in mockup D: request tabs, the address line, then the request on the left and
/// the response on the right. Paste a cURL command or open a captured call, edit it, send it, read the answer.
struct ComposerView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let composer = model.composer
        VStack(spacing: 0) {
            ComposerTabStrip(composer: composer)
            if let index = composer.selectedIndex {
                let id = composer.tabs[index].id
                let request = Binding(get: { composer.tabs[index] }, set: { composer.tabs[index] = $0 })
                RequestLine(request: request, composer: composer)
                HSplitView {
                    RequestEditor(request: request, composer: composer)
                        .frame(minWidth: 320, maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    ResponsePane(state: composer.responses[id])
                        .frame(minWidth: 320, maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                }
                .id(id)
            } else {
                Spacer()
            }
        }
        .background(Theme.bg)
    }
}

// MARK: - Tabs

private struct ComposerTabStrip: View {
    @Bindable var composer: ComposerModel
    @State private var showingPaste = false

    var body: some View {
        HStack(alignment: .bottom, spacing: 4) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .bottom, spacing: 4) {
                    ForEach(composer.tabs) { tab in
                        ComposerTab(method: tab.method, title: tab.title, isSelected: tab.id == composer.selectedID,
                                    isSending: composer.responses[tab.id] == .sending,
                                    select: { composer.selectedID = tab.id },
                                    close: { composer.close(tab.id) })
                            .contextMenu {
                                Button("Duplicate") { composer.duplicate(tab.id) }
                                Button("Copy as cURL") { Clipboard.copy(tab.curlCommand) }
                                Divider()
                                Button("Close") { composer.close(tab.id) }
                            }
                    }
                    Button { composer.newTab() } label: {
                        Text("+").font(.system(size: 13)).foregroundStyle(Theme.text2).frame(width: 28, height: 30)
                    }
                    .buttonStyle(.plain)
                    .help("New request (⌘T)")
                    .keyboardShortcut("t", modifiers: .command)
                }
            }
            Spacer(minLength: 8)
            Button("Paste cURL…") { showingPaste = true }
                .buttonStyle(.header)
                .padding(.bottom, 4)
                .help("Import a cURL command, as copied from Chrome, Safari, Postman or Traffic")
        }
        .padding(.horizontal, 18)
        .padding(.top, 8)
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.line).frame(height: 1) }
        .sheet(isPresented: $showingPaste) { PasteCurlSheet(composer: composer) }
    }
}

private struct ComposerTab: View {
    let method: String
    let title: String
    let isSelected: Bool
    let isSending: Bool
    let select: () -> Void
    let close: () -> Void
    @State private var isHovering = false

    var body: some View {
        let label = title.hasPrefix(method + " ") ? String(title.dropFirst(method.count + 1)) : title
        HStack(spacing: 6) {
            if isSending { ProgressView().controlSize(.mini) }
            Text(method).font(.system(size: 10.5, design: .monospaced)).foregroundStyle(Theme.text2)
            Text(label).lineLimit(1).truncationMode(.middle).frame(maxWidth: 200, alignment: .leading)
            Button(action: close) { Text("×").foregroundStyle(Theme.text3) }
                .buttonStyle(.plain)
                .opacity(isSelected || isHovering ? 1 : 0.6)
                .help("Close")
        }
        .font(.system(size: 12))
        .foregroundStyle(isSelected ? Theme.text : Theme.text2)
        .padding(.horizontal, 12)
        .frame(height: 30)
        .background(isSelected ? Theme.bg : Color.clear, in: UnevenRoundedRectangle(topLeadingRadius: 7, topTrailingRadius: 7))
        .overlay {
            if isSelected {
                UnevenRoundedRectangle(topLeadingRadius: 7, topTrailingRadius: 7)
                    .strokeBorder(Theme.line)
                    .mask(Rectangle().padding(.bottom, -1).offset(y: -1))
            }
        }
        .offset(y: isSelected ? 1 : 0)
        .contentShape(Rectangle())
        .onTapGesture(perform: select)
        .onHover { isHovering = $0 }
    }
}

private struct PasteCurlSheet: View {
    @Bindable var composer: ComposerModel
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Paste a cURL command").font(.headline)
            TextEditor(text: $text)
                .font(.system(.body, design: .monospaced))
                .frame(minWidth: 560, minHeight: 220)
                .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Theme.line2))
            if let error { Text(error).foregroundStyle(Theme.bad).font(.caption) }
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Import") {
                    if composer.importCurl(text) { dismiss() } else { error = composer.importMessage }
                }
                .keyboardShortcut(.defaultAction)
                .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(16)
        .onAppear {
            if let clip = NSPasteboard.general.string(forType: .string), CurlParser.looksLikeCurl(clip) { text = clip }
        }
    }
}

// MARK: - Request

/// The method, the address, Send and the ⋯ menu.
private struct RequestLine: View {
    @Binding var request: ComposedRequest
    let composer: ComposerModel

    static let methods = ["GET", "POST", "PUT", "PATCH", "DELETE", "HEAD", "OPTIONS"]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Menu {
                    ForEach(Self.methods + (Self.methods.contains(request.method) ? [] : [request.method]), id: \.self) { method in
                        Button(method) { request.method = method }
                    }
                } label: {
                    Text("\(request.method) ▾")
                        .font(.system(size: 12, design: .monospaced))
                        .padding(.horizontal, 10)
                        .frame(height: 32)
                        .foregroundStyle(Theme.text)
                        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Theme.line2))
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                TextField("https://api.example.com/v1/items, or paste a cURL command", text: $request.url)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12.5, design: .monospaced))
                    .padding(.horizontal, 10)
                    .frame(height: 32)
                    .background(Theme.bg, in: RoundedRectangle(cornerRadius: 6))
                    .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Theme.line2))
                    .onSubmit { composer.send(request.id) }
                    .onChange(of: request.url) { _, value in
                        // Pasting a cURL command into the address fills in the whole request, as in Postman.
                        if CurlParser.looksLikeCurl(value) { composer.replaceSelected(withCurl: value) }
                    }
                if composer.responses[request.id] == .sending {
                    Button("Cancel") { composer.cancel(request.id) }.buttonStyle(.field)
                } else {
                    Button("Send") { composer.send(request.id) }
                        .buttonStyle(.fieldProminent)
                        .keyboardShortcut(.return, modifiers: .command)
                        .help("Send (⌘↩)")
                        .disabled(request.url.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                Menu {
                    Button("Copy as cURL") { Clipboard.copy(request.curlCommand) }
                    Button("Copy URL") { Clipboard.copy(request.url) }
                    Divider()
                    Toggle("Follow Redirects", isOn: $request.followRedirects)
                } label: {
                    Image(systemName: "ellipsis")
                        .foregroundStyle(Theme.text2)
                        .frame(width: 32, height: 32)
                        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Theme.line2))
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .help("Copy as cURL · Copy URL · Follow redirects")
            }
            if let note = composer.importMessage {
                Label(note, systemImage: "info.circle").font(.system(size: 11.5)).foregroundStyle(Theme.warn)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.line).frame(height: 1) }
    }
}

private struct RequestEditor: View {
    @Binding var request: ComposedRequest
    let composer: ComposerModel
    @State private var section: Section = .params

    enum Section: String, CaseIterable, Identifiable {
        case params = "Params", headers = "Headers", body = "Body"
        var id: String { rawValue }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Picker("Request section", selection: $section) {
                    ForEach(Section.allCases) { section in
                        Text(label(for: section)).tag(section)
                    }
                }
                .pigeonTabs()
                Spacer()
                if section == .body { BodyTools(request: $request) }
            }
            switch section {
            case .params: QueryEditor(request: $request)
            case .headers: FieldsEditor(rows: $request.headers, namePrompt: "Header", valuePrompt: "Value")
            case .body: BodyEditor(request: $request)
            }
            Text("Sent straight to the server, not through the proxy.")
                .font(.system(size: 11.5)).foregroundStyle(Theme.text2)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
    }

    private func label(for section: Section) -> String {
        switch section {
        case .params:
            let count = request.queryParameters.count
            return count > 0 ? "Params (\(count))" : "Params"
        case .headers:
            let count = request.activeHeaders.count
            return count > 0 ? "Headers (\(count))" : "Headers"
        case .body:
            return request.body.isEmpty ? "Body" : "Body •"
        }
    }
}

/// Query parameters as rows, kept in sync with the URL both ways.
private struct QueryEditor: View {
    @Binding var request: ComposedRequest
    @State private var rows: [EditableField] = []
    @State private var lastWrittenURL: String?

    var body: some View {
        FieldsEditor(rows: $rows, namePrompt: "Parameter", valuePrompt: "Value")
            .onAppear { rows = request.queryParameters }
            .onChange(of: request.url) { _, url in
                if url != lastWrittenURL { rows = request.queryParameters }
            }
            .onChange(of: rows) { _, newRows in
                let url = request.settingQuery(newRows)
                guard url != request.url else { return }
                lastWrittenURL = url
                request.url = url
            }
    }
}

/// Editable name/value rows with on/off switches, in a bordered table.
private struct FieldsEditor: View {
    @Binding var rows: [EditableField]
    let namePrompt: String
    let valuePrompt: String

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                ForEach($rows) { $row in
                    HStack(spacing: 8) {
                        Toggle("", isOn: $row.isEnabled).labelsHidden().toggleStyle(.checkbox).help("Include")
                        TextField(namePrompt, text: $row.name)
                            .textFieldStyle(.plain)
                            .frame(width: 150)
                        TextField(valuePrompt, text: $row.value)
                            .textFieldStyle(.plain)
                            .foregroundStyle(Theme.text2)
                        Button { rows.removeAll { $0.id == row.id } } label: { Text("−").foregroundStyle(Theme.text3) }
                            .buttonStyle(.plain)
                            .help("Remove")
                    }
                    .font(.system(size: 12, design: .monospaced))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .opacity(row.isEnabled ? 1 : 0.5)
                    .overlay(alignment: .bottom) { Rectangle().fill(Theme.line).frame(height: 1) }
                }
                Button { rows.append(EditableField(name: "", value: "")) } label: {
                    Text("+ Add \(namePrompt.lowercased())")
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.accent)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.line))
        }
    }
}

/// Content-Type and Format JSON, beside the Body tab.
private struct BodyTools: View {
    @Binding var request: ComposedRequest
    @State private var formatError = false

    private static let types: [(label: String, value: String)] = [
        ("JSON", "application/json"),
        ("Form", "application/x-www-form-urlencoded"),
        ("Text", "text/plain"),
        ("XML", "application/xml"),
    ]

    var body: some View {
        Menu {
            ForEach(Self.types, id: \.value) { type in
                Button(type.label) { setContentType(type.value) }
            }
            Divider()
            Button("Automatic") { request.headers.removeAll { $0.name.caseInsensitiveCompare("Content-Type") == .orderedSame } }
        } label: {
            Text("Content-Type: \(shortType) ▾").font(.system(size: 11.5)).foregroundStyle(Theme.text2)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        if formatError {
            Text("The body isn't valid JSON.").font(.system(size: 11.5)).foregroundStyle(Theme.bad)
        }
        Button("Format JSON") { formatError = !BodyEditor.formatJSON(&request) }
            .buttonStyle(.plain)
            .font(.system(size: 11.5))
            .foregroundStyle(Theme.accent)
            .disabled(request.body.isEmpty)
    }

    private var shortType: String {
        guard let type = request.header("Content-Type") else { return "automatic" }
        return Self.types.first { $0.value == type }?.label ?? type
    }

    private func setContentType(_ value: String) {
        if let index = request.headers.firstIndex(where: { $0.name.caseInsensitiveCompare("Content-Type") == .orderedSame }) {
            request.headers[index].value = value
            request.headers[index].isEnabled = true
        } else {
            request.headers.append(EditableField(name: "Content-Type", value: value))
        }
    }
}

private struct BodyEditor: View {
    @Binding var request: ComposedRequest

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            TextEditor(text: $request.body)
                .font(.system(size: 11.5, design: .monospaced))
                .autocorrectionDisabled()
                .scrollContentBackground(.hidden)
                .padding(8)
                .background(Theme.bg, in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.line))
        }
    }

    /// Pretty-prints the body. False if it isn't valid JSON.
    static func formatJSON(_ request: inout ComposedRequest) -> Bool {
        guard let object = try? JSONSerialization.jsonObject(with: Data(request.body.utf8), options: [.fragmentsAllowed]),
              let data = try? JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]),
              let text = String(data: data, encoding: .utf8) else { return false }
        request.body = text
        return true
    }
}

// MARK: - Response

private struct ResponsePane: View {
    let state: ComposerModel.ResponseState?
    @State private var showHeaders = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            switch state {
            case nil:
                ContentUnavailableView("No response yet", systemImage: "paperplane",
                                       description: Text("Press Send (⌘↩). Requests go straight to the server, not through the proxy."))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .sending:
                ProgressView("Sending…").frame(maxWidth: .infinity, maxHeight: .infinity)
            case .failed(let reason):
                ContentUnavailableView("Request failed", systemImage: "exclamationmark.triangle", description: Text(reason))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .done(let response):
                let tone = Theme.tone(status: response.statusCode)
                HStack(spacing: 8) {
                    Text("\(response.statusCode) \(Self.reason(response.statusCode))")
                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2)
                        .foregroundStyle(tone.fg)
                        .background(tone.bg, in: RoundedRectangle(cornerRadius: 5))
                    Text(["\(Int(response.duration * 1000)) ms", Format.bytes(response.body.count), response.finalURL?.host]
                        .compactMap { $0 }.joined(separator: " · "))
                        .lineLimit(1)
                    Spacer()
                    Picker("Response section", selection: $showHeaders) {
                        Text("Body").tag(false)
                        Text("Headers (\(response.headers.count))").tag(true)
                    }
                    .pigeonTabs()
                    Button("Copy Body") {
                        Clipboard.copy(String(data: response.body, encoding: .utf8) ?? "")
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(Theme.accent)
                }
                .font(.system(size: 12))
                .foregroundStyle(Theme.text2)
                Group {
                    if showHeaders {
                        KeyValueTable(rows: response.headers.map { KeyValue($0.name, $0.value) }).padding(8)
                    } else if response.body.isEmpty {
                        Text("Empty body").foregroundStyle(Theme.text2).frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        BodyView(data: response.body, contentType: response.contentType, totalSize: response.body.count)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.line))
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
    }

    /// The standard reason phrase. Foundation's own text calls 200 "no error".
    static func reason(_ status: Int) -> String { HTTPStatus.reason(status) }
}
