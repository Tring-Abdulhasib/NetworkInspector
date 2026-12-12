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
                    ForEach(model.apps, id: \.name) { app in
                        Label {
                            HStack(spacing: 4) {
                                Text(app.name).lineLimit(1)
                                if model.isPinned(.app, app.name) { SidebarPin() }
                            }
                        } icon: {
                            Image(systemName: "app")
                        }
                        .badge(app.count)
                        .tag(AppModel.SidebarItem.app(app.name))
                        .contextMenu { PinButton(kind: .app, id: app.name, noun: "App") }
                    }
                }
            }
            Section("Tools") {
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
