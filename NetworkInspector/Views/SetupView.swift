import AppKit
import CoreImage.CIFilterBuiltins
import InspectorCore
import SwiftUI

struct SetupView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Form {
            DevicesSection(model: model)
            AppleTVInstallSection(model: model)
            MacSection(model: model)
            SimulatorsSection(model: model)
            ProxySection(model: model)
            AgentsSection(model: model)
            DecryptionSection(model: model)
        }
        .formStyle(.grouped)
        .navigationTitle("Setup")
    }
}

// MARK: - iPhone & Apple TV

/// Installs the profile on Apple TVs paired with Xcode, with no typing on the TV.
private struct AppleTVInstallSection: View {
    @Bindable var model: AppModel

    var body: some View {
        Section {
            if model.pairedTVs.isEmpty {
                Text(model.isLookingUpTVs ? "Looking for paired Apple TVs…" : "No Apple TV is paired with this Mac yet.")
                    .foregroundStyle(.secondary)
            }
            ForEach(model.pairedTVs) { tv in
                HStack {
                    Image(systemName: "appletv")
                        .foregroundStyle(tv.isReachable ? Color.primary : Color.secondary)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(tv.name)
                        Text([tv.osVersion.map { "tvOS \($0)" }, tv.isReachable ? "awake" : "asleep or unreachable"]
                            .compactMap { $0 }.joined(separator: " · "))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    status(for: tv)
                    Button("Install Profile") { model.installProfile(on: tv) }
                        .disabled(model.tvInstallStatus[tv.id] == .installing)
                        .help(tv.isReachable ? "Install or replace the profile on \(tv.name)"
                                             : "\(tv.name) looks asleep. Wake it with the remote first; trying anyway is fine.")
                }
            }
            HStack {
                Button("Refresh") { model.refreshPairedTVs() }
                    .disabled(model.isLookingUpTVs)
                Button("Install on All Awake TVs") { model.installProfileOnAwakeTVs() }
                    .disabled(!model.pairedTVs.contains(where: \.isReachable))
                if model.isLookingUpTVs { ProgressView().controlSize(.small) }
            }
            DisclosureGroup("Pair a new Apple TV (once per TV)") {
                StepList(steps: [
                    "On the TV: Settings › Remotes and Devices › Remote App and Devices, and leave it open.",
                    "On this Mac: Xcode › Window › Devices and Simulators. Pick the TV and enter the code it shows.",
                    "On the TV, turn on Developer Mode if asked: Settings › Privacy & Security › Developer Mode.",
                    "Click Refresh above. The TV stays paired: from then on the profile is sent from here.",
                ])
            }
        } header: {
            Text("Apple TV: install without typing")
        } footer: {
            Text("Uses Xcode's pairing (xcrun devicectl) to send the same profile, signed, to the TV over the network. tvOS still asks for one confirmation: open Settings on the TV and select the Pigeon profile. Then turn on the certificate in Settings › General › About › Certificate Trust Settings if the TV's calls show as locked.")
                .font(.caption).foregroundStyle(.secondary)
        }
        .onAppear { model.refreshPairedTVs() }
    }

    @ViewBuilder
    private func status(for tv: PairedAppleTV) -> some View {
        switch model.tvInstallStatus[tv.id] {
        case .installing:
            ProgressView().controlSize(.small)
        case .sent(let date):
            Label("Sent \(date.formatted(date: .omitted, time: .shortened))", systemImage: "checkmark.circle.fill")
                .foregroundStyle(.green).font(.caption)
            Text("On the TV, open Settings and select the Pigeon profile to install it.")
                .font(.caption).foregroundStyle(.secondary).lineLimit(2).frame(maxWidth: 260, alignment: .leading)
        case .failed(let reason):
            Label("Failed", systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange).font(.caption)
                .help(reason)
            Text(reason).font(.caption).foregroundStyle(.secondary).lineLimit(2).frame(maxWidth: 260, alignment: .leading)
        case nil:
            EmptyView()
        }
    }
}

private struct DevicesSection: View {
    @Bindable var model: AppModel

    var body: some View {
        Section {
            Toggle("Include the Wi-Fi network in the profile", isOn: $model.includeWiFi)
            if model.includeWiFi {
                TextField("Wi-Fi name", text: $model.wifiName, prompt: Text("Office Wi-Fi"))
                SecureField("Wi-Fi password", text: $model.wifiPassword, prompt: Text("Required for the Wi-Fi part of the profile"))
            }
            Toggle("Use this Mac's name instead of its IP address", isOn: $model.useBonjourName)
                .help("Keeps working when the IP address changes. Check it on your devices before relying on it.")

            if model.profileIsStale, let old = model.lastProfileDownloadHost {
                Label("Devices set up with \(old) need the profile again: the Mac's address is now \(model.proxyHost).",
                      systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
            }

            HStack(alignment: .top, spacing: 20) {
                if let qr = QRCode.image(for: model.iPhoneSetupURL) {
                    VStack(spacing: 4) {
                        Image(nsImage: qr)
                            .interpolation(.none)
                            .resizable()
                            .frame(width: 150, height: 150)
                        Text("iPhone: scan, open in Safari").font(.caption).foregroundStyle(.secondary)
                    }
                    .help(model.iPhoneSetupURL)
                }
                VStack(alignment: .leading, spacing: 8) {
                    Text("Apple TV: type this in Add Profile").font(.caption).foregroundStyle(.secondary)
                    Text(model.profileURL)
                        .font(.system(size: 22, weight: .semibold, design: .monospaced))
                        .textSelection(.enabled)
                    HStack {
                        Button("Copy") {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(model.profileURL, forType: .string)
                        }
                        Button("Save Profile…") { model.saveProfileToFile() }
                            .help("Save the profile as a file to install with Apple Configurator, if the device can't reach this Mac")
                    }
                    if model.includeWiFi && (model.wifiName.isEmpty || model.wifiPassword.isEmpty) {
                        Text("Add the Wi-Fi name and password, or the profile only installs the certificate and the proxy must be set by hand. Apple TV can't ask for a missing password.")
                            .font(.caption).foregroundStyle(.orange)
                    }
                }
            }
            .padding(.vertical, 6)

            DisclosureGroup("Apple TV steps") {
                StepList(steps: [
                    "Remove any old Charles or proxy profile first: Settings › General › Privacy & Security › Profiles. One that sets up the same Wi-Fi blocks this one (\"Can't Add Profile\"), and its old proxy stops the download.",
                    "Settings › General › Privacy & Security: highlight Share Apple TV Analytics and press Play/Pause.",
                    "Choose Add Profile and type the address above.",
                    "Install the profile.",
                    "Settings › General › About › Certificate Trust Settings: turn on the Pigeon certificate.",
                    "If Add Profile fails with a timeout, the TV can't reach this Mac: use Save Profile… and install the file with Apple Configurator instead."
                ])
            }
            DisclosureGroup("iPhone steps") {
                StepList(steps: [
                    "Remove any old Charles or proxy profile for the same Wi-Fi first: Settings › General › VPN & Device Management.",
                    "Scan the QR code with the Camera. The page must open in Safari: other browsers only download the file.",
                    "Tap Install profile, then Allow.",
                    "Settings › General › VPN & Device Management: tap Pigeon and install it.",
                    "Settings › General › About › Certificate Trust Settings: turn on the Pigeon certificate."
                ])
            }
        } header: {
            Text("iPhone & Apple TV")
        } footer: {
            Text("The profile holds the certificate and the Wi-Fi network with this Mac as its proxy, like a profile made in Apple Configurator. It is served from this Mac on your local network, so nothing is uploaded anywhere.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }
}

// MARK: - This Mac

private struct MacSection: View {
    let model: AppModel

    var body: some View {
        Section {
            Toggle("Capture this Mac's traffic", isOn: Binding(
                get: { model.isCapturingMac },
                set: { model.setCaptureMac($0) }
            ))
            HStack {
                if model.isMacTrusted {
                    Label("This Mac trusts the certificate", systemImage: "checkmark.seal.fill").foregroundStyle(.green)
                } else {
                    Label("This Mac does not trust the certificate yet", systemImage: "seal").foregroundStyle(.secondary)
                    Spacer()
                    Button("Trust Certificate…") { model.trustCertificateOnMac() }
                }
            }
            if let error = model.macError {
                Text(error).font(.caption).foregroundStyle(.red)
            }
        } header: {
            Text("This Mac")
        } footer: {
            Text("Sets the Mac's HTTP and HTTPS proxy to Pigeon, and puts your previous settings back when you turn it off or quit. Simulators use the Mac's network, so this also captures them. Apps that copy the proxy when they start (some terminals, command-line tools and Electron apps) keep using it until you restart them.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }
}

// MARK: - Simulators

private struct SimulatorsSection: View {
    @Bindable var model: AppModel

    var body: some View {
        Section {
            Toggle("Install the certificate in booted simulators automatically", isOn: $model.autoSetupSimulators)
            if model.simulators.isEmpty {
                Text("No simulators are running.").foregroundStyle(.secondary)
            }
            ForEach(model.simulators) { simulator in
                HStack {
                    Image(systemName: simulator.runtime.hasPrefix("tvOS") ? "appletv" : "iphone")
                    Text(simulator.name)
                    Text(simulator.runtime).foregroundStyle(.secondary)
                    Spacer()
                    if simulator.certificateInstalled {
                        Label("Ready", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                    } else if let error = simulator.lastError {
                        Label("Failed", systemImage: "xmark.circle.fill").foregroundStyle(.red).help(error)
                    } else {
                        ProgressView().controlSize(.small)
                    }
                }
            }
            if !model.simulators.isEmpty {
                Button("Install Again in All Simulators") { model.reinstallSimulatorCertificates() }
            }
        } header: {
            Text("Simulators")
        } footer: {
            if !model.isCapturingMac {
                Text("Turn on Capture this Mac's traffic so simulator calls go through the proxy.")
                    .font(.caption).foregroundStyle(.orange)
            }
        }
    }
}

// MARK: - Proxy

private struct ProxySection: View {
    let model: AppModel
    @State private var portText = ""

    var body: some View {
        Section("Proxy") {
            HStack {
                Text("Port")
                TextField("", text: $portText).frame(width: 80)
                Button("Apply") {
                    if let port = Int(portText), (1024...65535).contains(port) {
                        model.port = port
                        model.startProxy()
                    } else {
                        portText = String(model.port)
                    }
                }
                Spacer()
                if let error = model.proxyError {
                    Text(error).foregroundStyle(.red).font(.caption)
                } else {
                    Label("Listening on \(model.macIPAddress ?? "this Mac"):\(String(model.port))", systemImage: "circle.fill")
                        .foregroundStyle(.green)
                }
            }
        }
        .onAppear { portText = String(model.port) }
    }
}

// MARK: - AI agents

/// Turns on the MCP server and shows how to connect Cursor, Claude, VS Code and other agents.
private struct AgentsSection: View {
    let model: AppModel
    @State private var client: Client = .cursor
    @State private var portText = ""

    enum Client: String, CaseIterable, Identifiable {
        case cursor = "Cursor", claudeCode = "Claude Code", vscode = "VS Code", claudeDesktop = "Claude Desktop", other = "Other"
        var id: String { rawValue }
    }

    var body: some View {
        Section {
            Toggle(isOn: Binding(get: { model.isMCPEnabled }, set: { model.setMCPEnabled($0) })) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Let AI agents use this app (MCP server)")
                    Text("Agents can read captured calls, wait for new ones, send requests and add overrides. Only apps on this Mac can connect.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            if let error = model.mcpError {
                Text(error).foregroundStyle(.red).font(.caption)
            }
            HStack {
                Text("Port")
                TextField("", text: $portText).frame(width: 80)
                Button("Apply") {
                    if let port = Int(portText), (1024...65535).contains(port), port != model.port {
                        model.setMCPEnabled(model.isMCPEnabled, port: port)
                    } else {
                        portText = String(model.mcpPort)
                    }
                }
                Spacer()
                if model.isMCPEnabled {
                    Label(model.mcpURL, systemImage: "circle.fill").foregroundStyle(.green).textSelection(.enabled)
                }
            }
            if model.isMCPEnabled {
                Picker("Connect", selection: $client) {
                    ForEach(Client.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                VStack(alignment: .leading, spacing: 6) {
                    Text(where_(client)).font(.caption).foregroundStyle(.secondary)
                    HStack(alignment: .top) {
                        Text(snippet(client))
                            .font(.system(.callout, design: .monospaced))
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(8)
                            .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 6))
                        Button("Copy") { Clipboard.copy(snippet(client)) }
                    }
                }
            }
        } header: {
            Text("AI Agents")
        } footer: {
            Text("Try asking your agent: \"Wait for the next call to /graphql from my app, then tell me what failed.\" ChatGPT connects only to servers on the internet, so it needs a tunnel to this Mac; agents on this Mac connect directly.")
                .font(.caption).foregroundStyle(.secondary)
        }
        .onAppear { portText = String(model.mcpPort) }
    }

    private func where_(_ client: Client) -> String {
        switch client {
        case .cursor: "Add to ~/.cursor/mcp.json (or Cursor Settings › MCP › Add new server):"
        case .claudeCode: "Run in Terminal:"
        case .vscode: "Add to .vscode/mcp.json in your project, or run “MCP: Add Server” from the Command Palette:"
        case .claudeDesktop: "Add to Claude Desktop's claude_desktop_config.json (Settings › Developer › Edit Config). It needs Node.js:"
        case .other: "Any client that supports Streamable HTTP can use this URL:"
        }
    }

    private func snippet(_ client: Client) -> String {
        let url = model.mcpURL
        switch client {
        case .cursor:
            return """
            {
              "mcpServers": {
                "pigeon": { "url": "\(url)" }
              }
            }
            """
        case .claudeCode:
            return "claude mcp add --transport http pigeon \(url)"
        case .vscode:
            return """
            {
              "servers": {
                "pigeon": { "type": "http", "url": "\(url)" }
              }
            }
            """
        case .claudeDesktop:
            return """
            {
              "mcpServers": {
                "pigeon": { "command": "npx", "args": ["-y", "mcp-remote", "\(url)"] }
              }
            }
            """
        case .other:
            return url
        }
    }
}

// MARK: - Decryption

private struct DecryptionSection: View {
    @Bindable var model: AppModel

    var body: some View {
        Section {
            VStack(alignment: .leading) {
                Text("Never decrypt these hosts (one per line; subdomains included)")
                TextEditor(text: $model.excludedHostsText)
                    .font(.system(.callout, design: .monospaced))
                    .frame(minHeight: 60)
            }
            if !model.pinnedHosts.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Passed through because the app rejected the certificate:")
                    ForEach(model.pinnedHosts, id: \.self) { host in
                        Text(host).font(.system(.callout, design: .monospaced)).foregroundStyle(.secondary)
                    }
                    Button("Try Decrypting Them Again") { model.clearPinnedHosts() }
                }
            }
        } header: {
            Text("Decryption")
        } footer: {
            Text("Everything else is decrypted. Apple's own services (iCloud, Apple ID, push) pin their certificates, so they are always passed through. Other hosts that reject the certificate twice (usually certificate pinning) are passed through so the app keeps working.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }
}

private struct StepList: View {
    let steps: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("\(index + 1).").foregroundStyle(.secondary).monospacedDigit()
                    Text(step)
                }
            }
        }
        .padding(.vertical, 4)
    }
}

enum QRCode {
    static func image(for text: String) -> NSImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage?.transformed(by: CGAffineTransform(scaleX: 8, y: 8)),
              let cgImage = CIContext().createCGImage(output, from: output.extent) else { return nil }
        return NSImage(cgImage: cgImage, size: NSSize(width: output.extent.width, height: output.extent.height))
    }
}
