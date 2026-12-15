import AppKit
import InspectorCore
import SwiftUI

struct TrafficView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        VStack(spacing: 0) {
            if model.activeRuleCount > 0 {
                OverridesBanner(count: model.activeRuleCount)
            }
            VSplitView {
                Group {
                    switch model.trafficLayout {
                    case .byHost: HostGroupedTable()
                    case .list: TrafficTable()
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 160, maxHeight: .infinity)
                Group {
                    if let record = model.selectedRecord {
                        RecordDetailView(record: record)
                    } else {
                        ContentUnavailableView(
                            model.records.isEmpty ? "Waiting for traffic" : "Select a call",
                            systemImage: "arrow.left.arrow.right",
                            description: Text(model.records.isEmpty
                                ? "Open Setup to connect this Mac, a simulator, an iPhone or an Apple TV."
                                : "Its request and response appear here.")
                        )
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 200, maxHeight: .infinity)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .searchable(text: $model.searchText, prompt: "Filter by URL, GraphQL operation or status")
        .toolbar {
            ToolbarItemGroup {
                Picker("Layout", selection: $model.trafficLayout) {
                    Label("By Host", systemImage: "list.bullet.indent").tag(AppModel.TrafficLayout.byHost)
                    Label("List", systemImage: "list.bullet").tag(AppModel.TrafficLayout.list)
                }
                .pickerStyle(.segmented)
                .help("Group calls by base URL, or show them as one list in time order")
                if model.trafficLayout == .byHost {
                    Menu {
                        Button("Expand All") { model.expandAllHosts() }
                        Button("Collapse All") { model.collapseAllHosts() }
                    } label: {
                        Label("Expand", systemImage: "rectangle.expand.vertical")
                    }
                    .help("Expand or collapse every host")
                }
                Toggle(isOn: $model.showPinnedOnly) {
                    Label("Pinned only", systemImage: model.showPinnedOnly ? "pin.fill" : "pin")
                }
                .help("Show only calls to pinned hosts and endpoints")
                Toggle(isOn: $model.hideNoise) {
                    Label("Hide noise", systemImage: "line.3.horizontal.decrease.circle")
                }
                .help("Hide analytics, ads, images, fonts and video segments")
                Button {
                    model.isRecording.toggle()
                } label: {
                    Label(model.isRecording ? "Pause" : "Record",
                          systemImage: model.isRecording ? "pause.circle" : "record.circle")
                }
                .help(model.isRecording ? "Pause recording (⌘R)" : "Resume recording (⌘R)")
                Button {
                    model.clearTraffic()
                } label: {
                    Label("Clear", systemImage: "trash")
                }
                .help("Clear traffic (⌘K)")
            }
        }
        .navigationTitle(title)
    }

    private var title: String {
        switch model.sidebarSelection {
        case .device(let id): return model.deviceLabel(for: id)
        case .app(let key): return model.appName(forKey: key)
        default: return "All Traffic"
        }
    }
}

private struct OverridesBanner: View {
    @Environment(AppModel.self) private var model
    let count: Int

    var body: some View {
        HStack {
            Image(systemName: "exclamationmark.triangle.fill")
            Text(count == 1 ? "1 override is on: matching calls get local data, not the real server."
                            : "\(count) overrides are on: matching calls get local data, not the real server.")
            Spacer()
            Button("Show") { model.sidebarSelection = .overrides }
        }
        .font(.callout)
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(Color.orange.opacity(0.18))
    }
}

private struct TrafficTable: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        Table(model.filteredRecords, selection: $model.selectedRecordID.deferred()) {
            TableColumn("Status") { record in
                StatusBadge(record: record)
            }
            .width(min: 50, ideal: 60, max: 80)
            TableColumn("Method") { record in
                Text(record.method).font(.system(.body, design: .monospaced))
            }
            .width(min: 50, ideal: 64, max: 90)
            TableColumn("Host") { record in
                HStack(spacing: 4) {
                    if model.isPinned(.host, record.baseURL) { PinGlyph() }
                    Text(record.host).lineLimit(1).truncationMode(.middle)
                }
            }
            .width(min: 120, ideal: 220)
            TableColumn("Path") { record in
                HStack(spacing: 4) {
                    if model.isPinned(.endpoint, record.endpointKey) { PinGlyph() }
                    if record.overrideName != nil {
                        Image(systemName: "square.and.pencil").foregroundStyle(.orange).help("Answered by an override")
                    }
                    Text(record.displayPath).lineLimit(1).truncationMode(.middle)
                        .fontWeight(record.graphQLOperation == nil ? .regular : .medium)
                }
            }
            .width(min: 160, ideal: 380)
            TableColumn("Time") { record in
                Text(record.duration.map { "\(Int($0 * 1000)) ms" } ?? "")
                    .foregroundStyle(.secondary).monospacedDigit()
            }
            .width(min: 50, ideal: 70, max: 90)
            TableColumn("Size") { record in
                Text(record.responseSize > 0 ? ByteCountFormatter.string(fromByteCount: Int64(record.responseSize), countStyle: .file) : "")
                    .foregroundStyle(.secondary).monospacedDigit()
            }
            .width(min: 50, ideal: 70, max: 100)
        }
        .contextMenu(forSelectionType: HTTPRecord.ID.self) { ids in
            if let id = ids.first, let record = model.records.first(where: { $0.id == id }) {
                PinButton(kind: .endpoint, id: record.endpointKey, noun: "Endpoint")
                PinButton(kind: .host, id: record.baseURL, noun: "Host")
                Divider()
                Button("Copy URL") { Clipboard.copy(record.url.absoluteString) }
                Button("Copy cURL") { Clipboard.copy(record.curlCommand) }
                Button("Open in Composer") { model.openInComposer(record) }
            }
        }
    }
}

/// A row of the By Host table: a host, the Pinned Endpoints group, or one call under either.
private struct TrafficRow: Identifiable {
    enum Kind {
        case host(AppModel.HostGroup)
        case pinnedGroup(count: Int)
        case call(HTTPRecord, inPinnedGroup: Bool)
    }

    let id: String
    let kind: Kind

    static let hostPrefix = "host:"
    static let pinnedGroupID = "pinned-endpoints"
    /// A call listed under Pinned Endpoints also appears under its host; the prefix keeps the IDs unique.
    static let pinnedCallPrefix = "pinned:"

    static func host(_ group: AppModel.HostGroup) -> TrafficRow { TrafficRow(id: hostPrefix + group.baseURL, kind: .host(group)) }
    static func pinnedGroup(count: Int) -> TrafficRow { TrafficRow(id: pinnedGroupID, kind: .pinnedGroup(count: count)) }
    static func call(_ record: HTTPRecord, inPinnedGroup: Bool = false) -> TrafficRow {
        TrafficRow(id: (inPinnedGroup ? pinnedCallPrefix : "") + record.id.uuidString, kind: .call(record, inPinnedGroup: inPinnedGroup))
    }

    var record: HTTPRecord? { if case .call(let record, _) = kind { record } else { nil } }
    var group: AppModel.HostGroup? { if case .host(let group) = kind { group } else { nil } }
}

private struct PinGlyph: View {
    var body: some View {
        Image(systemName: "pin.fill").foregroundStyle(.red).imageScale(.small).help("Pinned")
    }
}

private struct HostGroupedTable: View {
    @Environment(AppModel.self) private var model
    @State private var pinnedGroupExpanded = true

    var body: some View {
        let groups = model.hostGroups
        let pinnedCalls = model.pinnedEndpointRecords
        Table(of: TrafficRow.self, selection: selection) {
            TableColumn("Host / Path") { row in
                switch row.kind {
                case .host(let group):
                    HStack(spacing: 6) {
                        if model.isPinned(.host, group.baseURL) { PinGlyph() }
                        Image(systemName: "globe").foregroundStyle(.secondary)
                        Text(group.baseURL).fontWeight(.semibold).lineLimit(1).truncationMode(.middle)
                        CountCapsule(count: group.records.count)
                    }
                case .pinnedGroup(let count):
                    HStack(spacing: 6) {
                        PinGlyph()
                        Text("Pinned Endpoints").fontWeight(.semibold)
                        CountCapsule(count: count)
                    }
                case .call(let record, let inPinnedGroup):
                    HStack(spacing: 4) {
                        if !inPinnedGroup, model.isPinned(.endpoint, record.endpointKey) { PinGlyph() }
                        if record.overrideName != nil {
                            Image(systemName: "square.and.pencil").foregroundStyle(.orange).help("Answered by an override")
                        }
                        Text(inPinnedGroup ? "\(record.host)\(record.displayPath.hasPrefix("/") ? "" : " · ")\(record.displayPath)" : record.displayPath)
                            .lineLimit(1).truncationMode(.middle)
                            .fontWeight(record.graphQLOperation == nil ? .regular : .medium)
                    }
                }
            }
            .width(min: 220, ideal: 480)
            TableColumn("Status") { row in
                switch row.kind {
                case .host(let group):
                    if group.failureCount > 0 {
                        Text("\(group.failureCount) failed").font(.caption).foregroundStyle(.red)
                    } else if group.isPending {
                        ProgressView().controlSize(.small)
                    }
                case .pinnedGroup:
                    EmptyView()
                case .call(let record, _):
                    StatusBadge(record: record)
                }
            }
            .width(min: 50, ideal: 70, max: 90)
            TableColumn("Method") { row in
                Text(row.record?.method ?? "").font(.system(.body, design: .monospaced))
            }
            .width(min: 50, ideal: 64, max: 90)
            TableColumn("Time") { row in
                Text(row.record?.duration.map { "\(Int($0 * 1000)) ms" } ?? "")
                    .foregroundStyle(.secondary).monospacedDigit()
            }
            .width(min: 50, ideal: 70, max: 90)
            TableColumn("Size") { row in
                let size = row.group?.totalSize ?? row.record?.responseSize ?? 0
                Text(size > 0 ? ByteCountFormatter.string(fromByteCount: Int64(size), countStyle: .file) : "")
                    .foregroundStyle(.secondary).monospacedDigit()
            }
            .width(min: 50, ideal: 80, max: 110)
        } rows: {
            if !pinnedCalls.isEmpty {
                DisclosureTableRow(TrafficRow.pinnedGroup(count: pinnedCalls.count), isExpanded: $pinnedGroupExpanded) {
                    ForEach(pinnedCalls) { TableRow(TrafficRow.call($0, inPinnedGroup: true)) }
                }
            }
            ForEach(groups) { group in
                DisclosureTableRow(TrafficRow.host(group), isExpanded: expansion(for: group.baseURL)) {
                    ForEach(group.records) { TableRow(TrafficRow.call($0)) }
                }
            }
        }
        .contextMenu(forSelectionType: String.self) { ids in
            if let id = ids.first { menu(for: id, groups: groups, pinnedCalls: pinnedCalls) }
        }
    }

    @ViewBuilder
    private func menu(for id: String, groups: [AppModel.HostGroup], pinnedCalls: [HTTPRecord]) -> some View {
        if id.hasPrefix(TrafficRow.hostPrefix) {
            let baseURL = String(id.dropFirst(TrafficRow.hostPrefix.count))
            PinButton(kind: .host, id: baseURL, noun: "Host")
            Divider()
            Button("Show Only \(baseURL)") { model.focus(onHost: baseURL) }
            Button("Copy Base URL") { Clipboard.copy(baseURL) }
        } else if let record = record(for: id, groups: groups, pinnedCalls: pinnedCalls) {
            PinButton(kind: .endpoint, id: record.endpointKey, noun: "Endpoint")
            PinButton(kind: .host, id: record.baseURL, noun: "Host")
            Divider()
            Button("Copy URL") { Clipboard.copy(record.url.absoluteString) }
            Button("Copy cURL") { Clipboard.copy(record.curlCommand) }
                Button("Open in Composer") { model.openInComposer(record) }
        }
    }

    private func record(for id: String, groups: [AppModel.HostGroup], pinnedCalls: [HTTPRecord]) -> HTTPRecord? {
        let uuid = UUID(uuidString: id.hasPrefix(TrafficRow.pinnedCallPrefix) ? String(id.dropFirst(TrafficRow.pinnedCallPrefix.count)) : id)
        guard let uuid else { return nil }
        return model.records.first { $0.id == uuid }
    }

    private func expansion(for baseURL: String) -> Binding<Bool> {
        Binding(
            get: { model.isExpanded(baseURL) },
            set: { expanded in
                guard model.isExpanded(baseURL) != expanded else { return }
                Task { @MainActor in model.setExpanded(baseURL, expanded) }
            }
        )
    }

    /// Selecting a call shows its details; selecting a host or the pinned group opens or closes it.
    private var selection: Binding<String?> {
        Binding(
            get: { model.selectedRecordID?.uuidString },
            set: { id in
                Task { @MainActor in
                    guard let id else {
                        if model.selectedRecordID != nil { model.selectedRecordID = nil }
                        return
                    }
                    if id == TrafficRow.pinnedGroupID {
                        pinnedGroupExpanded.toggle()
                    } else if id.hasPrefix(TrafficRow.hostPrefix) {
                        let baseURL = String(id.dropFirst(TrafficRow.hostPrefix.count))
                        model.setExpanded(baseURL, !model.isExpanded(baseURL))
                    } else if id.hasPrefix(TrafficRow.pinnedCallPrefix) {
                        let parsed = UUID(uuidString: String(id.dropFirst(TrafficRow.pinnedCallPrefix.count)))
                        if model.selectedRecordID != parsed { model.selectedRecordID = parsed }
                    } else {
                        let parsed = UUID(uuidString: id)
                        if model.selectedRecordID != parsed { model.selectedRecordID = parsed }
                    }
                }
            }
        )
    }
}

private struct CountCapsule: View {
    let count: Int
    var body: some View {
        Text("\(count)")
            .font(.caption.monospacedDigit())
            .padding(.horizontal, 6).padding(.vertical, 1)
            .background(.quaternary, in: Capsule())
    }
}

/// "Pin Endpoint" / "Unpin Endpoint", used in every list's right-click menu.
struct PinButton: View {
    @Environment(AppModel.self) private var model
    let kind: Pins.Kind
    let id: String
    let noun: String

    var body: some View {
        let pinned = model.isPinned(kind, id)
        Button {
            model.togglePin(kind, id)
        } label: {
            Label(pinned ? "Unpin \(noun)" : "Pin \(noun)", systemImage: pinned ? "pin.slash" : "pin")
        }
    }
}

struct StatusBadge: View {
    let record: HTTPRecord

    var body: some View {
        switch record.state {
        case .pending:
            ProgressView().controlSize(.small)
        case .failed:
            Image(systemName: "xmark.octagon.fill").foregroundStyle(.red)
        case .tunneled:
            Image(systemName: "lock.fill").foregroundStyle(.secondary).help("Passed through without decryption")
        case .completed:
            Text(record.statusCode.map(String.init) ?? "–")
                .font(.system(.body, design: .monospaced))
                .foregroundStyle(color)
        }
    }

    private var color: Color {
        switch record.statusCode ?? 0 {
        case 200..<300: return .green
        case 300..<400: return .blue
        case 400..<500: return .orange
        default: return .red
        }
    }
}

extension Binding where Value: Equatable & Sendable {
    /// Defers writes onto the next main-actor turn so AppKit table/list updates cannot mutate model state mid-layout.
    @MainActor
    func deferred() -> Binding<Value> {
        Binding(
            get: { wrappedValue },
            set: { newValue in
                guard wrappedValue != newValue else { return }
                Task { @MainActor in wrappedValue = newValue }
            }
        )
    }
}
