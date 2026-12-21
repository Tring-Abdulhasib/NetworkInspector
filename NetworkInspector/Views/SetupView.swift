import AppKit
import CoreImage.CIFilterBuiltins
import InspectorCore
import SwiftUI

/// Setup: a sidebar of sections, each with its state, and the chosen section on the right.
struct SetupView: View {
    @Environment(AppModel.self) private var model
    @AppStorage("setupPage") private var page: SetupPage = .proxy

    var body: some View {
        HStack(spacing: 0) {
            SetupSidebar(page: $page)
            Rectangle().fill(Theme.line).frame(width: 1)
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    let state = page.state(model)
                    HStack(alignment: .firstTextBaseline) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(page.title).font(.system(size: 16, weight: .semibold))
                            Text(page.summary).font(.system(size: 12)).foregroundStyle(Theme.text2)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 12)
                        HStack(spacing: 5) {
                            Circle().fill(state.color).frame(width: 7, height: 7)
                            Text(state.text).font(.system(size: 12)).foregroundStyle(state.color)
                        }
                    }
                    switch page {
                    case .proxy: ProxySection(model: model)
                    case .mac: MacSection(model: model)
                    case .simulators: SimulatorsSection(model: model)
                    case .profile: DevicesSection(model: model)
                    case .appleTV: AppleTVInstallSection(model: model)
                    case .decryption: DecryptionSection(model: model)
                    case .agents: AgentsSection(model: model)
                    }
                }
                .frame(maxWidth: 720, alignment: .leading)
                .padding(.horizontal, 24)
                .padding(.vertical, 18)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .id(page)
        }
        .background(Theme.bg)
        .onAppear { model.refreshPairedTVs() }
    }
}

/// The parts of Setup, in the order you usually set them up.
enum SetupPage: String, CaseIterable, Identifiable {
    case proxy, mac, simulators, profile, appleTV, decryption, agents

    var id: String { rawValue }

    /// The name in the sidebar.
    var name: String {
        switch self {
        case .proxy: "Proxy"
        case .mac: "This Mac"
        case .simulators: "Simulators"
        case .profile: "iPhone & Apple TV"
        case .appleTV: "Apple TV install"
        case .decryption: "Decryption"
        case .agents: "AI agents"
        }
    }

    /// The title of the section's panel and page.
    var title: String {
        switch self {
        case .profile: "iPhone & Apple TV profile"
        case .appleTV: "Apple TV: install without typing"
        case .agents: "AI agents (MCP)"
        default: name
        }
    }

    var summary: String {
        switch self {
        case .proxy: "The port devices connect to, and how they find this Mac."
        case .mac: "Capture this Mac's own traffic and trust Pigeon's certificate."
        case .simulators: "Simulators use the Mac's network; Pigeon installs its certificate in them."
        case .profile: "One profile sets up an iPhone or Apple TV: the certificate, plus the Wi-Fi with this Mac as its proxy."
        case .appleTV: "Send the profile to Apple TVs paired with Xcode, with no typing on the TV."
        case .decryption: "Choose hosts Pigeon never decrypts, and see the ones it passed through."
        case .agents: "Let Cursor, Claude, VS Code and other agents read calls and send requests."
        }
    }

    var systemImage: String {
        switch self {
        case .proxy: "dot.radiowaves.left.and.right"
        case .mac: "laptopcomputer"
        case .simulators: "apps.iphone"
        case .profile: "qrcode"
        case .appleTV: "appletv"
        case .decryption: "lock.open"
        case .agents: "sparkles"
        }
    }

    /// A few words on how the section stands, and their colour.
    @MainActor
    func state(_ model: AppModel) -> (text: String, color: Color) {
        switch self {
        case .proxy:
            model.proxyError == nil ? ("Listening on \(model.macIPAddress ?? "this Mac")", Theme.ok) : ("Not running", Theme.bad)
        case .mac:
            model.isMacTrusted ? ((model.isCapturingMac ? "Capturing · " : "") + "Certificate trusted", Theme.ok)
                               : ("Certificate not trusted yet", Theme.warn)
        case .simulators:
            (model.simulators.isEmpty ? "None running" : "\(model.simulators.count) running", Theme.text2)
        case .profile:
            model.profileIsStale ? ("Address changed", Theme.warn) : ("Scan or type the link", Theme.text2)
        case .appleTV:
            (model.isLookingUpTVs ? "Looking…"
                : model.pairedTVs.isEmpty ? "None paired"
                : "\(model.pairedTVs.filter(\.isReachable).count) of \(model.pairedTVs.count) awake", Theme.text2)
        case .decryption:
            model.pinnedHosts.isEmpty
                ? ("Everything else decrypted", Theme.text2)
                : ("\(model.pinnedHosts.count) host\(model.pinnedHosts.count == 1 ? "" : "s") passed through", Theme.warn)
        case .agents:
            model.mcpError != nil ? ("Not running", Theme.bad) : model.isMCPEnabled ? ("On", Theme.ok) : ("Off", Theme.text2)
        }
    }
}

/// The list of Setup sections. Arrow keys move through it.
private struct SetupSidebar: View {
    @Environment(AppModel.self) private var model
    @Binding var page: SetupPage

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Setup")
                .font(.system(size: 16, weight: .semibold))
                .padding(.horizontal, 16)
                .padding(.top, 16)
                .padding(.bottom, 4)
            Text("Pigeon changes nothing in your apps.")
                .font(.system(size: 11.5)).foregroundStyle(Theme.text2)
                .padding(.horizontal, 16)
                .padding(.bottom, 10)
            ScrollView {
                VStack(spacing: 2) {
                    ForEach(SetupPage.allCases) { item in
                        row(item)
                    }
                }
                .padding(.horizontal, 8)
            }
        }
        .frame(width: 230)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Theme.chrome)
        .focusable()
        .focusEffectDisabled()
        .onKeyPress(.upArrow) { move(-1) }
        .onKeyPress(.downArrow) { move(1) }
    }

    private func row(_ item: SetupPage) -> some View {
        let selected = item == page
        let state = item.state(model)
        return Button {
            page = item
        } label: {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: item.systemImage)
                    .font(.system(size: 13))
                    .frame(width: 18, height: 18)
                    .foregroundStyle(selected ? Theme.text : Theme.text2)
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.name).font(.system(size: 12.5, weight: selected ? .semibold : .regular))
                    HStack(spacing: 5) {
                        if state.color != Theme.text2 {
                            Circle().fill(state.color).frame(width: 6, height: 6)
                        }
                        Text(state.text).font(.system(size: 11)).foregroundStyle(Theme.text2).lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 7)
            .background(selected ? Theme.selection : Color.clear, in: RoundedRectangle(cornerRadius: 7))
            .contentShape(RoundedRectangle(cornerRadius: 7))
        }
        .buttonStyle(.plain)
        .help(item.summary)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityValue(state.text)
    }

    private func move(_ step: Int) -> KeyPress.Result {
        let all = SetupPage.allCases
        guard let index = all.firstIndex(of: page) else { return .ignored }
        page = all[max(0, min(all.count - 1, index + step))]
        return .handled
    }
}

/// The rows of a Setup section in one bordered card. The page heading above it names the section and its state.
private struct SetupPanel<Content: View>: View {
    let page: SetupPage
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) { content() }
            .background(Theme.card)
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.line))
            .accessibilityElement(children: .contain)
            .accessibilityLabel(page.title)
    }
}

private struct SetupToggle: View {
    let title: String
    var note: String?
    @Binding var isOn: Bool

    var body: some View {
        PanelRow(label: title, note: note) {
            Toggle("", isOn: $isOn).labelsHidden().toggleStyle(.switch).controlSize(.small)
        }
    }
}

/// A plain text field in a small bordered box.
private struct SetupField: ViewModifier {
    var width: CGFloat?

    func body(content: Content) -> some View {
        content
            .textFieldStyle(.plain)
            .font(.system(size: 12, design: .monospaced))
            .padding(.horizontal, 8)
            .frame(width: width, height: 24)
            .background(Theme.bg, in: RoundedRectangle(cornerRadius: 5))
            .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(Theme.line2))
    }
}

private extension View {
    func setupField(width: CGFloat? = nil) -> some View { modifier(SetupField(width: width)) }
}

/// A disclosure of numbered steps inside a panel.
private struct StepsRow: View {
    let title: String
    let steps: [String]
    @State private var open = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button {
                withAnimation(.snappy(duration: 0.15)) { open.toggle() }
            } label: {
                HStack {
                    Text(title).font(.system(size: 12))
                    Spacer()
                    Text(open ? "Hide steps" : "Show steps")
                        .font(.system(size: 11.5))
                        .padding(.horizontal, 10)
                        .frame(height: 24)
                        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Theme.line2))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if open { StepList(steps: steps).font(.system(size: 12)) }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.line).frame(height: 1) }
    }
}

// MARK: - Proxy

private struct ProxySection: View {
    @Bindable var model: AppModel
    @State private var portText = ""
    @State private var portError: String?

    var body: some View {
        SetupPanel(page: .proxy) {
            PanelRow(label: "Port") {
                TextField("", text: $portText).setupField(width: 70)
                Button("Apply") {
                    if let port = Int(portText), (1024...65535).contains(port), port != model.mcpPort {
                        portError = nil
                        model.port = port
                        model.startProxy()
                    } else {
                        if Int(portText) == model.mcpPort {
                            portError = "Port \(model.mcpPort) is used by AI agents (Setup › AI agents). Pick another port, such as 9090."
                        }
                        portText = String(model.port)
                    }
                }
                .buttonStyle(HeaderButtonStyle(height: 24))
            }
            if let portError {
                PanelNote(portError, color: Theme.bad)
            }
            if let error = model.proxyError {
                PanelNote(error, color: Theme.bad)
            }
            SetupToggle(title: "Use this Mac's name instead of its IP address",
                        note: "Keeps working when the IP address changes. Check it on your devices before relying on it.",
                        isOn: $model.useBonjourName)
        }
        .onAppear { portText = String(model.port) }
    }
}

// MARK: - This Mac

private struct MacSection: View {
    let model: AppModel

    var body: some View {
        SetupPanel(page: .mac) {
            SetupToggle(title: "Capture this Mac's traffic", isOn: Binding(
                get: { model.isCapturingMac },
                set: { model.setCaptureMac($0) }
            ))
            PanelRow(label: "Certificate") {
                ValueBox(text: "Pigeon Root CA", color: Theme.text2)
                if !model.isMacTrusted {
                    Button("Trust Certificate…") { model.trustCertificateOnMac() }.buttonStyle(HeaderButtonStyle(height: 24))
                }
            }
            if let error = model.macError {
                PanelNote(error, color: Theme.bad)
            }
            PanelNote("Sets the Mac's HTTP and HTTPS proxy to Pigeon, and puts your previous settings back when you turn it off or quit. Simulators use the Mac's network, so this also captures them. Apps that copy the proxy when they start (some terminals, command-line tools and Electron apps) keep using it until you restart them.")
        }
    }
}

// MARK: - Simulators

private struct SimulatorsSection: View {
    @Bindable var model: AppModel

    var body: some View {
        SetupPanel(page: .simulators) {
            SetupToggle(title: "Install the certificate in booted simulators automatically", isOn: $model.autoSetupSimulators)
            if model.simulators.isEmpty {
                PanelRow(label: "No simulators are running.") { EmptyView() }
            }
            ForEach(model.simulators) { simulator in
                PanelRow(label: "\(simulator.name) · \(simulator.runtime)") {
                    if simulator.certificateInstalled {
                        ValueBox(text: "Ready", color: Theme.ok)
                    } else if let error = simulator.lastError {
                        ValueBox(text: "Failed", color: Theme.bad).help(error)
                    } else {
                        ProgressView().controlSize(.small)
                    }
                }
            }
            if !model.simulators.isEmpty {
                PanelRow(label: "All booted simulators") {
                    Button("Install Again in All Simulators") { model.reinstallSimulatorCertificates() }
                        .buttonStyle(HeaderButtonStyle(height: 24))
                }
            }
            if !model.isCapturingMac {
                PanelNote("Turn on Capture this Mac's traffic so simulator calls go through the proxy.", color: Theme.bad)
            }
        }
    }
}

// MARK: - iPhone & Apple TV profile

private struct DevicesSection: View {
    @Environment(\.colorScheme) private var colorScheme
    @Bindable var model: AppModel

    var body: some View {
        SetupPanel(page: .profile) {
            if model.profileIsStale, let old = model.lastProfileDownloadHost {
                PanelNote("Devices set up with \(old) need the profile again: the Mac's address is now \(model.proxyHost).", color: Theme.warn)
            }
            HStack(alignment: .top, spacing: 16) {
                if let qr = QRCode.image(for: model.iPhoneSetupURL, logo: NSApp.applicationIconImage,
                                         colorScheme: colorScheme) {
                    VStack(spacing: 4) {
                        Image(nsImage: qr)
                            .interpolation(.high)
                            .resizable()
                            .frame(width: 164, height: 164)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                            .accessibilityLabel("iPhone setup QR code")
                        Text("iPhone: scan, open in Safari").font(.system(size: 11)).foregroundStyle(Theme.text2)
                    }
                    .help(model.iPhoneSetupURL)
                }
                VStack(alignment: .leading, spacing: 8) {
                    Text("Apple TV: type this in Add Profile").font(.system(size: 11.5)).foregroundStyle(Theme.text2)
                    Text(model.profileURL)
                        .font(.system(size: 18, weight: .semibold, design: .monospaced))
                        .textSelection(.enabled)
                    HStack {
                        Button("Copy") { Clipboard.copy(model.profileURL) }.buttonStyle(.header)
                        Button("Save Profile…") { model.saveProfileToFile() }
                            .buttonStyle(.header)
                            .help("Save the profile as a file to install with Apple Configurator, if the device can't reach this Mac")
                    }
                }
            }
            .padding(12)
            .overlay(alignment: .bottom) { Rectangle().fill(Theme.line).frame(height: 1) }
            SetupToggle(title: "Include the Wi-Fi network in the profile", isOn: $model.includeWiFi)
            if model.includeWiFi {
                PanelRow(label: "Wi-Fi name") {
                    TextField("", text: $model.wifiName, prompt: Text("Office Wi-Fi")).setupField(width: 220)
                }
                PanelRow(label: "Wi-Fi password") {
                    SecureField("", text: $model.wifiPassword, prompt: Text("Required for the Wi-Fi part"))
                        .setupField(width: 220)
                }
                if model.wifiName.isEmpty || model.wifiPassword.isEmpty {
                    PanelNote("Add the Wi-Fi name and password, or the profile only installs the certificate and the proxy must be set by hand. Apple TV can't ask for a missing password.", color: Theme.warn)
                }
            }
            StepsRow(title: "Step-by-step for Apple TV", steps: [
                "Remove any old Charles or proxy profile first: Settings › General › Privacy & Security › Profiles. One that sets up the same Wi-Fi blocks this one (\"Can't Add Profile\"), and its old proxy stops the download.",
                "Settings › General › Privacy & Security: highlight Share Apple TV Analytics and press Play/Pause.",
                "Choose Add Profile and type the address above.",
                "Install the profile.",
                "Settings › General › About › Certificate Trust Settings: turn on the Pigeon certificate.",
                "If Add Profile fails with a timeout, the TV can't reach this Mac: use Save Profile… and install the file with Apple Configurator instead."
            ])
            StepsRow(title: "Step-by-step for iPhone", steps: [
                "Remove any old Charles or proxy profile for the same Wi-Fi first: Settings › General › VPN & Device Management.",
                "Scan the QR code with the Camera. The page must open in Safari: other browsers only download the file.",
                "Tap Download profile, then Allow.",
                "Open Settings, tap Profile Downloaded, then tap Install. If it’s missing, find Pigeon under General › VPN & Device Management.",
                "Settings › General › About › Certificate Trust Settings: turn on the Pigeon certificate."
            ])
            PanelNote("The profile holds the certificate and the Wi-Fi network with this Mac as its proxy, like a profile made in Apple Configurator. It is served from this Mac on your local network, so nothing is uploaded anywhere.")
        }
    }
}

// MARK: - Apple TV install

/// Installs the profile on Apple TVs paired with Xcode, with no typing on the TV.
private struct AppleTVInstallSection: View {
    @Bindable var model: AppModel
    @State private var removing: PairedAppleTV?

    var body: some View {
        SetupPanel(page: .appleTV) {
            if model.pairedTVs.isEmpty {
                PanelRow(label: model.isLookingUpTVs ? "Looking for paired Apple TVs…" : "No Apple TV is paired with this Mac yet.") {
                    EmptyView()
                }
            }
            ForEach(model.pairedTVs) { tv in
                PanelRow(label: [tv.name, tv.osVersion.map { "tvOS \($0)" }].compactMap { $0 }.joined(separator: " · ")) {
                    TVRowControls(model: model, tv: tv) { removing = tv }
                }
            }
            if !model.pairedTVs.isEmpty {
                let needing = model.awakeTVsNeedingProfile
                PanelRow(label: "Awake TVs without this Mac's current profile") {
                    Button(needing.isEmpty ? "All Up to Date" : "Install on \(needing.count) TV\(needing.count == 1 ? "" : "s")") {
                        model.installProfileOnAwakeTVs()
                    }
                    .buttonStyle(HeaderButtonStyle(height: 24))
                    .disabled(needing.isEmpty)
                    .help(needing.isEmpty ? "Every awake TV has this Mac's current profile, or is waiting for it to be confirmed."
                                          : "Send the profile to " + needing.map(\.name).joined(separator: ", "))
                }
            }
            PanelRow(label: "Look for paired Apple TVs again") {
                if model.isLookingUpTVs { ProgressView().controlSize(.small) }
                Button("Refresh") { model.refreshPairedTVs() }
                    .buttonStyle(HeaderButtonStyle(height: 24))
                    .disabled(model.isLookingUpTVs)
            }
            StepsRow(title: "Pair a new Apple TV (once per TV)", steps: [
                "On the TV: Settings › Remotes and Devices › Remote App and Devices, and leave it open.",
                "On this Mac: Xcode › Window › Devices and Simulators. Pick the TV and enter the code it shows.",
                "On the TV, turn on Developer Mode if asked: Settings › Privacy & Security › Developer Mode.",
                "Click Refresh above. The TV stays paired: from then on the profile is sent from here.",
            ])
            PanelNote("Uses Xcode's pairing (xcrun devicectl) to send the same profile, signed, to the TV over the network. tvOS still asks for one confirmation: open Settings on the TV and select the Pigeon profile. Then turn on the certificate in Settings › General › About › Certificate Trust Settings if the TV's calls show as locked. Remove takes the profile off the TV with no confirmation there. Each awake TV is asked which profiles it has every 30 seconds while this page is open.")
        }
        .task {
            // Keeps each row's state live: TVs wake and sleep, and profiles change on the TV itself.
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(30))
                guard !Task.isCancelled else { return }
                model.refreshPairedTVs()
            }
        }
        .confirmationDialog(removing.map { "Remove the Pigeon profile from \($0.name)?" } ?? "",
                            isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
                            presenting: removing) { tv in
            Button("Remove Profile", role: .destructive) { model.removeProfile(from: tv) }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("The TV stops trusting Pigeon's certificate and leaves the Wi-Fi network the profile added, so its calls no longer go through this Mac. Install Profile puts it back.")
        }
    }
}

// MARK: - Decryption

private struct DecryptionSection: View {
    @Bindable var model: AppModel

    var body: some View {
        SetupPanel(page: .decryption) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Never decrypt these hosts").font(.system(size: 12))
                Text("One per line; subdomains included").font(.system(size: 11)).foregroundStyle(Theme.text2)
                TextEditor(text: $model.excludedHostsText)
                    .font(.system(size: 12, design: .monospaced))
                    .scrollContentBackground(.hidden)
                    .padding(4)
                    .frame(minHeight: 60)
                    .background(Theme.bg, in: RoundedRectangle(cornerRadius: 6))
                    .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Theme.line2))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .overlay(alignment: .bottom) { Rectangle().fill(Theme.line).frame(height: 1) }
            if !model.pinnedHosts.isEmpty {
                PanelRow(label: "Passed through: the app rejected the certificate") {
                    Button("Try Decrypting Them Again") { model.clearPinnedHosts() }.buttonStyle(HeaderButtonStyle(height: 24))
                }
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(model.pinnedHosts, id: \.self) { host in ValueBox(text: host, color: Theme.text2) }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .overlay(alignment: .bottom) { Rectangle().fill(Theme.line).frame(height: 1) }
            }
            PanelNote("Everything else is decrypted. Apple's own services (iCloud, Apple ID, push) pin their certificates, so they are always passed through. Other hosts that reject the certificate twice (usually certificate pinning) are passed through so the app keeps working.")
        }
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
        SetupPanel(page: .agents) {
            SetupToggle(title: "Let AI agents use this app",
                        note: "Agents can read captured calls, wait for new ones, send requests, add overrides and export calls. Only apps on this Mac can connect.",
                        isOn: Binding(get: { model.isMCPEnabled }, set: { model.setMCPEnabled($0) }))
            if let error = model.mcpError {
                PanelNote(error, color: Theme.bad)
            }
            PanelRow(label: "Port") {
                TextField("", text: $portText).setupField(width: 70)
                Button("Apply") {
                    if let port = Int(portText), (1024...65535).contains(port), port != model.port {
                        model.setMCPEnabled(model.isMCPEnabled, port: port)
                    } else {
                        portText = String(model.mcpPort)
                    }
                }
                .buttonStyle(HeaderButtonStyle(height: 24))
            }
            if model.isMCPEnabled {
                PanelRow(label: "Address") {
                    ValueBox(text: model.mcpURL)
                    Button("Copy") { Clipboard.copy(model.mcpURL) }.buttonStyle(HeaderButtonStyle(height: 24))
                }
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Connect").font(.system(size: 12))
                        Spacer()
                        Picker("Client", selection: $client) {
                            ForEach(Client.allCases) { option in
                                Text(option.rawValue).tag(option)
                            }
                        }
                        .pigeonTabs()
                    }
                    Text(where_(client)).font(.system(size: 11.5)).foregroundStyle(Theme.text2)
                    HStack(alignment: .top) {
                        Text(snippet(client))
                            .font(.system(size: 11.5, design: .monospaced))
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(8)
                            .background(Theme.field, in: RoundedRectangle(cornerRadius: 6))
                        Button("Copy snippet") { Clipboard.copy(snippet(client)) }.buttonStyle(HeaderButtonStyle(height: 24))
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .overlay(alignment: .bottom) { Rectangle().fill(Theme.line).frame(height: 1) }
            }
            PanelNote("Try asking your agent: \"Wait for the next call to /graphql from my app, then tell me what failed.\" ChatGPT connects only to servers on the internet, so it needs a tunnel to this Mac; agents on this Mac connect directly.")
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

private enum QRCode {
    private static let imageContext = CIContext()

    static func image(for text: String, logo: NSImage, colorScheme: ColorScheme) -> NSImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "H"
        guard let output = filter.outputImage else { return nil }

        // Replace Core Image's one-module border with the card's own margin.
        let symbol = output.extent.insetBy(dx: 1, dy: 1)
        let moduleCount = Int(symbol.width)
        var pixels = [UInt8](repeating: 255, count: moduleCount * moduleCount * 4)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        imageContext.render(output, toBitmap: &pixels, rowBytes: moduleCount * 4, bounds: symbol,
                            format: .RGBA8, colorSpace: colorSpace)
        guard pixels.first == 0 else { return nil }

        let margin = 2
        let pixelsPerModule = 12
        let sideInModules = moduleCount + 2 * margin
        let imageSide = sideInModules * pixelsPerModule
        guard let canvas = CGContext(data: nil, width: imageSide, height: imageSide,
                                     bitsPerComponent: 8, bytesPerRow: 0, space: colorSpace,
                                     bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        let (foreground, background): (NSColor, NSColor) = colorScheme == .dark ? (.white, .black) : (.black, .white)
        canvas.setFillColor(background.cgColor)
        canvas.fill(CGRect(x: 0, y: 0, width: imageSide, height: imageSide))
        canvas.scaleBy(x: CGFloat(pixelsPerModule), y: CGFloat(pixelsPerModule))

        let outlineInset = CGFloat(margin) / 2
        let outline = CGRect(x: 0, y: 0, width: sideInModules, height: sideInModules)
            .insetBy(dx: outlineInset, dy: outlineInset)
        canvas.setStrokeColor(foreground.withAlphaComponent(0.85).cgColor)
        canvas.setLineWidth(0.5)
        canvas.addPath(CGPath(roundedRect: outline, cornerWidth: 2, cornerHeight: 2, transform: nil))
        canvas.strokePath()

        canvas.translateBy(x: CGFloat(margin), y: CGFloat(margin))

        let finderSize: CGFloat = 7
        let farEdge = CGFloat(moduleCount) - finderSize
        let finders = [CGPoint(x: 0, y: farEdge), CGPoint(x: farEdge, y: farEdge), .zero].map {
            CGRect(origin: $0, size: CGSize(width: finderSize, height: finderSize))
        }

        canvas.setFillColor(foreground.cgColor)
        for row in 0..<moduleCount {
            for column in 0..<moduleCount where pixels[(row * moduleCount + column) * 4] < 128 {
                let module = CGRect(x: column, y: moduleCount - 1 - row, width: 1, height: 1)
                let center = CGPoint(x: module.midX, y: module.midY)
                guard !finders.contains(where: { $0.contains(center) }) else { continue }
                canvas.fillEllipse(in: module.insetBy(dx: 0.05, dy: 0.05))
            }
        }
        for finder in finders {
            let ring = CGMutablePath()
            ring.addRoundedRect(in: finder, cornerWidth: 1.7, cornerHeight: 1.7)
            ring.addRoundedRect(in: finder.insetBy(dx: 1, dy: 1), cornerWidth: 0.8, cornerHeight: 0.8)
            canvas.addPath(ring)
            canvas.fillPath(using: .evenOdd)
            canvas.fillEllipse(in: finder.insetBy(dx: 2, dy: 2))
        }

        if let pigeon = logo.cgImage(forProposedRect: nil, context: nil, hints: nil) {
            let logoSide = min(CGFloat(moduleCount) * 0.24, 11)
            let origin = (CGFloat(moduleCount) - logoSide) / 2
            let badge = CGRect(x: origin, y: origin, width: logoSide, height: logoSide)
            canvas.setFillColor(background.cgColor)
            canvas.addPath(CGPath(roundedRect: badge, cornerWidth: 1.5, cornerHeight: 1.5, transform: nil))
            canvas.fillPath()
            canvas.interpolationQuality = .high
            canvas.draw(pigeon, in: badge)
        }

        guard let image = canvas.makeImage() else { return nil }
        return NSImage(cgImage: image, size: NSSize(width: imageSide, height: imageSide))
    }
}

/// One TV's state and the buttons that fit it, from what the TV itself reports: Install when it has no
/// Pigeon profile, Remove when it has this Mac's current one, Update or Replace when it has an old one or
/// another Mac's.
private struct TVRowControls: View {
    let model: AppModel
    let tv: PairedAppleTV
    let onRemove: () -> Void

    var body: some View {
        let status = model.tvInstallStatus[tv.id]
        let state = model.tvProfileState[tv.id]
        switch status {
        case .installing:
            busy("Sending…")
        case .removing:
            busy("Removing…")
        default:
            if case .failed(let reason) = status {
                ValueBox(text: "Failed: \(reason)", color: Theme.bad).frame(maxWidth: 220).help(reason)
            }
            if !tv.isReachable {
                ValueBox(text: state.map { "Asleep · \(Self.lastSeen($0))" } ?? "Asleep", color: Theme.text2)
                    .help("\(tv.name) is asleep or off the network, so it can't be asked or sent anything. Wake it with the remote: this page checks again within 30 seconds.")
            } else if case .sent = status, state != .current {
                waiting
            } else if state == .waiting {
                waiting
            } else if let state {
                controls(for: state)
            } else if model.checkingTVs.contains(tv.id) {
                busy("Checking…")
            } else {
                ValueBox(text: "Couldn't check", color: Theme.text2)
                    .help("\(tv.name) didn't say which profiles it has. Refresh to ask again.")
                installButton("Install Profile")
                removeButton
            }
        }
    }

    @ViewBuilder
    private func controls(for state: TVProfileState) -> some View {
        switch state {
        case .notInstalled:
            ValueBox(text: "Not installed", color: Theme.text2)
                .help("\(tv.name) has no Pigeon profile, so its calls don't come through this Mac.")
            installButton("Install Profile")
        case .current:
            ValueBox(text: "Installed", color: Theme.ok)
                .help("\(tv.name) has this Mac's current profile.")
            removeButton
        case .outdated:
            ValueBox(text: "Old address", color: Theme.warn)
                .help("\(tv.name) has this Mac's profile, made for another proxy address or Wi-Fi network. Update sends the current one, which replaces it.")
            installButton("Update")
            removeButton
        case .otherMac:
            ValueBox(text: "Another Mac's profile", color: Theme.warn)
                .help("\(tv.name) has Pigeon's profile from another Mac: it trusts that Mac's certificate and sends its calls there. Replace sends this Mac's profile instead.")
            installButton("Replace")
            removeButton
        case .waiting:
            waiting
        }
    }

    private var waiting: some View {
        HStack(spacing: 8) {
            ValueBox(text: "Waiting: select it in the TV's Settings", color: Theme.warn)
                .help("The profile is on \(tv.name) but isn't installed until someone opens Settings on the TV and selects the Pigeon profile. This row turns to Installed once that's done.")
            installButton("Send Again")
        }
    }

    private func busy(_ text: String) -> some View {
        HStack(spacing: 6) {
            ProgressView().controlSize(.small)
            ValueBox(text: text, color: Theme.text2)
        }
    }

    private func installButton(_ title: String) -> some View {
        Button(title) { model.installProfile(on: tv) }
            .buttonStyle(HeaderButtonStyle(height: 24))
            .help("Send this Mac's profile to \(tv.name)")
    }

    private var removeButton: some View {
        Button("Remove", action: onRemove)
            .buttonStyle(HeaderButtonStyle(height: 24))
            .help("Remove the Pigeon profile from \(tv.name)")
    }

    private static func lastSeen(_ state: TVProfileState) -> String {
        switch state {
        case .notInstalled: "had no profile"
        case .current: "had the profile"
        case .outdated: "had an old profile"
        case .otherMac: "had another Mac's profile"
        case .waiting: "profile waiting"
        }
    }
}
