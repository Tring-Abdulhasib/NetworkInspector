import AppKit
import SwiftUI

@main
struct NetworkInspectorApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var model = AppModel.shared

    var body: some Scene {
        Window("Pigeon", id: "main") {
            ContentView()
                .environment(model)
                .frame(minWidth: 1080, minHeight: 640)
                .modifier(MainWindowReopener())
        }
        .windowStyle(.hiddenTitleBar)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Open…") { model.chooseLogFile() }
                    .keyboardShortcut("o", modifiers: .command)
                Button("Export…") { model.openExport(.shown) }
                    .keyboardShortcut("e", modifiers: [.command, .shift])
                    .disabled(model.records.isEmpty)
                Divider()
                Button("Clear Traffic") { model.clearTraffic() }
                    .keyboardShortcut("k", modifiers: .command)
                Button(model.isRecording ? "Pause Recording" : "Resume Recording") { model.isRecording.toggle() }
                    .keyboardShortcut("r", modifiers: .command)
            }
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var signalSources: [DispatchSourceSignal] = []
    /// Set when the Mac is logging out, restarting or shutting down: no alert may hold that up.
    private var isPoweringOff = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.willPowerOffNotification, object: nil, queue: .main
        ) { [weak self] _ in self?.isPoweringOff = true }

        // Needed when launched with `swift run`, which starts the app without a bundle.
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        MainActor.assumeIsolated { AppModel.shared.start() }

        // Ctrl-C in Terminal must still put the Mac's proxy settings back.
        for signalNumber in [SIGINT, SIGTERM] {
            signal(signalNumber, SIG_IGN)
            let source = DispatchSource.makeSignalSource(signal: signalNumber, queue: .main)
            source.setEventHandler {
                MainActor.assumeIsolated { AppModel.shared.shutdown() }
                exit(0)
            }
            source.resume()
            signalSources.append(source)
        }
    }

    /// Warns before quitting while apps still send their traffic to Pigeon: they were started while
    /// "Capture this Mac" was on and lose their network connection once the proxy stops.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard !isPoweringOff else { return .terminateNow }
        return MainActor.assumeIsolated {
            let model = AppModel.shared
            let apps = model.appsStillUsingProxy()
            guard !apps.isEmpty else { return .terminateNow }

            let list = apps.map { "• \($0.name)" + ($0.count > 1 ? " (\($0.count))" : "") }.joined(separator: "\n")
            let alert = NSAlert()
            alert.alertStyle = .warning
            alert.messageText = "Some apps still send their traffic through Pigeon"
            alert.informativeText = """
                These apps were started while Capture this Mac was on, so they keep using Pigeon's proxy \
                (127.0.0.1:\(model.port)) until they restart. If Pigeon quits, they lose their network connection:

                \(list)

                Keep Pigeon open and their traffic passes straight through. Or quit, then restart them \
                (for Claude Code, start a new session).
                """
            alert.addButton(withTitle: "Keep Pigeon Open")
            alert.addButton(withTitle: "Quit Anyway")
            NSApp.activate(ignoringOtherApps: true)
            guard alert.runModal() == .alertSecondButtonReturn else {
                Self.showMainWindow()
                return .terminateCancel
            }
            return .terminateNow
        }
    }

    /// Opens the main window, set once it first appears. SwiftUI discards a closed window, so it is opened anew.
    @MainActor static var reopenMainWindow: (() -> Void)?

    /// Brings the window back when quitting was cancelled after it had been closed.
    @MainActor private static func showMainWindow() {
        guard !NSApp.windows.contains(where: { $0.isVisible && $0.canBecomeMain }) else { return }
        reopenMainWindow?()
    }

    func applicationWillTerminate(_ notification: Notification) {
        MainActor.assumeIsolated { AppModel.shared.shutdown() }
    }

    /// Closing the window quits, so the proxy and the Mac's proxy settings never outlive the app.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

/// Hands SwiftUI's `openWindow` to the app delegate, which has no environment of its own.
private struct MainWindowReopener: ViewModifier {
    @Environment(\.openWindow) private var openWindow

    func body(content: Content) -> some View {
        content.onAppear {
            let open = openWindow
            AppDelegate.reopenMainWindow = { open(id: "main") }
        }
    }
}
