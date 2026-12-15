import AppKit
import InspectorCore
import SwiftUI

/// A small request builder: paste a cURL command or open a captured call, edit it, send it, read the answer.
struct ComposerView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let composer = model.composer
        VStack(spacing: 0) {
            ComposerTabStrip(composer: composer)
            Divider()
            if let index = composer.selectedIndex {
                let id = composer.tabs[index].id
                VSplitView {
                    RequestEditor(request: Binding(get: { composer.tabs[index] }, set: { composer.tabs[index] = $0 }),
                                  composer: composer)
                        .frame(maxWidth: .infinity, minHeight: 220, maxHeight: .infinity, alignment: .topLeading)
                    ResponsePane(state: composer.responses[id])
                        .frame(maxWidth: .infinity, minHeight: 180, maxHeight: .infinity, alignment: .topLeading)
                }
                .id(id)
            }
        }
        .navigationTitle("Composer")
    }
}

// MARK: - Tabs

private struct ComposerTabStrip: View {
    @Bindable var composer: ComposerModel
    @State private var showingPaste = false

    var body: some View {
        HStack(spacing: 6) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4) {
                    ForEach(composer.tabs) { tab in
                        ComposerTab(title: tab.title, isSelected: tab.id == composer.selectedID,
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
                }
                .padding(.vertical, 6)
            }
            Button { composer.newTab() } label: { Image(systemName: "plus") }
                .buttonStyle(.borderless)
                .help("New request (⌘T)")
                .keyboardShortcut("t", modifiers: .command)
            Button("Paste cURL…") { showingPaste = true }
                .help("Import a cURL command, as copied from Chrome, Safari, Postman or Traffic")
        }
        .padding(.horizontal, 10)
        .sheet(isPresented: $showingPaste) { PasteCurlSheet(composer: composer) }
    }
}

private struct ComposerTab: View {
    let title: String
    let isSelected: Bool
    let isSending: Bool
    let select: () -> Void
    let close: () -> Void
    @State private var isHovering = false

    var body: some View {
        HStack(spacing: 4) {
            if isSending { ProgressView().controlSize(.mini) }
            Text(title).lineLimit(1).truncationMode(.middle).frame(maxWidth: 220)
            Button(action: close) { Image(systemName: "xmark").imageScale(.small) }
                .buttonStyle(.borderless)
                .opacity(isSelected || isHovering ? 1 : 0)
                .help("Close")
        }
        .font(.callout)
        .padding(.horizontal, 10).padding(.vertical, 4)
        .background(isSelected ? AnyShapeStyle(.selection.opacity(0.35)) : AnyShapeStyle(.quaternary.opacity(0.5)),
                    in: RoundedRectangle(cornerRadius: 6))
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
                .overlay(RoundedRectangle(cornerRadius: 4).stroke(.quaternary))
            if let error { Text(error).foregroundStyle(.red).font(.caption) }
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

private struct RequestEditor: View {
    @Binding var request: ComposedRequest
    let composer: ComposerModel
    @State private var section: Section = .params

    enum Section: String, CaseIterable, Identifiable {
        case params = "Params", headers = "Headers", body = "Body"
        var id: String { rawValue }
    }

    static let methods = ["GET", "POST", "PUT", "PATCH", "DELETE", "HEAD", "OPTIONS"]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Picker("Method", selection: $request.method) {
                    ForEach(Self.methods + (Self.methods.contains(request.method) ? [] : [request.method]), id: \.self) { Text($0).tag($0) }
                }
                .labelsHidden()
                .frame(width: 100)
                TextField("https://api.example.com/v1/items, or paste a cURL command", text: $request.url)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(.body, design: .monospaced))
                    .onSubmit { composer.send(request.id) }
                    .onChange(of: request.url) { _, value in
                        // Pasting a cURL command into the address fills in the whole request, as in Postman.
                        if CurlParser.looksLikeCurl(value) { composer.replaceSelected(withCurl: value) }
                    }
                if composer.responses[request.id] == .sending {
                    Button("Cancel") { composer.cancel(request.id) }
                } else {
                    Button("Send") { composer.send(request.id) }
                        .buttonStyle(.borderedProminent)
                        .keyboardShortcut(.return, modifiers: .command)
                        .help("Send (⌘↩)")
                        .disabled(request.url.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                Menu {
                    Button("Copy as cURL") { Clipboard.copy(request.curlCommand) }
                    Button("Copy URL") { Clipboard.copy(request.url) }
                    Divider()
                    Toggle("Follow Redirects", isOn: $request.followRedirects)
                } label: { Image(systemName: "ellipsis.circle") }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
            }
            if let note = composer.importMessage {
                Label(note, systemImage: "info.circle").font(.caption).foregroundStyle(.orange)
            }
            Picker("Section", selection: $section) {
                ForEach(Section.allCases) { item in Text(label(for: item)).tag(item) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()

            switch section {
            case .params: QueryEditor(request: $request)
            case .headers: FieldsEditor(rows: $request.headers, namePrompt: "Header", valuePrompt: "Value")
            case .body: BodyEditor(request: $request)
            }
        }
        .padding(12)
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

/// Editable name/value rows with on/off switches.
private struct FieldsEditor: View {
    @Binding var rows: [EditableField]
    let namePrompt: String
    let valuePrompt: String

    var body: some View {
        ScrollView {
            VStack(spacing: 4) {
                ForEach($rows) { $row in
                    HStack(spacing: 6) {
                        Toggle("", isOn: $row.isEnabled).labelsHidden().toggleStyle(.checkbox)
                        TextField(namePrompt, text: $row.name)
                            .textFieldStyle(.roundedBorder)
                            .frame(minWidth: 140, idealWidth: 220, maxWidth: 280)
                        TextField(valuePrompt, text: $row.value)
                            .textFieldStyle(.roundedBorder)
                        Button { rows.removeAll { $0.id == row.id } } label: { Image(systemName: "minus.circle") }
                            .buttonStyle(.borderless)
                            .help("Remove")
                    }
                    .font(.system(.body, design: .monospaced))
                    .opacity(row.isEnabled ? 1 : 0.5)
                }
                HStack {
                    Button { rows.append(EditableField(name: "", value: "")) } label: {
                        Label("Add \(namePrompt)", systemImage: "plus")
                    }
                    .buttonStyle(.borderless)
                    Spacer()
                }
            }
        }
    }
}

private struct BodyEditor: View {
    @Binding var request: ComposedRequest
    @State private var formatError: String?

    private static let types: [(label: String, value: String)] = [
        ("JSON", "application/json"),
        ("Form", "application/x-www-form-urlencoded"),
        ("Text", "text/plain"),
        ("XML", "application/xml"),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Menu("Content-Type: \(request.header("Content-Type") ?? "automatic")") {
                    ForEach(Self.types, id: \.value) { type in
                        Button(type.label) { setContentType(type.value) }
                    }
                    Divider()
                    Button("Automatic") { request.headers.removeAll { $0.name.caseInsensitiveCompare("Content-Type") == .orderedSame } }
                }
                .fixedSize()
                Button("Format JSON") { formatJSON() }
                    .disabled(request.body.isEmpty)
                if let formatError { Text(formatError).font(.caption).foregroundStyle(.red) }
                Spacer()
            }
            TextEditor(text: $request.body)
                .font(.system(.body, design: .monospaced))
                .autocorrectionDisabled()
                .overlay(RoundedRectangle(cornerRadius: 4).stroke(.quaternary))
        }
    }

    private func setContentType(_ value: String) {
        if let index = request.headers.firstIndex(where: { $0.name.caseInsensitiveCompare("Content-Type") == .orderedSame }) {
            request.headers[index].value = value
            request.headers[index].isEnabled = true
        } else {
            request.headers.append(EditableField(name: "Content-Type", value: value))
        }
    }

    private func formatJSON() {
        guard let object = try? JSONSerialization.jsonObject(with: Data(request.body.utf8), options: [.fragmentsAllowed]),
              let data = try? JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]),
              let text = String(data: data, encoding: .utf8) else {
            formatError = "The body isn't valid JSON."
            return
        }
        formatError = nil
        request.body = text
    }
}

// MARK: - Response

private struct ResponsePane: View {
    let state: ComposerModel.ResponseState?
    @State private var showHeaders = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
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
                HStack(spacing: 12) {
                    Text("\(response.statusCode) \(Self.reason(response.statusCode))")
                        .font(.system(.body, design: .monospaced).weight(.semibold))
                        .foregroundStyle(color(for: response.statusCode))
                    Label("\(Int(response.duration * 1000)) ms", systemImage: "clock")
                    Label(ByteCountFormatter.string(fromByteCount: Int64(response.body.count), countStyle: .file), systemImage: "doc")
                    if let final = response.finalURL { Text(final.host ?? "").foregroundStyle(.secondary).lineLimit(1) }
                    Spacer()
                    Picker("Show", selection: $showHeaders) {
                        Text("Body").tag(false)
                        Text("Headers (\(response.headers.count))").tag(true)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .fixedSize()
                    Button("Copy Body") {
                        Clipboard.copy(String(data: response.body, encoding: .utf8) ?? "")
                    }
                }
                .font(.callout)
                if showHeaders {
                    KeyValueTable(rows: response.headers.map { KeyValue($0.name, $0.value) })
                } else if response.body.isEmpty {
                    Text("Empty body").foregroundStyle(.secondary).frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    BodyView(data: response.body, contentType: response.contentType, totalSize: response.body.count)
                }
            }
        }
        .padding(12)
    }

    /// The standard reason phrase. Foundation's own text calls 200 "no error".
    static func reason(_ status: Int) -> String {
        let phrases = [200: "OK", 201: "Created", 202: "Accepted", 204: "No Content", 301: "Moved Permanently", 302: "Found",
                       304: "Not Modified", 307: "Temporary Redirect", 308: "Permanent Redirect", 400: "Bad Request",
                       401: "Unauthorized", 403: "Forbidden", 404: "Not Found", 405: "Method Not Allowed", 409: "Conflict",
                       415: "Unsupported Media Type", 422: "Unprocessable Content", 429: "Too Many Requests",
                       500: "Internal Server Error", 502: "Bad Gateway", 503: "Service Unavailable", 504: "Gateway Timeout"]
        return phrases[status] ?? HTTPURLResponse.localizedString(forStatusCode: status).capitalized
    }

    private func color(for status: Int) -> Color {
        switch status {
        case 200..<300: .green
        case 300..<400: .blue
        case 400..<500: .orange
        default: .red
        }
    }
}
