import AppKit
import InspectorCore
import SwiftUI

/// Traffic, as in mockup D: the header and device cards, the filter bar, then the calls on the left and
/// the chosen call's details on the right.
struct TrafficView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("callListWidth") private var listWidth = 500.0
    @State private var dragStart: Double?

    var body: some View {
        VStack(spacing: 0) {
            TrafficTop()
            VStack(spacing: 0) {
                FilterBar()
                if model.records.isEmpty {
                    CallList()
                } else {
                    splitContent
                }
            }
            .geometryGroup()
        }
        .animation(reduceMotion ? nil : .snappy(duration: 0.28), value: model.cardsAreCompact)
        .background(Theme.bg)
    }

    private var splitContent: some View {
        GeometryReader { proxy in
            let maxWidth = max(360, proxy.size.width - 420)
            let width = min(max(listWidth, 360), maxWidth)
            HStack(spacing: 0) {
                CallList().frame(width: width)
                Rectangle().fill(Theme.line).frame(width: 1)
                    .overlay {
                        Color.clear.frame(width: 7)
                            .contentShape(Rectangle())
                            .onHover { inside in if inside { NSCursor.resizeLeftRight.push() } else { NSCursor.pop() } }
                            .gesture(DragGesture(minimumDistance: 1)
                                .onChanged { value in
                                    let start = dragStart ?? width
                                    if dragStart == nil { dragStart = start }
                                    listWidth = min(max(start + value.translation.width, 360), maxWidth)
                                }
                                .onEnded { _ in dragStart = nil })
                            .onTapGesture(count: 2) { listWidth = 500 }
                            .help("Drag to resize the list. Double-click to reset.")
                    }
                DetailArea().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }
}

private struct DetailArea: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let record = model.selectedRecord
        let animatesSelection = !reduceMotion
        ZStack {
            if let record {
                RecordDetailView(record: record)
            } else {
                TrafficPlaceholder()
            }
        }
        .keyframeAnimator(initialValue: 1.0, trigger: animatesSelection ? record?.id : nil) { content, opacity in
            content.opacity(animatesSelection ? opacity : 1)
        } keyframes: { _ in
            KeyframeTrack(\.self) {
                MoveKeyframe(0.6)
                CubicKeyframe(1, duration: 0.18)
            }
        }
    }
}

private struct TrafficPlaceholder: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let waiting = model.records.isEmpty
        VStack(spacing: 8) {
            Image(systemName: "arrow.left.arrow.right").font(.system(size: 26)).foregroundStyle(Theme.text3)
            Text(waiting ? "Waiting for traffic" : "Select a call")
                .font(.system(size: 14, weight: .semibold))
            Text(waiting
                 ? "Open Setup to connect this Mac, a simulator, an iPhone or an Apple TV, or open a HAR or Charles file."
                 : "Its response, request, headers and timing appear here.")
                .font(.system(size: 12)).foregroundStyle(Theme.text2).multilineTextAlignment(.center)
            if waiting {
                HStack {
                    Button("Open Setup") { model.screen = .setup }.buttonStyle(.headerProminent)
                    Button("Open a File…") { model.chooseLogFile() }.buttonStyle(.header)
                }
                .padding(.top, 4)
            }
        }
        .frame(maxWidth: 380)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.bg)
    }
}

// MARK: - Header and device cards

private struct TrafficTop: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text("Traffic").font(.system(size: 16, weight: .semibold))
                Text(scope).font(.system(size: 12)).foregroundStyle(Theme.text2).lineLimit(1)
                Spacer(minLength: 12)
                if let message = model.fileMessage {
                    Label(message.text, systemImage: message.isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                        .font(.system(size: 11.5))
                        .foregroundStyle(message.isError ? Theme.bad : Theme.accent)
                        .lineLimit(2)
                        .frame(maxWidth: 380, alignment: .trailing)
                        .transition(.opacity)
                }
                Button {
                    model.isRecording.toggle()
                } label: {
                    HStack(spacing: 6) {
                        if model.isRecording {
                            Circle().fill(Theme.bad).frame(width: 8, height: 8)
                        } else {
                            RoundedRectangle(cornerRadius: 2).fill(Theme.text2).frame(width: 8, height: 8)
                        }
                        Text(model.isRecording ? "Pause" : "Record")
                    }
                }
                .buttonStyle(.header)
                .help(model.isRecording ? "Pause recording (⌘R)" : "Resume recording (⌘R)")
                Button("Export…") { model.openExport(.shown) }
                    .buttonStyle(.header)
                    .disabled(model.records.isEmpty)
                    .help("Save calls as HAR, Charles, CSV, Postman, cURL or a Pigeon session (⇧⌘E)")
                Button("Open…") { model.chooseLogFile() }
                    .buttonStyle(.header)
                    .help("Open a HAR, Charles .chlsj or Pigeon file (⌘O). You can also drop one on the window.")
                Button("Clear") { model.clearTraffic() }
                    .buttonStyle(.header)
                    .help("Clear traffic (⌘K)")
                Button(model.cardsAreCompact ? "Show cards" : "Collapse cards", action: model.toggleDeviceCards)
                    .buttonStyle(.header)
                    .foregroundStyle(Theme.text2)
                    .disabled(model.records.isEmpty)
            }
            .pigeonGlassGroup()
            if !model.records.isEmpty {
                DeviceStrip(compact: model.cardsAreCompact)
            }
        }
        .padding(.horizontal, 18)
        .padding(.top, 12)
        .padding(.bottom, 10)
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.line).frame(height: 1) }
        .animation(.default, value: model.fileMessage)
    }

    private var scope: String {
        var parts: [String] = []
        parts.append(model.deviceFilter.map(model.deviceLabel(for:)) ?? "All devices")
        if let app = model.appFilter { parts.append(model.appName(forKey: app)) }
        parts.append("\(model.records.count.formatted()) calls")
        parts.append(model.isRecording ? "updates as calls arrive" : "paused")
        return parts.joined(separator: " · ")
    }
}

private struct OverridesWarning: View {
    @Environment(AppModel.self) private var model
    let count: Int

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 6)
        Button {
            model.screen = .overrides
        } label: {
            Label {
                Text(count == 1 ? "1 override active" : "\(count) overrides active")
                    .foregroundStyle(Theme.text)
                    .numericTextTransition(for: count)
            } icon: {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(Theme.warn)
            }
            .font(.system(size: 12, weight: .medium))
            .padding(.horizontal, 10)
            .frame(height: 32)
            .background(Theme.tone(status: 400).bg, in: shape)
            .overlay(shape.strokeBorder(Theme.warn.opacity(0.25)))
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .fixedSize(horizontal: true, vertical: false)
        .help("Show active overrides. Overrides affect matching calls.")
    }
}

/// Under the Traffic header: Devices and Apps side by side. Each shows "All" and three more up front (pinned
/// first, then the busiest, and always the chosen one); the rest are in its More menu.
private struct DeviceStrip: View {
    @Environment(AppModel.self) private var model
    @Namespace private var namespace
    let compact: Bool

    var body: some View {
        let devices = AppModel.upfront(
            model.deviceSummaries.sorted { ($0.isPinned ? 0 : 1, -$0.count, $0.name) < ($1.isPinned ? 0 : 1, -$1.count, $1.name) },
            selected: model.deviceFilter)
        let apps = AppModel.upfront(model.appSummaries, selected: model.appFilter)
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: 14) {
                StripSection(title: "Devices") {
                    if compact {
                        DeviceChip(title: "All devices", perMinute: model.allPerMinute, errors: model.errorCount,
                                   pinned: false, selected: model.deviceFilter == nil, geometry: geometry(for: .allDevices)) {
                            model.selectDevice(nil)
                        }
                        .help("Show every device's calls")
                        ForEach(devices.shown) { summary in
                            DeviceChip(title: summary.name, perMinute: summary.perMinute, errors: summary.errors,
                                       pinned: summary.isPinned, selected: model.deviceFilter == summary.id,
                                       geometry: geometry(for: .device(summary.id))) {
                                model.selectDevice(summary.id)
                            }
                            .contextMenu { DeviceMenu(summary: summary) }
                            .help([summary.name, summary.detail].compactMap { $0 }.joined(separator: " · "))
                        }
                    } else {
                        AllDevicesCard(geometry: geometry(for: .allDevices))
                        ForEach(devices.shown) { DeviceCard(summary: $0, geometry: geometry(for: .device($0.id))) }
                    }
                    if !devices.more.isEmpty || !model.hiddenDevices.isEmpty {
                        MoreDevices(more: devices.more, tall: !compact)
                    }
                }
                Rectangle().fill(Theme.line).frame(width: 1, height: compact ? 30 : 118).padding(.top, 17)
                StripSection(title: model.deviceFilter.map { "Apps on " + model.deviceLabel(for: $0) } ?? "Apps") {
                    if compact {
                        DeviceChip(title: "All apps", perMinute: nil, errors: nil, pinned: false,
                                   selected: model.appFilter == nil, geometry: geometry(for: .allApps)) {
                            model.appFilter = nil
                        }
                        .help("Show every app's calls")
                        ForEach(apps.shown) { app in AppChip(app: app, geometry: geometry(for: .app(app.id))) }
                        if !apps.more.isEmpty { MoreApps(more: apps.more) }
                    } else {
                        AppsCard(shown: apps.shown, more: apps.more, namespace: namespace)
                    }
                }
            }
            .pigeonGlassGroup()
            .padding(.bottom, 2)
        }
    }

    private func geometry(for item: StripItemGeometry.Item) -> StripItemGeometry {
        StripItemGeometry(item: item, namespace: namespace)
    }
}

private struct StripItemGeometry {
    enum Item: Hashable {
        case allDevices, device(String), allApps, app(String)
    }

    private struct Key: Hashable {
        enum Element: Hashable { case title, errors }
        let item: Item
        let element: Element
    }

    let item: Item
    let namespace: Namespace.ID

    func title(_ title: String) -> some View {
        Text(title)
            .lineLimit(1)
            .matchedGeometryEffect(id: Key(item: item, element: .title), in: namespace, properties: .position, anchor: .leading)
    }

    @MainActor
    func errorCount(_ count: Int, zeroColor: Color = Theme.text2) -> some View {
        Text(String(count))
            .font(.system(size: 11, design: .monospaced))
            .foregroundStyle(count > 0 ? Theme.bad : zeroColor)
            .numericTextTransition(for: count)
            .matchedGeometryEffect(id: Key(item: item, element: .errors), in: namespace, properties: .position, anchor: .trailing)
    }
}

/// A small caption over a group of chips or cards.
private struct StripSection<Content: View>: View {
    let title: String
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title.uppercased())
                .font(.system(size: 10, weight: .semibold)).kerning(0.6)
                .foregroundStyle(Theme.text3)
                .lineLimit(1)
            HStack(spacing: 6) { content() }
        }
    }
}

/// The devices that are not shown up front, and the hidden ones.
private struct MoreDevices: View {
    @Environment(AppModel.self) private var model
    let more: [AppModel.DeviceSummary]
    let tall: Bool

    var body: some View {
        Menu {
            ForEach(more) { summary in
                Menu {
                    DeviceMenu(summary: summary)
                } label: {
                    Text(MoreMenuText.label(name: summary.name, pinned: summary.isPinned, count: summary.count, errors: summary.errors))
                } primaryAction: {
                    model.selectDevice(summary.id)
                }
            }
            if !model.hiddenDevices.isEmpty {
                if !more.isEmpty { Divider() }
                Button("Show \(model.hiddenDevices.count) Hidden Device\(model.hiddenDevices.count == 1 ? "" : "s")") {
                    model.showHiddenDevices()
                }
            }
        } label: {
            MoreLabel(text: more.isEmpty ? "\(model.hiddenDevices.count) hidden" : "\(more.count) more", tall: tall)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Pick another device, or show hidden ones. Choose a device's arrow to pin, merge apps, export or hide it.")
    }
}

/// The apps that are not shown up front.
private struct MoreApps: View {
    @Environment(AppModel.self) private var model
    let more: [AppModel.AppSummary]
    var tall = false

    var body: some View {
        Menu {
            ForEach(more) { app in
                Menu {
                    AppItemMenu(app: app)
                } label: {
                    Text(MoreMenuText.label(name: app.name, pinned: app.isPinned, count: app.count, errors: app.errors))
                } primaryAction: {
                    model.appFilter = app.id
                }
            }
        } label: {
            MoreLabel(text: "\(more.count) more", tall: tall)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Pick another app. Choose an app's arrow to pin or merge it.")
    }
}

private enum MoreMenuText {
    static func label(name: String, pinned: Bool, count: Int, errors: Int) -> String {
        "\(name)\(pinned ? " (pinned)" : "") · \(count.formatted()) calls" + (errors > 0 ? " · \(errors) failed" : "")
    }
}

private struct MoreLabel: View {
    let text: String
    let tall: Bool

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: tall ? 10 : 15)
        HStack(spacing: 4) {
            Text(text)
            Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold))
        }
        .font(.system(size: 12))
        .foregroundStyle(Theme.text2)
        .padding(.horizontal, 12)
        .frame(height: tall ? 118 : 30)
        .overlay(shape.strokeBorder(Theme.line2, style: StrokeStyle(lineWidth: 1, dash: [3, 2])))
        .pigeonGlass(in: shape, fallback: Theme.card2, interactive: true)
        .contentShape(shape)
    }
}

/// Show only, pin, merge or separate one app: an app's right-click menu and its entry in More.
private struct AppItemMenu: View {
    @Environment(AppModel.self) private var model
    let app: AppModel.AppSummary

    var body: some View {
        Button("Show Only This App") { model.appFilter = app.id }
        PinButton(kind: .app, id: app.id, noun: "App")
        Divider()
        Menu("Merge Into") {
            ForEach(model.apps.filter { $0.id != app.id }) { other in
                Button(other.name) { model.mergeApp(app.id, into: other.id) }
            }
        }
        if !app.entry.merged.isEmpty {
            Button("Separate Merged Apps") { model.separateMergedApps(from: app.id) }
        }
    }
}

private struct AppChip: View {
    @Environment(AppModel.self) private var model
    let app: AppModel.AppSummary
    let geometry: StripItemGeometry

    var body: some View {
        DeviceChip(title: app.name, perMinute: app.perMinute, errors: app.errors, pinned: app.isPinned,
                   selected: model.appFilter == app.id, geometry: geometry) {
            model.appFilter = model.appFilter == app.id ? nil : app.id
        }
        .contextMenu { AppItemMenu(app: app) }
        .help([app.name, app.entry.detail, "\(app.count.formatted()) calls"].compactMap { $0 }.joined(separator: " · "))
    }
}

/// The Apps section while the device cards are open: All apps and three apps in one card, as tall as a
/// device card.
private struct AppsCard: View {
    @Environment(AppModel.self) private var model
    let shown: [AppModel.AppSummary]
    let more: [AppModel.AppSummary]
    let namespace: Namespace.ID

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            row(item: .allApps, name: "All apps", count: model.appSummaries.reduce(0) { $0 + $1.count }, errors: nil, pinned: false,
                selected: model.appFilter == nil) { model.appFilter = nil }
            ForEach(shown) { app in
                row(item: .app(app.id), name: app.name, count: app.count, errors: app.errors, pinned: app.isPinned,
                    selected: model.appFilter == app.id) {
                    model.appFilter = model.appFilter == app.id ? nil : app.id
                }
                .contextMenu { AppItemMenu(app: app) }
                .help([app.name, app.entry.detail].compactMap { $0 }.joined(separator: " · "))
            }
            Spacer(minLength: 0)
            if !more.isEmpty {
                Menu {
                    ForEach(more) { app in
                        Menu {
                            AppItemMenu(app: app)
                        } label: {
                            Text(MoreMenuText.label(name: app.name, pinned: app.isPinned, count: app.count, errors: app.errors))
                        } primaryAction: {
                            model.appFilter = app.id
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text("\(more.count) more")
                        Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold))
                    }
                    .font(.system(size: 11.5))
                    .foregroundStyle(Theme.text2)
                    .padding(.horizontal, 6)
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .help("Pick another app. Choose an app's arrow to pin or merge it.")
            }
        }
        .padding(6)
        .frame(width: 260, height: 118, alignment: .topLeading)
        .card(padding: 0)
    }

    private func row(item: StripItemGeometry.Item, name: String, count: Int, errors: Int?, pinned: Bool, selected: Bool,
                     action: @escaping () -> Void) -> some View {
        let geometry = StripItemGeometry(item: item, namespace: namespace)
        return Button(action: action) {
            HStack(spacing: 6) {
                if pinned { Image(systemName: "pin.fill").font(.system(size: 8.5)).foregroundStyle(Theme.accent) }
                geometry.title(name).font(.system(size: 12, weight: selected ? .semibold : .regular))
                Spacer(minLength: 6)
                Text(count.formatted()).font(.system(size: 11, design: .monospaced)).foregroundStyle(Theme.text2)
                if let errors {
                    geometry.errorCount(errors, zeroColor: Theme.text3)
                        .frame(minWidth: 18, alignment: .trailing)
                        .help("\(errors) failed")
                }
            }
            .padding(.horizontal, 6)
            .frame(height: 21)
            .background(selected ? Theme.selection : Color.clear, in: RoundedRectangle(cornerRadius: 5))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// A chip in the Devices or Apps section: name, a 15-minute sparkline and the number of failed calls.
private struct DeviceChip: View {
    let title: String
    let perMinute: [Int]?
    let errors: Int?
    let pinned: Bool
    let selected: Bool
    let geometry: StripItemGeometry
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                if pinned { Image(systemName: "pin.fill").font(.system(size: 9)).foregroundStyle(Theme.accent) }
                geometry.title(title)
                if let perMinute { Sparkline(values: perMinute).frame(width: 44, height: 12) }
                if let errors {
                    geometry.errorCount(errors)
                        .help("\(errors) failed")
                }
            }
            .font(.system(size: 12))
            .fixedSize()
            .padding(.horizontal, 10)
            .frame(height: 30)
            .foregroundStyle(Theme.text)
            .overlay(Capsule().strokeBorder(selected ? Theme.accent : Theme.line, lineWidth: selected ? 1.5 : 1))
            .pigeonGlass(in: Capsule(), fallback: Theme.card, interactive: true)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// The frame shared by the device cards, with an outline that marks selection.
private struct DeviceCardFrame: ViewModifier {
    let selected: Bool

    func body(content: Content) -> some View {
        content
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(width: 228, height: 118, alignment: .topLeading)
            .card(padding: 0, selected: selected, interactive: true)
            .contentShape(RoundedRectangle(cornerRadius: 10))
    }
}

private struct AllDevicesCard: View {
    @Environment(AppModel.self) private var model
    let geometry: StripItemGeometry

    var body: some View {
        let devices = model.deviceSummaries.count
        let apps = model.apps.count
        Button {
            model.selectDevice(nil)
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                geometry.title("All devices").font(.system(size: 12.5, weight: .semibold))
                Text(devices == 1 ? "1 device" : "Every device and simulator · \(devices)")
                    .font(.system(size: 11)).foregroundStyle(Theme.text3).lineLimit(1)
                Sparkline(values: model.allPerMinute).frame(height: 24)
                StatLine(count: model.records.count, errors: model.errorCount,
                         p50: AppModel.median(model.records.compactMap(\.duration)), geometry: geometry)
                Text("\(apps) app\(apps == 1 ? "" : "s")").font(.system(size: 11)).foregroundStyle(Theme.text3)
            }
            .modifier(DeviceCardFrame(selected: model.deviceFilter == nil))
        }
        .buttonStyle(.plain)
        .help("Show every device's calls")
    }
}

private struct DeviceCard: View {
    @Environment(AppModel.self) private var model
    let summary: AppModel.DeviceSummary
    let geometry: StripItemGeometry

    var body: some View {
        let idle = summary.isIdle
        VStack(alignment: .leading, spacing: 4) {
            Button {
                model.selectDevice(summary.id)
            } label: {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 5) {
                        geometry.title(summary.name).font(.system(size: 12.5, weight: .semibold))
                        if summary.isPinned {
                            Image(systemName: "pin.fill").font(.system(size: 9)).foregroundStyle(Theme.accent).help("Pinned")
                        }
                        Spacer(minLength: 22)
                    }
                    Text([summary.detail].compactMap { $0 }.first ?? " ")
                        .font(.system(size: 11)).foregroundStyle(Theme.text3).lineLimit(1).truncationMode(.middle)
                    if idle {
                        Text("Idle: no calls in the last \(AppModel.sparklineMinutes) minutes")
                            .font(.system(size: 12)).foregroundStyle(Theme.text2)
                            .frame(maxHeight: .infinity, alignment: .center)
                    } else {
                        Sparkline(values: summary.perMinute,
                                  color: summary.errors > 0 && summary.errors * 4 > summary.count ? Theme.bad : Theme.spark)
                            .frame(height: 24)
                    }
                    StatLine(count: summary.count, errors: summary.errors, p50: summary.p50, geometry: geometry)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(model.deviceFilter == summary.id ? .isSelected : [])
            if !idle {
                HStack(spacing: 0) {
                    ForEach(Array(summary.topApps.prefix(3).enumerated()), id: \.element.key) { index, app in
                        if index > 0 { Text(" · ").foregroundStyle(Theme.text3) }
                        Button {
                            model.selectDevice(summary.id)
                            model.appFilter = app.key
                        } label: {
                            Text("\(app.name) \(app.count)").foregroundStyle(Theme.text3)
                        }
                        .buttonStyle(.plain)
                        .help("Show only \(app.name) on \(summary.name)")
                    }
                }
                .font(.system(size: 11))
                .lineLimit(1)
            }
        }
        .modifier(DeviceCardFrame(selected: model.deviceFilter == summary.id))
        .overlay(alignment: .topTrailing) {
            Menu {
                DeviceMenu(summary: summary)
            } label: {
                Image(systemName: "ellipsis").font(.system(size: 13)).foregroundStyle(Theme.text2).frame(width: 22, height: 22)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .padding(7)
            .help("Pin, show only, merge apps, export or hide")
        }
        .onTapGesture { model.selectDevice(summary.id) }
        .contextMenu { DeviceMenu(summary: summary) }
        .help([summary.name, summary.detail].compactMap { $0 }.joined(separator: " · "))
    }
}

private struct StatLine: View {
    let count: Int
    let errors: Int
    let p50: TimeInterval?
    let geometry: StripItemGeometry

    var body: some View {
        HStack(spacing: 10) {
            (Text(count.formatted()).font(.system(size: 11, design: .monospaced)).foregroundColor(Theme.text) + Text(" calls"))
            HStack(spacing: 3) {
                geometry.errorCount(errors)
                Text("errors")
            }
            .accessibilityElement(children: .combine)
            if let p50 {
                (Text("p50 ") + Text(Format.milliseconds(p50)).font(.system(size: 11, design: .monospaced)).foregroundColor(Theme.text))
            }
        }
        .font(.system(size: 11))
        .foregroundStyle(Theme.text2)
        .lineLimit(1)
    }
}

/// The ⋯ menu of a device card, also its right-click menu.
private struct DeviceMenu: View {
    @Environment(AppModel.self) private var model
    let summary: AppModel.DeviceSummary

    var body: some View {
        PinButton(kind: .device, id: summary.id, noun: "Device")
        Button("Show Only This Device") { model.selectDevice(summary.id) }
        Divider()
        let apps = model.apps
        Menu("Merge Apps") {
            ForEach(summary.topApps, id: \.key) { app in
                Menu("Merge \(app.name) Into") {
                    ForEach(apps.filter { $0.id != app.key }) { other in
                        Button(other.name) { model.mergeApp(app.key, into: other.id) }
                    }
                }
            }
        }
        .disabled(summary.topApps.isEmpty)
        if summary.topApps.contains(where: { app in apps.first { $0.id == app.key }?.merged.isEmpty == false }) {
            Button("Separate Merged Apps") {
                for app in summary.topApps { model.separateMergedApps(from: app.key) }
            }
        }
        Divider()
        Button("Export This Device’s Calls…") { model.openExport(.device(summary.id)) }
        Button("Hide This Device") { model.hideDevice(summary.id) }
    }
}


// MARK: - Filter bar

private struct FilterBar: View {
    @Environment(AppModel.self) private var model
    @FocusState private var focused: Bool
    @State private var showsHelp = false

    var body: some View {
        @Bindable var model = model
        let problems = model.query.problems
        let activeOverrides = model.activeRuleCount
        HStack(spacing: 8) {
            
            if activeOverrides > 0 {
                OverridesWarning(count: activeOverrides)
            }
            
            HStack(spacing: 0) {
                Button {
                    focused = true
                } label: {
                    Text("Filter")
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(Theme.text2)
                        .padding(.horizontal, 10)
                        .frame(maxHeight: .infinity)
                        .background(Theme.field)
                        .overlay(alignment: .trailing) { Rectangle().fill(Theme.line2).frame(width: 1) }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .keyboardShortcut("f", modifiers: .command)
                .help("Focus the filter (⌘F)")
                HStack(spacing: 6) {
                    TextField("Filter calls", text: $model.searchText, prompt: Text("Search by URL, method, or status"))
                        .textFieldStyle(.plain)
                        .font(.system(size: 12.5, design: .monospaced))
                        .focused($focused)
                    if !problems.isEmpty {
                        Image(systemName: "questionmark.circle.fill").foregroundStyle(Theme.warn)
                            .help("Not understood: \(problems.joined(separator: ", "))")
                    }
                    if !model.searchText.isEmpty {
                        Button {
                            model.searchText = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.text3)
                        }
                        .buttonStyle(.plain)
                        .help("Clear the filter")
                    }
                    Button {
                        showsHelp.toggle()
                    } label: {
                        Text("{ }").font(.system(size: 11.5, weight: .semibold, design: .monospaced)).foregroundStyle(Theme.accent)
                    }
                    .buttonStyle(.plain)
                    .help("What you can type in the filter")
                    .popover(isPresented: $showsHelp, arrowEdge: .bottom) { FilterHelp() }
                }
                .padding(.horizontal, 10)
                .frame(maxHeight: .infinity)
                .background(Theme.bg)
            }
            .frame(height: 32)
            .frame(maxWidth: .infinity)
            .clipShape(RoundedRectangle(cornerRadius: 6))
            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(focused ? Theme.accent : Theme.line2, lineWidth: focused ? 1.5 : 1))

            Button("Reset") { model.resetFilters() }
                .buttonStyle(.field)
                .foregroundStyle(Theme.text2)
                .disabled(!model.isFiltering)
                .help("Show every call again")
                .fixedSize(horizontal: true, vertical: false)

        }
        .pigeonGlassGroup()
        .padding(.horizontal, 18)
        .padding(.vertical, 10)
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.line).frame(height: 1) }
    }
}

private struct FilterHelp: View {
    private let rows: [(String, String)] = [
        ("feed", "Words match the URL, method, GraphQL operation, status and app"),
        ("status:4xx  status:500  status:>=400", "By status code"),
        ("method:POST", "By method"),
        ("host:api  path:/feed", "By host or path"),
        ("app:MyApp", "By app"),
        ("is:failed  is:mocked  is:pending  is:slow  is:locked", "Failed, answered by an override, waiting, over 1 s, not decrypted"),
        ("time>500  time<100ms  time>2s", "By duration"),
        ("-host:analytics", "A minus leaves matches out"),
        ("\"two words\"", "Quotes keep words together")
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Filter").font(.system(size: 13, weight: .semibold))
            Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 6) {
                ForEach(rows, id: \.0) { row in
                    GridRow {
                        Text(row.0).font(.system(size: 11.5, design: .monospaced)).foregroundStyle(Theme.accent).textSelection(.enabled)
                        Text(row.1).font(.system(size: 11.5)).foregroundStyle(Theme.text2)
                    }
                }
            }
            Text("Terms combine: all of them must match.").font(.system(size: 11)).foregroundStyle(Theme.text3)
        }
        .padding(14)
        .frame(width: 520)
    }
}


// MARK: - Call list

/// One line of the call list: a heading, a branch, or a captured call.
private enum ListItem: Identifiable {
    enum ID: Hashable {
        case row(String)
        case folder(TrafficPathTree.Folder.ID)
    }

    case heading(id: String, title: String, count: Int, expanded: Bool?)
    case host(AppModel.HostGroup, expanded: Bool)
    case folder(TrafficPathTree.Folder, depth: Int, expanded: Bool)
    case call(HTTPRecord, id: String, indent: CGFloat, showsHost: Bool, pathLabel: String? = nil)

    var id: ID {
        switch self {
        case .heading(let id, _, _, _), .call(_, let id, _, _, _): .row(id)
        case .host(let group, _): .row(TrafficRow.hostPrefix + group.baseURL)
        case .folder(let folder, _, _): .folder(folder.id)
        }
    }
}

private struct CallList: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pinnedExpanded = true
    @FocusState private var listFocused: Bool

    var body: some View {
        @Bindable var model = model
        let shown = model.filteredRecords
        let hosts = model.trafficLayout == .byHost ? model.hostGroups(from: shown) : []
        let items = items(shown: shown, hosts: hosts)
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                Picker("Traffic layout", selection: $model.trafficLayout) {
                    ForEach(AppModel.TrafficLayout.allCases, id: \.self) { layout in
                        Text(layout.rawValue).tag(layout)
                    }
                }
                .pigeonTabs()
                .help("Calls in the order they happened, or grouped by host and URL path")
                Chip(title: "Pinned only", isOn: $model.showPinnedOnly, help: "Show only calls to pinned hosts and endpoints")
                Chip(title: "Hide noise", isOn: $model.hideNoise, help: "Hide analytics, ads, images, fonts and video segments")
                Spacer(minLength: 4)
                if !hosts.isEmpty {
                    let anyOpen = hosts.contains { model.isExpanded(.host($0.baseURL)) }
                    Button(anyOpen ? "Collapse all" : "Expand all") {
                        animateDisclosure {
                            if anyOpen { model.collapseAllBranches(in: hosts) } else { model.expandAllBranches(in: hosts) }
                        }
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 11.5))
                    .foregroundStyle(Theme.accent)
                }
                Text(shown.count == model.records.count ? "\(shown.count.formatted()) calls"
                                                        : "\(shown.count.formatted()) of \(model.records.count.formatted())")
                    .font(.system(size: 11.5).monospacedDigit())
                    .foregroundStyle(Theme.text2)
            }
            .pigeonGlassGroup()
            .padding(.horizontal, 14)
            .frame(height: 40)
            .overlay(alignment: .bottom) { Rectangle().fill(Theme.line).frame(height: 1) }

            if model.records.isEmpty {
                TrafficPlaceholder()
            } else if shown.isEmpty {
                VStack(spacing: 8) {
                    Text("No calls match").font(.system(size: 13, weight: .semibold))
                    Text("Change the filter, or pick All devices.").font(.system(size: 12)).foregroundStyle(Theme.text2)
                    Button("Reset") { model.resetFilters() }
                        .buttonStyle(.header)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 0) {
                            GeometryReader { geometry in
                                Color.clear.preference(key: ListOffsetKey.self, value: geometry.frame(in: .named("calls")).minY)
                            }
                            .frame(height: 0)
                            ForEach(items) { item in
                                row(item).id(item.id)
                            }
                        }
                        .padding(.vertical, 4)
                        .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: model.liveAppendRevision)
                    }
                    .coordinateSpace(name: "calls")
                    .onPreferenceChange(ListOffsetKey.self) { offset in
                        Task { @MainActor in
                            model.updateCardScrollState(offset: offset)
                        }
                    }
                    .focusable()
                    .focusEffectDisabled()
                    .focused($listFocused)
                    .onKeyPress(.downArrow) { move(by: 1, in: items, proxy: proxy) }
                    .onKeyPress(.upArrow) { move(by: -1, in: items, proxy: proxy) }
                    .onKeyPress(.return) {
                        guard let record = model.selectedRecord else { return .ignored }
                        model.openInComposer(record)
                        return .handled
                    }
                }
            }
        }
    }

    private func items(shown: [HTTPRecord], hosts: [AppModel.HostGroup]) -> [ListItem] {
        var items: [ListItem] = []
        let pinned = model.showPinnedOnly ? [] : model.pinnedEndpointRecords(from: shown)
        switch model.trafficLayout {
        case .list:
            if !pinned.isEmpty {
                items.append(.heading(id: TrafficRow.pinnedGroupID, title: "Pinned endpoints", count: pinned.count, expanded: pinnedExpanded))
                if pinnedExpanded {
                    items += pinned.map { .call($0, id: TrafficRow.pinnedCallPrefix + $0.id.uuidString, indent: 14, showsHost: false) }
                }
                items.append(.heading(id: TrafficRow.allCallsID, title: "All calls", count: shown.count, expanded: nil))
            }
            items += shown.map { .call($0, id: $0.id.uuidString, indent: 14, showsHost: false) }
        case .byHost:
            if !pinned.isEmpty {
                items.append(.heading(id: TrafficRow.pinnedGroupID, title: "Pinned endpoints", count: pinned.count, expanded: pinnedExpanded))
                if pinnedExpanded {
                    items += pinned.map { .call($0, id: TrafficRow.pinnedCallPrefix + $0.id.uuidString, indent: 14, showsHost: true) }
                }
            }
            let pinnedHosts = hosts.filter { model.isPinned(.host, $0.baseURL) }
            let otherHosts = hosts.filter { !model.isPinned(.host, $0.baseURL) }
            func add(_ groups: [AppModel.HostGroup]) {
                for group in groups {
                    let expanded = model.isExpanded(.host(group.baseURL))
                    items.append(.host(group, expanded: expanded))
                    if expanded {
                        appendPaths(in: group.pathTree, to: &items)
                    }
                }
            }
            if !pinnedHosts.isEmpty {
                items.append(.heading(id: TrafficRow.pinnedHostsID, title: "Pinned hosts", count: pinnedHosts.count, expanded: nil))
                add(pinnedHosts)
            }
            if !pinnedHosts.isEmpty || !pinned.isEmpty, !otherHosts.isEmpty {
                items.append(.heading(id: TrafficRow.otherHostsID, title: pinnedHosts.isEmpty ? "All hosts" : "Other hosts",
                                      count: otherHosts.count, expanded: nil))
            }
            add(otherHosts)
        }
        return items
    }

    private func appendPaths(in tree: TrafficPathTree, to items: inout [ListItem]) {
        enum Entry {
            case folder(TrafficPathTree.Folder, depth: Int)
            case calls([TrafficPathTree.Call], depth: Int)
        }

        var pending: [Entry] = []
        func enqueue(folders: [TrafficPathTree.Folder], calls: [TrafficPathTree.Call], depth: Int) {
            pending.append(.calls(calls, depth: depth))
            pending.append(contentsOf: folders.reversed().map { .folder($0, depth: depth) })
        }

        enqueue(folders: tree.folders, calls: tree.calls, depth: 1)
        while let entry = pending.popLast() {
            switch entry {
            case .folder(let folder, let depth):
                let expanded = model.isExpanded(.folder(folder.id))
                items.append(.folder(folder, depth: depth, expanded: expanded))
                if expanded {
                    enqueue(folders: folder.folders, calls: folder.calls, depth: depth + 1)
                }
            case .calls(let calls, let depth):
                let indent = treeIndent(depth) + PathFolderRow.iconInset
                for call in calls {
                    items.append(.call(call.record, id: call.record.id.uuidString, indent: indent,
                                       showsHost: false, pathLabel: call.title))
                }
            }
        }
    }

    private func treeIndent(_ depth: Int) -> CGFloat {
        14 + CGFloat(min(depth, 9)) * 8
    }

    @ViewBuilder
    private func row(_ item: ListItem) -> some View {
        switch item {
        case .heading(let id, let title, let count, let expanded):
            Button {
                if id == TrafficRow.pinnedGroupID { pinnedExpanded.toggle() }
            } label: {
                HStack(spacing: 6) {
                    if let expanded {
                        Text(expanded ? "▾" : "▸").foregroundStyle(Theme.text3).frame(width: 10)
                    }
                    if id == TrafficRow.pinnedGroupID || id == TrafficRow.pinnedHostsID {
                        Image(systemName: "pin.fill").font(.system(size: 9)).foregroundStyle(Theme.accent)
                    }
                    Text(title.uppercased()).font(.system(size: 10.5, weight: .semibold)).kerning(0.6)
                    Text(count.formatted())
                        .font(.system(size: 10.5, weight: .medium).monospacedDigit())
                        .padding(.horizontal, 6)
                        .frame(height: 16)
                        .background(Theme.field, in: Capsule())
                    Spacer()
                }
                .foregroundStyle(Theme.text2)
                .padding(.horizontal, 14)
                .frame(height: 30)
                .overlay(alignment: .top) { Rectangle().fill(Theme.line).frame(height: 1) }
                .overlay(alignment: .bottom) { Rectangle().fill(Theme.line).frame(height: 1) }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .modifier(TrafficRowBackground(base: Theme.card2, highlight: Theme.field))
        case .host(let group, let expanded):
            HostRow(group: group, expanded: expanded) {
                animateDisclosure { model.setExpanded(.host(group.baseURL), !expanded) }
            }
            .contextMenu {
                Button("Expand All") { animateDisclosure { model.expandBranch(group) } }
                Divider()
                CallMenu(id: TrafficRow.hostPrefix + group.baseURL)
            }
        case .folder(let folder, let depth, let expanded):
            PathFolderRow(folder: folder, indent: treeIndent(depth), expanded: expanded) {
                animateDisclosure { model.setExpanded(.folder(folder.id), !expanded) }
            }
            .contextMenu {
                Button("Expand All") { animateDisclosure { model.expandBranch(folder) } }
            }
        case .call(let record, let id, let indent, let showsHost, let pathLabel):
            CallRow(record: record, indent: indent, showsHost: showsHost, pathLabel: pathLabel,
                    selected: model.selectedRecordID == record.id) {
                listFocused = true
                if model.selectedRecordID != record.id { model.selectedRecordID = record.id }
            } open: {
                model.openInComposer(record)
            }
            .contextMenu { CallMenu(id: id) }
        }
    }

    private func animateDisclosure(_ change: () -> Void) {
        withAnimation(reduceMotion ? nil : .snappy(duration: 0.28), change)
    }

    private func move(by step: Int, in items: [ListItem], proxy: ScrollViewProxy) -> KeyPress.Result {
        let calls: [(id: String, record: HTTPRecord)] = items.compactMap {
            if case .call(let record, let id, _, _, _) = $0 { (id, record) } else { nil }
        }
        guard !calls.isEmpty else { return .ignored }
        let current = calls.firstIndex { $0.record.id == model.selectedRecordID && !$0.id.hasPrefix(TrafficRow.pinnedCallPrefix) }
            ?? calls.firstIndex { $0.record.id == model.selectedRecordID }
        let next = current.map { min(max($0 + step, 0), calls.count - 1) } ?? (step > 0 ? 0 : calls.count - 1)
        model.selectedRecordID = calls[next].record.id
        proxy.scrollTo(ListItem.ID.row(calls[next].id))
        return .handled
    }
}

private struct ListOffsetKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = nextValue() }
}

private struct TrafficRowBackground: ViewModifier {
    var selected = false
    var base = Color.clear
    var highlight = Theme.card2
    @State private var hovering = false

    func body(content: Content) -> some View {
        content
            .background(selected ? Theme.selection : (hovering ? highlight : base))
            .onHover { hovering = $0 }
    }
}

/// A captured call with its request metadata, displayed on one line.
private struct CallRow: View {
    @Environment(AppModel.self) private var model
    let record: HTTPRecord
    let indent: CGFloat
    let showsHost: Bool
    let pathLabel: String?
    let selected: Bool
    let select: () -> Void
    let open: () -> Void

    var body: some View {
        Button(action: select) { content }
            .buttonStyle(.plain)
            .simultaneousGesture(TapGesture(count: 2).onEnded { open() })
            .modifier(TrafficRowBackground(selected: selected))
            .accessibilityAddTraits(selected ? .isSelected : [])
            .accessibilityAction(named: "Open in Composer", open)
    }

    private var content: some View {
        HStack(spacing: 0) {
            if pathLabel == nil {
                timestamp
                status
                method
            }
            HStack(spacing: pathLabel == nil ? 4 : PathFolderRow.spacing) {
                if pathLabel != nil {
                    TrafficTreeIcon(record: record)
                }
                if model.isPinned(.endpoint, record.endpointKey) {
                    Image(systemName: "pin.fill").font(.system(size: 8.5)).foregroundStyle(Theme.accent).help("Pinned endpoint")
                }
                Text(displayPath)
                    .font(.system(size: 11.5, weight: record.graphQLOperation == nil ? .regular : .medium, design: .monospaced))
                    .lineLimit(1)
                    .truncationMode(.middle)
                if NoiseFilter.isNoise(record) {
                    Text("noise").font(.system(size: 10)).foregroundStyle(Theme.text3)
                }
                if let rule = model.overrideRule(for: record) {
                    OverrideTag(rule: rule)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .help(record.url.absoluteString)
            HStack(spacing: 2) {
                if record.overrideName != nil {
                    Image(systemName: "pencil.line").font(.system(size: 10, weight: .semibold)).foregroundStyle(Theme.warn)
                        .help("Answered by the override “\(record.overrideName ?? "")”")
                }
                if pathLabel == nil, case .tunneled = record.state {
                    Image(systemName: "lock").font(.system(size: 10, weight: .semibold)).foregroundStyle(Theme.text2)
                        .help("Passed through without decryption")
                }
            }
            .frame(width: pathLabel == nil ? 22 : nil, alignment: .leading)
            if pathLabel == nil {
                Text(Self.shortHost(record.host))
                    .font(.system(size: 10.5))
                    .foregroundStyle(Theme.text2)
                    .lineLimit(1)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1)
                    .background(Theme.field, in: RoundedRectangle(cornerRadius: 4))
                    .frame(width: 70, alignment: .leading)
                    .help(record.host)
            } else {
                method
                status
                timestamp
            }
            Text(Format.milliseconds(record.duration))
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle((record.duration ?? 0) > 1 ? Theme.warn : Theme.text2)
                .lineLimit(1)
                .frame(width: 54, alignment: .trailing)
        }
        .padding(.leading, indent)
        .padding(.trailing, 14)
        .frame(height: 27)
        .contentShape(Rectangle())
    }

    private var metadataAlignment: Alignment { pathLabel == nil ? .leading : .trailing }

    private var method: some View {
        Text(record.method)
            .font(.system(size: 10.5, design: .monospaced)).foregroundStyle(Theme.text2)
            .lineLimit(1)
            .frame(width: 50, alignment: metadataAlignment)
    }

    private var status: some View {
        RowStatus(record: record).frame(width: 36, alignment: metadataAlignment)
    }

    private var timestamp: some View {
        Text(Format.clock.string(from: record.startedAt))
            .font(.system(size: 11, design: .monospaced)).foregroundStyle(Theme.text3)
            .frame(width: 64, alignment: metadataAlignment)
    }

    private var displayPath: String {
        if let pathLabel {
            if let operation = record.graphQLOperation, !operation.isEmpty {
                return "\(pathLabel) · \(operation)"
            }
            if let query = record.url.query {
                return "\(pathLabel)?\(query)"
            }
            return pathLabel
        }
        let path = record.displayPath
        return showsHost ? "\(record.host)\(path.hasPrefix("/") ? "" : " · ")\(path)" : path
    }

    /// The host's first meaningful label, so the tag fits: "api" for api.example.com.
    static func shortHost(_ host: String) -> String {
        var labels = host.split(separator: ".").map(String.init)
        if labels.first == "www", labels.count > 2 { labels.removeFirst() }
        return labels.first ?? host
    }
}

/// "override" on a call whose endpoint an override covers: orange when on, grey when off.
private struct OverrideTag: View {
    let rule: OverrideRule

    var body: some View {
        let color = rule.isEnabled ? Theme.warn : Theme.text3
        Text(rule.isEnabled ? "override" : "override off")
            .font(.system(size: 10, weight: .medium))
            .foregroundStyle(color)
            .padding(.horizontal, 5)
            .padding(.vertical, 1)
            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(color.opacity(0.6)))
            .fixedSize()
            .help(rule.isEnabled ? "“\(rule.name)” is on: calls to this endpoint get local data, not the real server"
                                 : "“\(rule.name)” is off: calls to this endpoint go to the real server")
    }
}

private struct RowStatus: View {
    let record: HTTPRecord

    var body: some View {
        switch record.state {
        case .pending:
            ProgressView().controlSize(.mini).help("Waiting for the server")
        case .failed:
            Text("ERR").font(.system(size: 11, weight: .semibold, design: .monospaced)).foregroundStyle(Theme.bad)
                .help("No answer: the connection failed")
        case .tunneled:
            Text("—").font(.system(size: 11.5, design: .monospaced)).foregroundStyle(Theme.text2)
        case .completed:
            Text(record.statusCode.map(String.init) ?? "—")
                .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                .foregroundStyle(Theme.tone(for: record).fg)
        }
    }
}

private struct TrafficTreeIcon: View {
    static let folder = Self("folder.fill", Theme.info, "Folder")

    private let symbol: String
    private let tint: Color
    private let label: String

    private init(_ symbol: String, _ tint: Color, _ label: String) {
        self.symbol = symbol
        self.tint = tint
        self.label = label
    }

    init(record: HTTPRecord) {
        let outcome: String? = switch record.state {
        case .failed(let reason), .tunneled(let reason): reason
        default: record.statusCode.map { "HTTP \($0) \(HTTPStatus.reason($0))" }
        }
        let type = record.responseContentType
        switch record.responseKind {
        case .pending: self.init("clock", Theme.text3, "Waiting for response")
        case .tunneled: self.init("lock.fill", Theme.text3, outcome ?? "Passed through without decryption")
        case .connectionFailure: self.init("wifi.exclamationmark", Theme.bad, outcome ?? "Connection failed")
        case .clientError: self.init("exclamationmark.circle.fill", Theme.bad, outcome ?? "HTTP client error")
        case .serverError: self.init("server.rack", Theme.bad, outcome ?? "HTTP server error")
        case .redirect: self.init("arrow.turn.up.right", Theme.info, outcome ?? "Redirect")
        case .notModified: self.init("arrow.clockwise", Theme.text3, outcome ?? "Not modified")
        case .empty: self.init("doc", Theme.text3, "No response body")
        case .json: self.init("curlybraces", Theme.info, type ?? "JSON")
        case .image: self.init("photo", Theme.info, type ?? "Image")
        case .html: self.init("globe", Theme.text2, type ?? "HTML")
        case .code: self.init("chevron.left.forwardslash.chevron.right", Theme.text2, type ?? "Code")
        case .pdf: self.init("doc.richtext", Theme.text2, type ?? "PDF")
        case .audio: self.init("waveform", Theme.text2, type ?? "Audio")
        case .video: self.init("film", Theme.text2, type ?? "Video")
        case .font: self.init("textformat", Theme.text2, type ?? "Font")
        case .archive: self.init("archivebox", Theme.text2, type ?? "Archive")
        case .table: self.init("tablecells", Theme.text2, type ?? "Table")
        case .text: self.init("doc.text", Theme.text2, type ?? "Text")
        case .other: self.init("doc", Theme.text2, type ?? "Response")
        }
    }

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(tint)
            .frame(width: 16)
            .help(label)
            .accessibilityLabel(label)
    }
}

private struct PathFolderRow: View {
    static let spacing: CGFloat = 7
    private static let disclosureWidth: CGFloat = 10
    static var iconInset: CGFloat { spacing + disclosureWidth }

    let folder: TrafficPathTree.Folder
    let indent: CGFloat
    let expanded: Bool
    let toggle: () -> Void

    var body: some View {
        Button(action: toggle) {
            HStack(spacing: Self.spacing) {
                Text(expanded ? "▾" : "▸").foregroundStyle(Theme.text3).frame(width: Self.disclosureWidth)
                TrafficTreeIcon.folder.accessibilityHidden(true)
                Text(folder.title)
                    .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer(minLength: 4)
                Text(folder.callCount.formatted())
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(Theme.text3)
                    .frame(minWidth: 40, alignment: .trailing)
            }
            .font(.system(size: 12))
            .padding(.leading, indent)
            .padding(.trailing, 14)
            .frame(height: 27)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .modifier(TrafficRowBackground())
        .help("\(folder.id.baseURL)\(folder.id.path)")
        .accessibilityLabel(folder.title)
        .accessibilityValue(expanded ? "Expanded, \(folder.callCount) calls" : "Collapsed, \(folder.callCount) calls")
    }
}

/// A host in By host: its name, how many failed, a health bar and the count. Click to open or close it.
private struct HostRow: View {
    @Environment(AppModel.self) private var model
    let group: AppModel.HostGroup
    let expanded: Bool
    let toggle: () -> Void

    var body: some View {
        Button(action: toggle) {
            HStack(spacing: 8) {
                Text(expanded ? "▾" : "▸").foregroundStyle(Theme.text3).frame(width: 10)
                if model.isPinned(.host, group.baseURL) {
                    Image(systemName: "pin.fill").font(.system(size: 9)).foregroundStyle(Theme.accent).help("Pinned host")
                }
                Text(group.baseURL.components(separatedBy: "://").last ?? group.baseURL)
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .help(group.baseURL)
                if group.isPending { ProgressView().controlSize(.mini) }
                Spacer(minLength: 4)
                if group.failureCount > 0 {
                    Text("\(group.failureCount) failed").font(.system(size: 11)).foregroundStyle(Theme.bad)
                }
                HostHealth(group: group)
                Text(group.records.count.formatted())
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(Theme.text3)
                    .frame(minWidth: 40, alignment: .trailing)
            }
            .font(.system(size: 12))
            .padding(.horizontal, 14)
            .padding(.top, 8)
            .padding(.bottom, 5)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .modifier(TrafficRowBackground())
    }
}

/// A thin bar of how a host's calls went: green, amber, red.
private struct HostHealth: View {
    let group: AppModel.HostGroup

    var body: some View {
        let total = max(group.records.count, 1)
        let bad = group.records.filter { record in
            if case .failed = record.state { return true }
            return (record.statusCode ?? 0) >= 500
        }.count
        let warn = group.records.filter { (400..<500).contains($0.statusCode ?? 0) }.count
        GeometryReader { geometry in
            HStack(spacing: 0) {
                Rectangle().fill(Theme.ok).frame(width: geometry.size.width * CGFloat(total - bad - warn) / CGFloat(total))
                Rectangle().fill(Theme.warn).frame(width: geometry.size.width * CGFloat(warn) / CGFloat(total))
                Rectangle().fill(Theme.bad).frame(width: geometry.size.width * CGFloat(bad) / CGFloat(total))
            }
        }
        .frame(width: 60, height: 5)
        .background(Theme.field)
        .clipShape(Capsule())
        .help("\(group.records.count - bad - warn) fine, \(warn) client errors, \(bad) server errors or failures")
    }
}

/// IDs shared by the list rows and their right-click menus.
enum TrafficRow {
    static let hostPrefix = "host:"
    static let pinnedGroupID = "pinned-endpoints"
    static let allCallsID = "all-calls"
    static let pinnedHostsID = "pinned-hosts"
    static let otherHostsID = "other-hosts"
    /// A call listed under Pinned endpoints also appears in the main list; the prefix keeps the IDs unique.
    static let pinnedCallPrefix = "pinned:"

    static func recordID(from id: String) -> UUID? {
        UUID(uuidString: id.hasPrefix(pinnedCallPrefix) ? String(id.dropFirst(pinnedCallPrefix.count)) : id)
    }

    @MainActor
    static func record(for id: String, in model: AppModel) -> HTTPRecord? {
        guard let uuid = recordID(from: id) else { return nil }
        return model.records.first { $0.id == uuid }
    }
}

/// The right-click menu of a call or a host row.
private struct CallMenu: View {
    @Environment(AppModel.self) private var model
    let id: String

    var body: some View {
        if id.hasPrefix(TrafficRow.hostPrefix) {
            let baseURL = String(id.dropFirst(TrafficRow.hostPrefix.count))
            PinButton(kind: .host, id: baseURL, noun: "Host")
            Divider()
            Button("Show Only This Host") { model.focus(onHost: baseURL) }
            Button("Copy Base URL") { Clipboard.copy(baseURL) }
            Divider()
            Button("Export This Host’s Calls…") { model.openExport(.host(baseURL)) }
        } else if let record = TrafficRow.record(for: id, in: model) {
            RecordActions(record: record)
        }
    }
}

/// Every action on one call, for the right-click menu and the details' More menu.
struct RecordActions: View {
    @Environment(AppModel.self) private var model
    let record: HTTPRecord

    var body: some View {
        Button("Open in Composer") { model.openInComposer(record) }
        if model.showsDetailResponse {
            Divider()
            if let rule = model.overrideRule(for: record) {
                Button(rule.isEnabled ? "Turn Override Off" : "Turn Override On") {
                    model.setRuleEnabled(rule.id, !rule.isEnabled)
                }
                Button("Edit Override…") { model.editOverrideInline(for: record) }
                Button("Edit Override in Overrides…") { model.createOverride(from: record) }
            } else {
                Button("Override Response…") { model.editOverrideInline(for: record) }
                    .disabled(record.state != .completed)
            }
        }
        Divider()
        PinButton(kind: .endpoint, id: record.endpointKey, noun: "Endpoint")
        PinButton(kind: .host, id: record.baseURL, noun: "Host")
        Divider()
        Button("Copy URL") { Clipboard.copy(record.url.absoluteString) }
        Button("Copy Base URL") { Clipboard.copy(record.baseURL) }
        Button("Copy cURL") { Clipboard.copy(record.curlCommand) }
        Divider()
        Button("Show Only This Host") { model.focus(onHost: record.baseURL) }
        Divider()
        Button("Export This Call…") { model.openExport(.selected(record.id)) }
        Button("Export This Host’s Calls…") { model.openExport(.host(record.baseURL)) }
    }
}

/// "Pin Endpoint" / "Unpin Endpoint", used in every right-click menu.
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

