import Foundation

/// Pages the proxy serves itself, so devices can fetch the profile straight from the Mac
/// (`http://<mac-ip>:<port>/tv`) instead of from a file hosted on GitHub.
struct LocalPages: Sendable {

    /// A device already using the proxy can also open `http://inspector.setup/`.
    static let setupHost = "inspector.setup"

    let certificateDER: [UInt8]
    let certificatePEM: String
    let profile: @Sendable () -> Data?
    let profileIncludesWiFi: @Sendable () -> Bool
    let setupIconPNG: Data?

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
            return html(indexPage(requiresSafari: Self.nonSafariBrowser(userAgent) != nil))
        case "/tv", "/profile", "/p", "/profile.mobileconfig":
            guard let data = profile() else {
                return text(503, "The profile is not ready. Open Setup in Pigeon on the Mac.")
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
                HeaderField(name: "Content-Disposition", value: "attachment; filename=\"PigeonRootCA.pem\"")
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
        Page(status: 200, headers: [
            HeaderField(name: "Content-Type", value: "text/html; charset=utf-8"),
            HeaderField(name: "Cache-Control", value: "no-store")
        ], body: Data(markup.utf8))
    }

    private static let continuousCornerMasks = [
        ("top-left", 0), ("top-right", 90), ("bottom-right", 180), ("bottom-left", 270)
    ].map { corner, rotation in
        // The first two controls lie on the entry edge, and the last two lie on the exit edge.
        // This gives both ends zero curvature. Mirroring the halves gives them equal curvature
        // at the midpoint. The solid tail overlaps the straight masks on whole-pixel tiles.
        let svg = """
        <svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 200 200">
          <path transform="rotate(\(rotation) 100 100)"
            d="M0 100 C0 64 0 40 20 20 C40 0 64 0 100 0 H200 V200 H0 Z"/>
        </svg>
        """
        return "--mask-\(corner): url(\"data:image/svg+xml;base64,\(Data(svg.utf8).base64EncodedString())\");"
    }.joined(separator: "\n")

    private func indexPage(requiresSafari: Bool) -> String {
        let includesWiFi = profileIncludesWiFi()
        let profileDescription = includesWiFi
            ? "Adds the Pigeon certificate and sets up the Wi-Fi proxy."
            : "Adds the Pigeon certificate. Wi-Fi proxy setup is manual."
        let icon = setupIconPNG.map {
            """
            <img class="brand-icon" src="data:image/png;base64,\($0.base64EncodedString())" width="64" height="64" alt="">
            """
        } ?? ""
        let browserWarning = requiresSafari ? """
            <aside class="warning g2" aria-labelledby="safari-heading">
              <h2 id="safari-heading">Open this page in Safari</h2>
              <p>Copy this page’s address and open it in Safari.</p>
              <code class="setup-address g2" id="setup-address" tabindex="0" hidden></code>
            </aside>
            <script>
              const address = document.getElementById('setup-address');
              address.textContent = location.href;
              address.hidden = false;
            </script>
            """ : ""
        let download = requiresSafari
            ? #"<button class="download g2" type="button" disabled>Download profile</button>"#
            : #"<a class="download g2" href="/profile">Download profile</a>"#
        let proxyStep = includesWiFi ? "" : setupStep(
            4,
            title: "Configure Wi-Fi proxy",
            details: "Open your Wi-Fi network settings. Choose <strong>Configure Proxy › Manual</strong> and enter the host and port shown in Pigeon on your Mac."
        )

        return """
        <!doctype html>
        <html lang="en">
        <head>
        <meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <title>Pigeon · iPhone setup</title>
        <style>
          :root {
            \(Self.continuousCornerMasks)
            color-scheme: light dark;
            --page: #fff;
            --card: #fff;
            --line: #e7e2d6;
            --text: #2b3340;
            --muted: #5b6573;
            --button: #2b3340;
            --on-button: #f7f3e8;
            --field: #f2ede0;
            --warning: #a86412;
            --warning-fill: #faf0dc;
          }
          @media (prefers-color-scheme: dark) {
            :root {
              --page: #20262f;
              --card: #2b3340;
              --line: #363e4a;
              --text: #f2ede0;
              --muted: #c4bfb3;
              --button: #f2ede0;
              --on-button: #2b3340;
              --field: #333b47;
              --warning: #e8b865;
              --warning-fill: #3b3426;
            }
          }
          * { box-sizing: border-box; }
          body {
            margin: 0;
            background: var(--page);
            color: var(--text);
            font: 1rem/1.45 system-ui, -apple-system, sans-serif;
            overflow-wrap: anywhere;
          }
          main { max-width: 34rem; margin-inline: auto; padding: 1.5rem 1.125rem; }
          h1, h2, h3, p { margin: 0; }
          h1 { font-size: 2rem; line-height: 1.12; }
          h2 { font-size: 1.375rem; line-height: 1.2; }
          h3 { font-size: 1rem; line-height: 1.3; }
          .brand { display: flex; align-items: center; gap: .875rem; }
          .brand-icon { display: block; flex: none; }
          .subtitle, .profile-description, .steps p { color: var(--muted); }
          .subtitle { margin-top: .2rem; }
          .intro { margin: 1.25rem 0 .875rem; }
          .g2 {
            --corner-size: 1rem;
            --stroke-width: 0px;
            position: relative;
            isolation: isolate;
          }
          .g2::before, .g2::after {
            --tile: calc(var(--curve) * 2);
            --middle: calc(100% - var(--curve) * 2);
            --corners:
              var(--mask-top-left) left top / var(--tile) var(--tile) no-repeat,
              var(--mask-top-right) right top / var(--tile) var(--tile) no-repeat,
              var(--mask-bottom-right) right bottom / var(--tile) var(--tile) no-repeat,
              var(--mask-bottom-left) left bottom / var(--tile) var(--tile) no-repeat,
              linear-gradient(black, black) center / var(--middle) 100% no-repeat,
              linear-gradient(black, black) center / 100% var(--middle) no-repeat;
            content: "";
            position: absolute;
            z-index: -1;
            pointer-events: none;
            -webkit-mask: var(--corners);
            mask: var(--corners);
          }
          .g2::before {
            --curve: var(--corner-size);
            inset: 0;
            background: var(--stroke, transparent);
          }
          .g2::after {
            --curve: calc(var(--corner-size) - var(--stroke-width));
            inset: var(--stroke-width);
            background: var(--surface);
          }
          .g2:focus-visible {
            --stroke-width: 2px;
            --stroke: var(--text);
            outline: none;
          }
          .download {
            --surface: var(--button);
            display: grid;
            place-items: center;
            width: 100%;
            min-height: 3rem;
            padding: .625rem .875rem;
            appearance: none;
            border: 0;
            background: transparent;
            color: var(--on-button);
            font: inherit;
            font-weight: 700;
            text-align: center;
            text-decoration: none;
          }
          .download:disabled { --surface: var(--field); color: var(--muted); }
          .download:focus-visible { --stroke: var(--on-button); }
          .profile-description { margin: .5rem 0 1rem; }
          .card { --surface: var(--card); --stroke: var(--line); --stroke-width: 1px; padding: .875rem; }
          .steps { list-style: none; padding: 0; margin: .375rem 0 0; }
          .steps li {
            display: grid;
            grid-template-columns: auto minmax(0, 1fr);
            align-items: start;
            gap: .625rem;
            padding: .75rem 0;
          }
          .steps li + li { border-top: 1px solid var(--line); }
          .steps li:last-child { padding-bottom: .125rem; }
          .step-number {
            display: grid;
            place-items: center;
            width: 1.75rem;
            height: 1.75rem;
            border: 1px solid var(--muted);
            border-radius: 50%;
            font-size: .875rem;
            font-weight: 650;
          }
          .steps p { margin-top: .25rem; }
          .steps strong { color: var(--text); font-weight: 600; }
          .warning {
            --surface: var(--warning-fill);
            --stroke: var(--warning);
            --stroke-width: 1px;
            margin-bottom: .75rem;
            padding: .75rem;
          }
          .warning h2 { font-size: 1rem; margin-bottom: .25rem; }
          .setup-address:not([hidden]) {
            --corner-size: .625rem;
            --surface: var(--field);
            display: block;
            margin-top: .5rem;
            padding: .375rem .5rem;
            font: .9rem/1.4 ui-monospace, monospace;
            -webkit-user-select: all;
            user-select: all;
          }
          .certificate {
            display: inline-flex;
            align-items: center;
            min-height: max(44px, 2.75rem);
            margin-top: .375rem;
            color: var(--text);
            text-underline-offset: .16em;
          }
          :focus-visible { outline: 2px solid var(--text); outline-offset: 3px; }
          @media (forced-colors: active) {
            .g2:focus-visible { outline: 2px solid Highlight; }
          }
        </style></head>
        <body>
        <main>
          <header class="brand">
            \(icon)
            <div>
              <h1>Pigeon</h1>
              <p class="subtitle">iPhone setup</p>
            </div>
          </header>
          <p class="intro">Connect this iPhone to Pigeon on your Mac.</p>
          \(browserWarning)
          \(download)
          <p class="profile-description">\(profileDescription)</p>
          <section class="card g2" aria-labelledby="finish-heading">
            <h2 id="finish-heading">Finish setup</h2>
            <ol class="steps" role="list">
              \(setupStep(1, title: "Allow the download", details: "When Safari asks, tap <strong>Allow</strong>."))
              \(setupStep(2, title: "Install in Settings", details: """
                Open Settings, tap <strong>Profile Downloaded</strong>, then tap <strong>Install</strong>.
                If it’s missing, find Pigeon under <strong>General › VPN &amp; Device Management</strong>.
                """))
              \(setupStep(3, title: "Trust the certificate", details: """
                Go to <strong>Settings › General › About › Certificate Trust Settings</strong>.
                Turn on <strong>Pigeon Root CA</strong>.
                """))
              \(proxyStep)
            </ol>
          </section>
          <a class="certificate" href="/cert">Download certificate only</a>
        </main>
        </body>
        </html>
        """
    }

    private func setupStep(_ number: Int, title: String, details: String) -> String {
        """
        <li>
          <span class="step-number" aria-hidden="true">\(number)</span>
          <div>
            <h3>\(title)</h3>
            <p>\(details)</p>
          </div>
        </li>
        """
    }
}
