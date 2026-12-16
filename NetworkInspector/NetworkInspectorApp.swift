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

    func applicationDidFinishLaunching(_ notification: Notification) {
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

    func applicationWillTerminate(_ notification: Notification) {
        MainActor.assumeIsolated { AppModel.shared.shutdown() }
    }

    /// Closing the window quits, so the proxy and the Mac's proxy settings never outlive the app.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}
