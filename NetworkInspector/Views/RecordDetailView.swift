import AppKit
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
            Divider()
            switch tab {
            case .request:
                let query = FormEncoding.queryParameters(of: record.url)
                detailSplit(
                    hasMetadata: !query.isEmpty || !record.requestHeaders.isEmpty,
                    emptyLabel: "No query parameters or headers",
                    metadata: {
                        if !query.isEmpty {
                            QueryParametersView(rows: query)
                        }
                        HeadersView(headers: record.requestHeaders)
                    },
                    data: record.requestBody,
                    contentType: record.requestContentType,
                    totalSize: record.requestBody.count
                )
            case .response:
                if record.state == .completed {
                    detailSplit(
                        hasMetadata: !record.responseHeaders.isEmpty,
                        emptyLabel: "No headers",
                        metadata: {
                            HeadersView(headers: record.responseHeaders)
                        },
                        data: record.responseBody,
                        contentType: record.responseContentType,
                        totalSize: record.responseSize
                    )
                } else {
                    Text(stateMessage)
                        .foregroundStyle(.secondary)
                        .padding(12)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                }
            }
        }
    }

    @ViewBuilder
    private func detailSplit<Metadata: View>(
        hasMetadata: Bool,
        emptyLabel: String,
        @ViewBuilder metadata: () -> Metadata,
        data: Data,
        contentType: String?,
        totalSize: Int
    ) -> some View {
        HSplitView {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if hasMetadata {
                        metadata()
                    } else {
                        Text(emptyLabel).foregroundStyle(.secondary)
                    }
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(minWidth: 220, idealWidth: 340, maxHeight: .infinity)

            BodyView(data: data, contentType: contentType, totalSize: totalSize)
                .equatable()
                .frame(minWidth: 280, maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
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
    @Environment(AppModel.self) private var model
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
                if let app = model.appLabel(for: record) {
                    Label(app, systemImage: "app").help(model.appExplanation(for: record) ?? "")
                }
                if let duration = record.duration { Label("\(Int(duration * 1000)) ms", systemImage: "clock") }
                Spacer()
                PinButton(kind: .endpoint, id: record.endpointKey, noun: "Endpoint")
                    .help("Keep calls to this endpoint at the top of the traffic list")
                Button("Copy URL") { Clipboard.copy(record.url.absoluteString) }
                Button("Copy cURL") { Clipboard.copy(record.curlCommand) }
                Button("Open in Composer") { model.openInComposer(record) }
                    .help("Edit and resend this call in the Composer")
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
                            Text(header.name)
                                .foregroundStyle(.secondary)
                                .layoutPriority(1)
                            Text(header.value)
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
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
                CopyMenu(
                    hasShownText: true,
                    hasRawText: false,
                    hasRows: !rows.isEmpty,
                    makeShownText: { rows.map { "\($0.name) = \($0.value)" }.joined(separator: "\n") },
                    makeRawText: { nil },
                    makeRows: { rows }
                )
            }
            KeyValueTable(rows: rows, maxNameWidth: 160)
        }
    }
}

private enum PreparedBodyDisplay: Equatable, Sendable {
    case empty
    case image(Data)
    case fastCode(box: AttributedCodeBox, isCut: Bool)
    case smallCode(source: String, contentType: String?, isCut: Bool)
    case table([KeyValue])
    case plainText(String, isCut: Bool)
}

struct BodyView: View, Equatable {
    let data: Data
    let contentType: String?
    let totalSize: Int
    @Environment(\.colorScheme) private var colorScheme
    @AppStorage("preferredBodyFormat") private var preferredFormat = ""
    @State private var chosenFormat: BodyFormat?
    @State private var parsedContent: BodyContent?
    @State private var parsedKey: BodyInputKey?
    @State private var preparedDisplay: PreparedBodyDisplay?
    @State private var preparedKey: RenderTaskKey?

    private struct BodyInputKey: Equatable {
        let data: Data
        let contentType: String?
    }

    private struct RenderTaskKey: Equatable {
        let data: Data
        let contentType: String?
        let chosenFormat: BodyFormat?
        let preferredFormat: String
    }

    /// Payloads up to this byte size parse and render inline to avoid a loading flash on typical requests.
    private static let syncThreshold = 32_768
    /// Maximum characters rendered in `NSTextView` (10x previous limit; Copy keeps the entire captured body).
    nonisolated private static let displayLimit = 4_000_000
    /// SwiftUI `Text` layout slows down on megabytes of text; `.decoded` / `.hex` cut at 400k chars.
    nonisolated private static let textDisplayLimit = 400_000

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.data == rhs.data &&
        lhs.contentType == rhs.contentType &&
        lhs.totalSize == rhs.totalSize
    }

    private var currentInputKey: BodyInputKey {
        BodyInputKey(data: data, contentType: contentType)
    }

    private var currentTaskKey: RenderTaskKey {
        RenderTaskKey(
            data: data,
            contentType: contentType,
            chosenFormat: chosenFormat,
            preferredFormat: preferredFormat
        )
    }

    /// The format picked for this body, else the last one picked anywhere if it applies, else the best fit.
    private static func selectedFormat(
        from available: [BodyFormat],
        chosenFormat: BodyFormat?,
        preferredFormat: String
    ) -> BodyFormat? {
        if let chosenFormat, available.contains(chosenFormat) { return chosenFormat }
        if let preferred = BodyFormat(rawValue: preferredFormat), available.contains(preferred) { return preferred }
        return available.first
    }

    nonisolated private static func buildDisplay(content: BodyContent, format: BodyFormat?) -> PreparedBodyDisplay {
        switch format {
        case nil:
            return .empty
        case .image:
            return .image(content.data)
        case .table:
            return .table(content.tableRows)
        case .decoded, .hex:
            let full = content.text(for: format!) ?? ""
            let isCut = full.count > textDisplayLimit
            let shown = isCut ? String(full.prefix(textDisplayLimit)) + "\n… (cut for display)" : full
            return .plainText(shown, isCut: isCut)
        case .json, .raw:
            let full = content.text(for: format!) ?? ""
            let isCut = full.count > displayLimit
            let shown = isCut ? String(full.prefix(displayLimit)) + "\n… (cut for display)" : full
            let isJSON = format == .json || content.isJSON || looksLikeJSON(contentType: content.contentType, body: shown)
            if isJSON || shown.count > CodeAppearance.highlightrCharacterLimit {
                return .fastCode(box: JSONCodeRenderer.render(text: shown, highlightJSON: isJSON), isCut: isCut)
            }
            return .smallCode(source: shown, contentType: content.contentType, isCut: isCut)
        }
    }

    nonisolated private static func looksLikeJSON(contentType: String?, body: String) -> Bool {
        if contentType?.lowercased().contains("json") == true { return true }
        let prefix = body.prefix(64).trimmingCharacters(in: .whitespacesAndNewlines)
        return prefix.hasPrefix("{") || prefix.hasPrefix("[")
    }

    var body: some View {
        let syncContent = data.count <= Self.syncThreshold ? BodyContent(data: data, contentType: contentType) : nil
        let activeContent = syncContent ?? (parsedKey == currentInputKey ? parsedContent : nil)
        let activeFormat = activeContent.flatMap {
            Self.selectedFormat(from: $0.availableFormats, chosenFormat: chosenFormat, preferredFormat: preferredFormat)
        }
        let activeDisplay: PreparedBodyDisplay? = if let syncContent {
            Self.buildDisplay(content: syncContent, format: activeFormat)
        } else if preparedKey == currentTaskKey {
            preparedDisplay
        } else {
            nil
        }

        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Text("Body").font(.headline)
                Text(ByteCountFormatter.string(fromByteCount: Int64(totalSize), countStyle: .file))
                    .foregroundStyle(.secondary).font(.caption)
                if let activeContent, activeContent.availableFormats.count > 1 {
                    Picker("Format", selection: Binding(
                        get: { activeFormat ?? .raw },
                        set: { chosenFormat = $0; preferredFormat = $0.rawValue }
                    )) {
                        ForEach(activeContent.availableFormats, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .fixedSize()
                    .controlSize(.small)
                }
                Spacer()
                if let activeContent, !activeContent.data.isEmpty {
                    CopyMenu(
                        hasShownText: activeFormat != nil && activeFormat != .image,
                        hasRawText: activeContent.text != nil,
                        hasRows: activeContent.isJSON || activeContent.formFields != nil,
                        makeShownText: { activeFormat.flatMap { activeContent.text(for: $0) } },
                        makeRawText: { activeContent.text },
                        makeRows: { activeContent.tableRows }
                    )
                }
            }
            .padding([.top, .horizontal], 12)

            if data.isEmpty {
                Text("No body")
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 12)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            } else if let activeDisplay {
                displayView(activeDisplay)
            } else {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("Formatting \(ByteCountFormatter.string(fromByteCount: Int64(totalSize), countStyle: .file))…")
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 12)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        }
        .task(id: currentTaskKey) {
            guard data.count > Self.syncThreshold else { return }
            let inputKey = currentInputKey
            let taskKey = currentTaskKey

            let content: BodyContent
            if parsedKey == inputKey, let cached = parsedContent {
                content = cached
            } else {
                let rawData = data
                let rawType = contentType
                content = await Task.detached(priority: .userInitiated) {
                    BodyContent(data: rawData, contentType: rawType)
                }.value
                guard !Task.isCancelled else { return }
                parsedContent = content
                parsedKey = inputKey
            }

            let format = Self.selectedFormat(
                from: content.availableFormats,
                chosenFormat: chosenFormat,
                preferredFormat: preferredFormat
            )
            let display = await Task.detached(priority: .userInitiated) {
                Self.buildDisplay(content: content, format: format)
            }.value
            guard !Task.isCancelled else { return }
            preparedDisplay = display
            preparedKey = taskKey
        }
    }

    @ViewBuilder
    private func displayView(_ display: PreparedBodyDisplay) -> some View {
        switch display {
        case .empty:
            Text("No body")
                .foregroundStyle(.secondary)
                .padding(.horizontal, 12)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        case .fastCode(let box, let isCut):
            VStack(alignment: .leading, spacing: 6) {
                if isCut {
                    Text("Showing first \(Self.displayLimit.formatted()) characters — use Copy for the full body.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                FramedCodeTextView(content: box)
                    .equatable()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .padding([.horizontal, .bottom], 12)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .smallCode(let source, let bodyType, let isCut):
            VStack(alignment: .leading, spacing: 6) {
                if isCut {
                    Text("Showing first \(Self.displayLimit.formatted()) characters — use Copy for the full body.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                HighlightedCodeView(
                    source: source,
                    language: CodeAppearance.language(contentType: bodyType, body: source, isJSON: false),
                    theme: CodeAppearance.theme(for: colorScheme)
                )
                .equatable()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .padding([.horizontal, .bottom], 12)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .image, .table, .plainText:
            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    switch display {
                    case .image(let imageData):
                        if let image = NSImage(data: imageData) {
                            Image(nsImage: image).resizable().scaledToFit().frame(maxWidth: 320, maxHeight: 320, alignment: .leading)
                        } else {
                            Text("Couldn't show this image").foregroundStyle(.secondary)
                        }
                    case .table(let rows):
                        KeyValueTable(rows: rows)
                    case .plainText(let text, let isCut):
                        if isCut {
                            Text("Showing first \(Self.textDisplayLimit.formatted()) characters — use Copy for the full body.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Text(text)
                            .font(.system(.callout, design: .monospaced))
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    default:
                        EmptyView()
                    }
                }
                .padding([.horizontal, .bottom], 12)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

/// Name/value rows with a filter, for form fields, query parameters and flattened JSON.
struct KeyValueTable: View {
    let rows: [KeyValue]
    var maxNameWidth: CGFloat = 300
    @State private var filter = ""

    private static let displayRowLimit = 3_000

    private var filtered: (rows: [(offset: Int, element: KeyValue)], totalMatches: Int) {
        let query = filter.trimmingCharacters(in: .whitespaces)
        if query.isEmpty {
            return (Array(rows.prefix(Self.displayRowLimit).enumerated()), rows.count)
        }
        var matches: [(offset: Int, element: KeyValue)] = []
        var total = 0
        for (index, row) in rows.enumerated() {
            if row.name.localizedCaseInsensitiveContains(query) || row.value.localizedCaseInsensitiveContains(query) {
                total += 1
                if matches.count < Self.displayRowLimit {
                    matches.append((index, row))
                }
            }
        }
        return (matches, total)
    }

    /// Wide enough for most names, so values line up, without letting one long name squeeze the values.
    private var nameWidth: CGFloat {
        var longest = 0
        for row in rows.prefix(2_000) {
            longest = max(longest, row.name.count)
        }
        return min(max(CGFloat(longest) * 7.5 + 12, 80), maxNameWidth)
    }

    var body: some View {
        let result = filtered
        VStack(alignment: .leading, spacing: 4) {
            if rows.count > 8 {
                TextField("Filter \(rows.count.formatted()) fields", text: $filter)
                    .textFieldStyle(.roundedBorder)
                    .frame(maxWidth: 280)
                    .controlSize(.small)
            }
            if result.totalMatches > Self.displayRowLimit {
                Text("Showing first \(Self.displayRowLimit.formatted()) of \(result.totalMatches.formatted()) fields — filter to narrow or use Copy.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            LazyVStack(alignment: .leading, spacing: 0) {
                ForEach(result.rows, id: \.offset) { index, row in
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
            if result.rows.isEmpty {
                Text("No fields match “\(filter)”").foregroundStyle(.secondary).font(.callout)
            }
        }
    }
}

private struct CopyMenu: View {
    let hasShownText: Bool
    let hasRawText: Bool
    let hasRows: Bool
    let makeShownText: () -> String?
    let makeRawText: () -> String?
    let makeRows: () -> [KeyValue]

    var body: some View {
        Menu("Copy") {
            if hasShownText {
                Button("Copy as Shown") {
                    if let text = makeShownText() { Clipboard.copy(text) }
                }
            }
            if hasRawText {
                Button("Copy Raw") {
                    if let text = makeRawText() { Clipboard.copy(text) }
                }
            }
            if hasRows {
                Button("Copy as JSON") {
                    Clipboard.copy(KeyValue.jsonObjectString(makeRows()) ?? "")
                }
                Button("Copy as Table (tab-separated)") {
                    Clipboard.copy(makeRows().map { "\($0.name)\t\($0.value)" }.joined(separator: "\n"))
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
