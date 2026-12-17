import InspectorCore
import SwiftUI
import UniformTypeIdentifiers

/// The window: a narrow rail of screens on the left, the chosen screen on the right.
struct ContentView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        HStack(spacing: 0) {
            Rail()
            Group {
                switch model.screen {
                case .traffic: TrafficView()
                case .composer: ComposerView()
                case .overrides: OverridesView()
                case .setup: SetupView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.bg)
        }
        .foregroundStyle(Theme.text)
        .tint(Theme.primary)
        .ignoresSafeArea(.container, edges: .top)
        .sheet(item: $model.exportRequest) { request in
            ExportSheet(request: request)
        }
        .onDrop(of: [.fileURL], isTargeted: nil) { providers in
            for provider in providers {
                _ = provider.loadObject(ofClass: URL.self) { url, _ in
                    guard let url else { return }
                    Task { @MainActor in AppModel.shared.openLogFile(url) }
                }
            }
            return !providers.isEmpty
        }
    }
}

private struct Rail: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var selection

    var body: some View {
        VStack(spacing: 6) {
            // Room for the window's close, minimise and zoom buttons.
            Color.clear.frame(height: 40)
            navigationButtons
            Spacer()
            AppearanceButton()
            ProxyStatus()
        }
        .padding(.bottom, 12)
        .frame(width: 76)
        .frame(maxHeight: .infinity)
        .background(Theme.rail)
    }

    private var navigationButtons: some View {
        VStack(spacing: 6) {
            ForEach(Array(AppModel.Screen.allCases.enumerated()), id: \.element) { index, screen in
                RailButton(screen: screen, number: index + 1, badge: badge(for: screen))
                    .matchedGeometryEffect(id: screen, in: selection)
            }
        }
        .background {
            RoundedRectangle(cornerRadius: 8)
                .fill(Theme.railOnBackground)
                .matchedGeometryEffect(id: model.screen, in: selection, isSource: false)
                .allowsHitTesting(false)
        }
        .animation(reduceMotion ? nil : .snappy(duration: 0.28), value: model.screen)
    }

    private func badge(for screen: AppModel.Screen) -> String? {
        switch screen {
        case .traffic: return model.records.isEmpty ? nil : Self.short(model.records.count)
        case .overrides: return model.activeRuleCount > 0 ? String(model.activeRuleCount) : nil
        case .setup: return model.proxyError != nil ? "!" : nil
        case .composer: return nil
        }
    }

    static func short(_ count: Int) -> String {
        count >= 1000 ? String(format: "%.1fk", Double(count) / 1000) : String(count)
    }
}

private struct RailButton: View {
    @Environment(AppModel.self) private var model
    let screen: AppModel.Screen
    let number: Int
    let badge: String?

    var body: some View {
        let selected = model.screen == screen
        Button {
            model.screen = screen
        } label: {
            VStack(spacing: 3) {
                Image(systemName: screen.systemImage)
                    .font(.system(size: 17, weight: .regular))
                    .frame(width: 24, height: 22)
                    // Both marks hang off the icon's corners, so a long count grows outward, not over it.
                    .overlay(alignment: .topLeading) {
                        if let badge {
                            Text(badge)
                                .font(.system(size: 9.5, weight: .bold).monospacedDigit())
                                .padding(.horizontal, 4)
                                .frame(minWidth: 16, minHeight: 15)
                                .foregroundStyle(screen == .setup ? Color.white : Color(hex: 0x2B3340))
                                .background(screen == .setup ? Color(hex: 0xC2413A) : Theme.railOn, in: Capsule())
                                .fixedSize()
                                .offset(x: 17, y: -6)
                        }
                    }
                    .overlay(alignment: .leading) {
                        if screen == .traffic {
                            Circle()
                                .fill(model.isRecording ? Color(hex: 0x7FC69A) : Theme.railText.opacity(0.5))
                                .frame(width: 6, height: 6)
                                .offset(x: -9)
                                .help(model.isRecording ? "Recording" : "Paused")
                        }
                    }
                Text(screen.rawValue)
                    .font(.system(size: 10, weight: selected ? .semibold : .regular))
            }
            .frame(width: 58, height: 50)
            .foregroundStyle(selected ? Theme.railOn : Theme.railText)
            .overlay(alignment: .topTrailing) {
                if let badge {
                    Text(badge)
                        .font(.system(size: 9.5, weight: .bold).monospacedDigit())
                        .padding(.horizontal, 4)
                        .frame(minWidth: 16, minHeight: 15)
                        .foregroundStyle(screen == .setup ? Color.white : Theme.railBadgeText)
                        .background(screen == .setup ? Theme.railAlertBadge : Theme.railOn, in: Capsule())
                        .offset(x: -2, y: 2)
                }
            }
            .overlay(alignment: .topLeading) {
                if screen == .traffic {
                    Circle()
                        .fill(model.isRecording ? Theme.railSuccess : Theme.railText.opacity(0.5))
                        .frame(width: 6, height: 6)
                        .offset(x: 7, y: 7)
                        .help(model.isRecording ? "Recording" : "Paused")
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
        .keyboardShortcut(KeyEquivalent(Character(String(number))), modifiers: .command)
        .help("\(screen.rawValue) (⌘\(number))")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// Light, dark or Auto (follows the Mac). A click moves to the next one; right-click to pick one.
private struct AppearanceButton: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let current = model.appearance
        Button {
            let all = Appearance.allCases
            model.appearance = all[(all.firstIndex(of: current)! + 1) % all.count]
        } label: {
            VStack(spacing: 3) {
                Image(systemName: current.systemImage).font(.system(size: 14))
                Text(current == .system ? "Auto" : current.rawValue).font(.system(size: 9.5))
            }
            .foregroundStyle(Theme.railText)
            .frame(width: 58, height: 40)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Appearance: \(current == .system ? "Auto, following the Mac" : current.rawValue). Click for the next one.")
        .contextMenu {
            ForEach(Appearance.allCases) { option in
                Button {
                    model.appearance = option
                } label: {
                    Label(option == .system ? "Auto" : option.rawValue,
                          systemImage: option == current ? "checkmark" : option.systemImage)
                }
            }
        }
        .accessibilityLabel("Appearance")
        .accessibilityValue(current == .system ? "Auto" : current.rawValue)
    }
}

private struct ProxyStatus: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Button {
            model.screen = .setup
        } label: {
            VStack(spacing: 3) {
                Circle()
                    .fill(model.proxyError == nil ? Theme.railSuccess : Theme.railError)
                    .frame(width: 8, height: 8)
                Text(":" + String(model.port))
                    .font(.system(size: 9.5, design: .monospaced))
                    .foregroundStyle(Theme.railText)
                if model.isCapturingMac {
                    Text("Mac on").font(.system(size: 9)).foregroundStyle(Theme.railText)
                }
            }
            .frame(width: 58)
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(model.proxyError ?? "Proxy on \(model.proxyHost):\(String(model.port))\(model.isCapturingMac ? ", capturing this Mac" : "")")
    }
}
