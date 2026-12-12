import AppKit
import CodeEditor
import InspectorCore
import SwiftUI

struct RecordDetailView: View {
    let record: HTTPRecord
    @State private var tab: Tab = .response

    enum Tab: String, CaseIterable {
        case request = "Request"
        case response = "Response"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            RecordHeaderView(record: record)
            Divider()
            Picker("", selection: $tab) {
                ForEach(Tab.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(maxWidth: 260)
            .padding(8)
            GeometryReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        let editorMinHeight = max(320, proxy.size.height - 160)
                        switch tab {
                        case .request:
                            let query = FormEncoding.queryParameters(of: record.url)
                            if !query.isEmpty {
                                QueryParametersView(rows: query)
                            }
                            HeadersView(headers: record.requestHeaders)
                            BodyView(
                                data: record.requestBody,
                                contentType: record.requestContentType,
                                totalSize: record.requestBody.count,
                                editorMinHeight: editorMinHeight
                            )
                            .equatable()
                        case .response:
                            if record.state == .completed {
                                HeadersView(headers: record.responseHeaders)
                                BodyView(
                                    data: record.responseBody,
                                    contentType: record.responseContentType,
                                    totalSize: record.responseSize,
                                    editorMinHeight: editorMinHeight
                                )
                                .equatable()
                            } else {
                                Text(stateMessage).foregroundStyle(.secondary)
                            }
                        }
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    private var stateMessage: String {
        switch record.state {
        case .pending: return "Waiting for the server…"
        case .failed(let reason): return reason
        case .tunneled(let reason): return reason
        case .completed: return ""
        }
    }
}

private struct RecordHeaderView: View {
    @EnvironmentObject private var model: AppModel
    let record: HTTPRecord

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                StatusBadge(record: record)
                Text(record.method).font(.system(.headline, design: .monospaced))
                Text(record.url.absoluteString)
                    .font(.system(.body, design: .monospaced))
                    .lineLimit(2)
                    .textSelection(.enabled)
                Spacer()
            }
            HStack(spacing: 14) {
                if let operation = record.graphQLOperation {
                    Label(operation, systemImage: "point.3.connected.trianglepath.dotted")
                }
                if let rule = record.overrideName {
                    Label("Override: \(rule)", systemImage: "square.and.pencil").foregroundStyle(.orange)
                }
                Label(model.deviceLabel(for: DeviceName.group(for: record)), systemImage: "iphone")
                if let app = record.clientApp { Label(app, systemImage: "app") }
                if let duration = record.duration { Label("\(Int(duration * 1000)) ms", systemImage: "clock") }
                Spacer()
                PinButton(kind: .endpoint, id: record.endpointKey, noun: "Endpoint")
                    .help("Keep calls to this endpoint at the top of the traffic list")
                Button("Copy URL") { Clipboard.copy(record.url.absoluteString) }
                Button("Copy cURL") { Clipboard.copy(record.curlCommand) }
                Button("Override Response") { model.createOverride(from: record) }
                    .buttonStyle(.borderedProminent)
                    .disabled(record.state != .completed)
                    .help("Create an override pre-filled with this response, ready to edit")
            }
            .font(.callout)
            .foregroundStyle(.secondary)
            .controlSize(.small)
        }
        .padding(12)
    }
}

private struct HeadersView: View {
    let headers: [HeaderField]

    var body: some View {
        if !headers.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                Text("Headers").font(.headline)
                Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 3) {
                    ForEach(Array(headers.enumerated()), id: \.offset) { _, header in
                        GridRow {
                            Text(header.name).foregroundStyle(.secondary)
                            Text(header.value).textSelection(.enabled)
                        }
                        .font(.system(.callout, design: .monospaced))
                    }
                }
            }
        }
    }
}

private struct QueryParametersView: View {
    let rows: [KeyValue]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Query Parameters").font(.headline)
                Text("\(rows.count)").foregroundStyle(.secondary).font(.caption)
                Spacer()
                CopyMenu(rows: rows, shownText: rows.map { "\($0.name) = \($0.value)" }.joined(separator: "\n"), rawText: nil)
            }
            KeyValueTable(rows: rows)
        }
    }
}

private struct BodyView: View, Equatable {
    let data: Data
    let contentType: String?
    let totalSize: Int
    let editorMinHeight: CGFloat
    @Environment(\.colorScheme) private var colorScheme
    @AppStorage("preferredBodyFormat") private var preferredFormat = ""
    @State private var chosenFormat: BodyFormat?

    /// Highlight.js runs over the full string; longer bodies are cut for display only (Copy keeps everything).
    private static let displayLimit = 400_000

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.data == rhs.data &&
        lhs.contentType == rhs.contentType &&
        lhs.totalSize == rhs.totalSize &&
        lhs.editorMinHeight == rhs.editorMinHeight
    }

    /// The format picked for this body, else the last one picked anywhere if it applies, else the best fit.
    private func selectedFormat(from available: [BodyFormat]) -> BodyFormat? {
        if let chosenFormat, available.contains(chosenFormat) { return chosenFormat }
        if let preferred = BodyFormat(rawValue: preferredFormat), available.contains(preferred) { return preferred }
        return available.first
    }

    var body: some View {
        let content = BodyContent(data: data, contentType: contentType)
        let format = selectedFormat(from: content.availableFormats)
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                Text("Body").font(.headline)
                Text(ByteCountFormatter.string(fromByteCount: Int64(totalSize), countStyle: .file))
                    .foregroundStyle(.secondary).font(.caption)
                if content.availableFormats.count > 1 {
                    Picker("Format", selection: Binding(
                        get: { format ?? .raw },
                        set: { chosenFormat = $0; preferredFormat = $0.rawValue }
                    )) {
                        ForEach(content.availableFormats, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .fixedSize()
                    .controlSize(.small)
                }
                Spacer()
                if !content.data.isEmpty {
                    CopyMenu(
                        rows: content.tableRows,
                        shownText: format.flatMap { content.text(for: $0) },
                        rawText: content.text
                    )
                }
            }
            switch format {
            case nil:
                Text("No body").foregroundStyle(.secondary)
            case .image:
                if let image = NSImage(data: content.data) {
                    Image(nsImage: image).resizable().scaledToFit().frame(maxWidth: 320, maxHeight: 320, alignment: .leading)
                } else {
                    Text("Couldn't show this image").foregroundStyle(.secondary)
                }
            case .table:
                KeyValueTable(rows: content.tableRows)
            case .json, .raw:
                let fullText = content.text(for: format!) ?? ""
                let isCut = fullText.count > Self.displayLimit
                let shownText = isCut ? String(fullText.prefix(Self.displayLimit)) + "\n… (cut for display)" : fullText
                if isCut {
                    Text("Showing first \(Self.displayLimit.formatted()) characters — use Copy for the full body.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                HighlightedCodeView(
                    source: shownText,
                    language: format == .json
                        ? .json
                        : CodeAppearance.language(contentType: contentType, body: shownText, isJSON: content.isJSON),
                    theme: CodeAppearance.theme(for: colorScheme)
                )
                .equatable()
                .frame(minHeight: editorMinHeight, maxHeight: .infinity)
            case .decoded, .hex:
                let text = content.text(for: format!) ?? ""
                Text(text.count > Self.displayLimit ? String(text.prefix(Self.displayLimit)) + "\n… (cut for display)" : text)
                    .font(.system(.callout, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}

/// Name/value rows with a filter, for form fields, query parameters and flattened JSON.
private struct KeyValueTable: View {
    let rows: [KeyValue]
    @State private var filter = ""

    private var shown: [(offset: Int, element: KeyValue)] {
        let all = Array(rows.enumerated())
        let query = filter.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return all }
        return all.filter {
            $0.element.name.localizedCaseInsensitiveContains(query) || $0.element.value.localizedCaseInsensitiveContains(query)
        }
    }

    /// Wide enough for most names, so values line up, without letting one long name squeeze the values.
    private var nameWidth: CGFloat {
        let longest = rows.map(\.name.count).max() ?? 0
        return min(max(CGFloat(longest) * 7.5 + 12, 80), 300)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if rows.count > 8 {
                TextField("Filter \(rows.count) fields", text: $filter)
                    .textFieldStyle(.roundedBorder)
                    .frame(maxWidth: 280)
                    .controlSize(.small)
            }
            LazyVStack(alignment: .leading, spacing: 0) {
                ForEach(shown, id: \.offset) { index, row in
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text(row.name.isEmpty ? "(empty)" : row.name)
                            .foregroundStyle(.secondary)
                            .frame(width: nameWidth, alignment: .leading)
                            .lineLimit(2)
                            .help(row.name)
                        Text(row.value.isEmpty ? "—" : row.value)
                            .foregroundStyle(row.value.isEmpty ? .tertiary : .primary)
                            .textSelection(.enabled)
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
            if shown.isEmpty {
                Text("No fields match “\(filter)”").foregroundStyle(.secondary).font(.callout)
            }
        }
    }
}

private struct CopyMenu: View {
    let rows: [KeyValue]
    let shownText: String?
    let rawText: String?

    var body: some View {
        Menu("Copy") {
            if let shownText { Button("Copy as Shown") { Clipboard.copy(shownText) } }
            if let rawText { Button("Copy Raw") { Clipboard.copy(rawText) } }
            if !rows.isEmpty {
                Button("Copy as JSON") { Clipboard.copy(KeyValue.jsonObjectString(rows) ?? "") }
                Button("Copy as Table (tab-separated)") {
                    Clipboard.copy(rows.map { "\($0.name)\t\($0.value)" }.joined(separator: "\n"))
                }
            }
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .controlSize(.small)
    }

}

enum Clipboard {
    static func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }
}
