import Foundation

/// Pages the proxy serves itself, so devices can fetch the profile straight from the Mac
/// (`http://<mac-ip>:<port>/tv`) instead of from a file hosted on GitHub.
struct LocalPages: Sendable {

    /// A device already using the proxy can also open `http://inspector.setup/`.
    static let setupHost = "inspector.setup"

    let certificateDER: [UInt8]
    let certificatePEM: String
    let profile: @Sendable () -> Data?

    struct Page {
        var status: Int
        var headers: [HeaderField]
        var body: Data
    }

    /// - Parameter userAgent: Used to spot iPhone browsers other than Safari, which cannot install profiles.
    func response(for rawPath: String, userAgent: String? = nil) -> Page {
        let path = rawPath.split(separator: "?").first.map(String.init)?.lowercased() ?? "/"
        switch path {
        case "/", "/index.html", "/iphone":
            return html(indexPage(blockingBrowser: Self.nonSafariBrowser(userAgent)))
        case "/tv", "/profile", "/p", "/profile.mobileconfig":
            guard let data = profile() else {
                return text(503, "The profile is not ready. Open Setup in Network Inspector on the Mac.")
            }
            // No "Content-Disposition: attachment": with it, iOS saves the profile as a file in Downloads
            // and asks which app should open it, instead of offering to install it.
            return Page(status: 200, headers: [
                HeaderField(name: "Content-Type", value: "application/x-apple-aspen-config"),
                HeaderField(name: "Cache-Control", value: "no-store")
            ], body: data)
        case "/cert", "/cert.cer", "/ssl":
            return Page(status: 200, headers: [
                HeaderField(name: "Content-Type", value: "application/x-x509-ca-cert"),
                HeaderField(name: "Cache-Control", value: "no-store")
            ], body: Data(certificateDER))
        case "/cert.pem":
            return Page(status: 200, headers: [
                HeaderField(name: "Content-Type", value: "application/x-pem-file"),
                HeaderField(name: "Content-Disposition", value: "attachment; filename=\"NetworkInspectorRootCA.pem\"")
            ], body: Data(certificatePEM.utf8))
        default:
            return text(404, "Not found. Try /tv for the device profile.")
        }
    }

    /// The name of the iOS browser if it is not Safari. Only Safari can install configuration profiles;
    /// other browsers (and in-app web views) just download the file.
    static func nonSafariBrowser(_ userAgent: String?) -> String? {
        guard let agent = userAgent, agent.contains("iPhone") || agent.contains("iPad") else { return nil }
        let markers: [(String, String)] = [
            ("CriOS", "Chrome"), ("FxiOS", "Firefox"), ("EdgiOS", "Edge"), ("OPiOS", "Opera"),
            ("DuckDuckGo", "DuckDuckGo"), ("GSA/", "the Google app"), ("Brave", "Brave"),
            ("FBAN", "Facebook"), ("Instagram", "Instagram"), ("Slack", "Slack")
        ]
        return markers.first { agent.contains($0.0) }?.1
    }

    private func text(_ status: Int, _ message: String) -> Page {
        Page(status: status, headers: [HeaderField(name: "Content-Type", value: "text/plain; charset=utf-8")], body: Data(message.utf8))
    }

    private func html(_ markup: String) -> Page {
        Page(status: 200, headers: [HeaderField(name: "Content-Type", value: "text/html; charset=utf-8")], body: Data(markup.utf8))
    }

    private func indexPage(blockingBrowser: String?) -> String {
        let browserWarning = blockingBrowser.map { browser in
            """
            <div class="warn"><b>Open this page in Safari.</b> \(browser) can't install profiles: it only downloads the file.
            Copy the address below, paste it into Safari, then tap Install profile.</div>
            <p class="url" id="u"></p>
            <script>document.getElementById('u').textContent = location.href;</script>
            """
        } ?? ""
        return """
        <!doctype html>
        <html><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
        <title>Network Inspector</title>
        <style>
        body { font: -apple-system-body; font-family: -apple-system, sans-serif; max-width: 34rem; margin: 2rem auto; padding: 0 1rem; line-height: 1.5; }
        a.button { display: block; text-align: center; padding: .9rem; margin: 1rem 0; border-radius: .75rem; background: #0a84ff; color: white; text-decoration: none; font-weight: 600; }
        ol { padding-left: 1.2rem; }
        .warn { background: #ff9f0a33; border: 1px solid #ff9f0a; border-radius: .75rem; padding: .8rem; }
        .url { font: 1.1rem ui-monospace, monospace; word-break: break-all; user-select: all; -webkit-user-select: all; }
        </style></head>
        <body>
        <h1>Network Inspector</h1>
        \(browserWarning)
        <a class="button" href="/profile">Install profile</a>
        <ol>
        <li>In Safari, tap <b>Install profile</b>, then <b>Allow</b>.</li>
        <li>Open <b>Settings › General › VPN &amp; Device Management</b>, tap <b>Network Inspector</b>, and install it.</li>
        <li>Open <b>Settings › General › About › Certificate Trust Settings</b> and turn on <b>Network Inspector Root CA</b>.</li>
        </ol>
        <p><a href="/cert">Certificate only</a></p>
        </body></html>
        """
    }
}
