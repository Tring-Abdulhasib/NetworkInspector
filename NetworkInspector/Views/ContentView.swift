import InspectorCore
import SwiftUI

struct ContentView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        NavigationSplitView {
            Sidebar()
                .navigationSplitViewColumnWidth(min: 200, ideal: 230)
        } detail: {
            switch model.sidebarSelection ?? .allTraffic {
            case .composer: ComposerView()
            case .overrides: OverridesView()
            case .setup: SetupView()
            case .allTraffic, .device, .app: TrafficView()
            }
        }
    }
}

private struct DeviceRow: View {
    @Environment(AppModel.self) private var model
    let entry: AppModel.DeviceEntry
    let noun: String

    var body: some View {
        Label {
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 4) {
                    Text(entry.name).lineLimit(1)
                    if model.isPinned(.device, entry.id) { SidebarPin() }
                }
                if let detail = entry.detail {
                    Text(detail).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
            }
        } icon: {
            Image(systemName: entry.systemImage)
        }
        .badge(entry.count)
        .tag(AppModel.SidebarItem.device(entry.id))
        .help([entry.name, entry.detail].compactMap { $0 }.joined(separator: " · "))
        .contextMenu { PinButton(kind: .device, id: entry.id, noun: noun) }
    }
}

private struct AppRow: View {
    @Environment(AppModel.self) private var model
    let app: AppModel.AppEntry

    var body: some View {
        Label {
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 4) {
                    Text(app.name).lineLimit(1)
                    if model.isPinned(.app, app.id) { SidebarPin() }
                }
                if let detail = app.detail {
                    Text(detail).font(.caption2).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                }
            }
        } icon: {
            Image(systemName: app.isSystem ? "gearshape" : "app")
        }
        .badge(app.count)
        .tag(AppModel.SidebarItem.app(app.id))
        .help([app.name, app.detail].compactMap { $0 }.joined(separator: "\n"))
        .contextMenu {
            PinButton(kind: .app, id: app.id, noun: "App")
            Divider()
            Menu("Merge Into") {
                ForEach(model.apps.filter { $0.id != app.id }) { other in
                    Button(other.name) { model.mergeApp(app.id, into: other.id) }
                }
            }
            .help("Count this app's calls as another app's, for names that belong to the same app")
            if !app.merged.isEmpty {
                Button("Separate Merged Apps") { model.separateMergedApps(from: app.id) }
            }
        }
    }
}

private struct SidebarPin: View {
    var body: some View {
        Image(systemName: "pin.fill").font(.caption2).foregroundStyle(.red).help("Pinned")
    }
}

private struct Sidebar: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        List(selection: $model.sidebarSelection.deferred()) {
            Section("Traffic") {
                Label("All Traffic", systemImage: "arrow.left.arrow.right")
                    .badge(model.records.count)
                    .tag(AppModel.SidebarItem.allTraffic)
            }
            if !model.deviceEntries.isEmpty {
                Section("Devices") {
                    ForEach(model.deviceEntries) { DeviceRow(entry: $0, noun: "Device") }
                }
            }
            if !model.simulatorEntries.isEmpty {
                Section("Simulators") {
                    ForEach(model.simulatorEntries) { DeviceRow(entry: $0, noun: "Simulator") }
                }
            }
            if !model.apps.isEmpty {
                Section("Apps") {
                    ForEach(model.apps) { app in
                        AppRow(app: app)
                    }
                }
            }
            Section("Tools") {
                Label("Composer", systemImage: "paperplane")
                    .tag(AppModel.SidebarItem.composer)
                    .help("Build and send requests, or edit and resend captured calls")
                Label("Overrides", systemImage: "square.and.pencil")
                    .badge(model.activeRuleCount)
                    .tag(AppModel.SidebarItem.overrides)
                Label("Setup", systemImage: "gearshape")
                    .tag(AppModel.SidebarItem.setup)
            }
        }
        .safeAreaInset(edge: .bottom) { StatusFooter() }
    }
}

private struct StatusFooter: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let error = model.proxyError {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.red)
            } else {
                Label("Proxy on \(model.proxyHost):\(String(model.port))", systemImage: "circle.fill")
                    .foregroundStyle(.green)
                    .textSelection(.enabled)
            }
            if model.isCapturingMac {
                Label("Capturing this Mac", systemImage: "laptopcomputer")
                    .foregroundStyle(.secondary)
            }
        }
        .font(.caption)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
    }
}
