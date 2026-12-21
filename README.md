# Pigeon

A network inspector for macOS, like Charles or Proxyman, where setup takes as few steps as possible. It
captures HTTP and HTTPS traffic from this Mac, iOS and tvOS simulators, and physical iPhones and Apple TVs,
and it can answer calls with local data. Nothing is added to the apps being inspected.

See [RELEASE_NOTES.md](RELEASE_NOTES.md) for what changed in each release.

## Run it

Open `NetworkInspector.xcodeproj` in Xcode and press **Run (`⌘R`)** (Debug build). Don't build a DMG for local work.

Or run the test suite from the command line:

```bash
xcodebuild -project NetworkInspector.xcodeproj -scheme NetworkInspector test
```

The proxy listens on port 9090 on every network interface. Closing the window quits the app.

## Releasing

1. Add a `## x.y.z: Title` section to `RELEASE_NOTES.md` and merge everything to `main`.
2. Run `Scripts/release.sh x.y.z` (add `--draft` to review on GitHub first).

It bumps the version, builds the universal DMG (`Scripts/build-dmg.sh`), tags `vx.y.z`, pushes, and creates a
GitHub release with the DMG, its SHA-256 and the notes attached. It prints the release link. Needs `gh auth login` once.

## Connecting devices

| Target | What to do |
|---|---|
| This Mac | Setup › Capture this Mac's traffic. Click Trust Certificate… once (macOS asks for your password). |
| Simulators | Turn on Capture this Mac's traffic. The certificate is installed into every booted simulator automatically. |
| Apple TV | Settings › General › Privacy & Security: highlight Share Apple TV Analytics, press Play/Pause, choose Add Profile, and type the address shown in Setup (`http://<mac-ip>:9090/tv`). Install it, then turn on trust in Settings › General › About › Certificate Trust Settings. |
| iPhone | Scan the QR code in Setup, install the profile, then turn on trust in Settings › General › About › Certificate Trust Settings. |

This replaces the manual process: making a certificate in Keychain Access, building a profile in Apple
Configurator, and hosting it on GitHub. The app creates the certificate on first launch, and builds the
same profile (the certificate, plus your Wi-Fi network with this Mac as its proxy). It serves the profile
from the Mac on your local network. The Wi-Fi password stays on your Mac, in a file only your user can read, and is never uploaded.

Turning on certificate trust on the device is the one step Apple does not let any tool automate.

## Features

- **Light and dark** in the icon's colours: ivory, ash and white. A rail on the left switches between
  Traffic, Composer, Overrides, JWT and Setup (`⌘1`–`⌘5`), and holds the Auto / Light / Dark button.
- **Device cards** for each device: a sparkline, calls, failures, p50 and its top apps (from the User-Agent).
  Devices and apps sit side by side, three of each up front (pinned first, then the busiest) and the rest
  under *More*.
  Pick one to see only its calls, or hide one you don't care about.
- **Traffic list** by time or by host. GraphQL calls show their operation name. *Hide noise* removes
  analytics, ads, images, fonts and video segments.
- **Filter language:** `status:4xx`, `method:POST`, `host:api`, `app:MyApp`, `is:failed`, `time>500`,
  `-host:analytics`, or plain text. The `{ }` button lists every term.
- **Call details:** a one-line summary, a tree view for JSON, headers, query parameters, timing, Copy cURL,
  and Open in Composer.
- **Export and open:** save calls as HAR, a Charles session (`.chlsj`), CSV, a Postman collection, cURL
  commands or a Pigeon session, so Charles, Proxyman, browser dev tools and Postman can read them. Secrets
  are hidden by default. Open (`⌘O`) or drop HAR, `.chlsj` and Pigeon files to read them in Pigeon.
- **Overrides:** select a call and click *Override Response* to get a rule filled in with the real response,
  ready to edit. Match by method, host, path or GraphQL operation name. Set the status, headers, body and
  delay, or drop the connection. Rules are plain JSON: use Share › Export to keep a set in a repo for the
  team. A banner shows while any override is on.
- **Composer:** a small request builder. Paste a cURL command (from Chrome, Safari, Postman or this app),
  or right-click any captured call and choose *Open in Composer*. Edit the method, URL, query parameters,
  headers and body, press *Send* (`⌘↩`), and read the response with the same viewer as captured calls.
  Requests go straight to the server, not through the proxy. Tabs are kept between launches.
- **AI agents (MCP):** Setup › AI Agents turns on a Model Context Protocol server at
  `http://127.0.0.1:9091/mcp`, reachable only from this Mac. Agents such as Cursor, Claude Code, VS Code
  and Claude Desktop can list and read captured calls, wait for the next matching call, send requests, and
  add or remove overrides, export calls to a file, so they can check what an app does over the network without a person reading
  the traffic. Setup shows the snippet for each client. ChatGPT connects only to servers on the internet,
  so it would need a tunnel to this Mac.
- **JWT decoder:** as on jwt.io. Paste a token (a `Bearer ` prefix is fine) to see its header and payload,
  as JSON or as a table of claims with what each means, and whether it has expired. Enter the secret
  (HS256/384/512) or the public key (RS, PS, ES and EdDSA, as PEM, a certificate, a JWK or a JWK Set) to verify
  the signature. Wherever a token shows up in a call (headers, query parameters, the JSON tree, tables and the
  JSON/Raw view) a small **JWT ▸** tag sits before it: click it to open the token in the decoder. Tokens and
  secrets are never saved or sent anywhere.
- **Pinning-aware:** a host that rejects the certificate twice, from a device that otherwise trusts it,
  is passed through undecrypted so the app keeps working. If a device does not trust the certificate yet,
  the traffic list says so instead of failing silently.
- **Safe Mac proxy:** your previous proxy settings are saved before anything changes, and restored when
  you turn capture off, quit, press Ctrl-C, or relaunch after a crash.

## Layout

The project, target and folders keep their original `NetworkInspector` names, and the bundle ID stays
`com.networkinspector.app`, so saved settings and the certificate already trusted on devices keep working.

- `NetworkInspector.xcodeproj`: the macOS Xcode project (`NetworkInspector` target, which builds `Pigeon.app`, `InspectorCore` static library, `InspectorCoreTests` test bundle).
- `InspectorCore`: the proxy (SwiftNIO), certificate authority (swift-certificates), profile builder,
  override rules, simulator setup and Mac proxy control. It has no UI.
- `NetworkInspector`: the SwiftUI app, Asset Catalog, `Info.plist`, and entitlements.
- `InspectorCoreTests`: unit tests, plus integration tests that run the real proxy offline.

## Known limits (v0.1)

- HTTP/1.1 only between devices and the proxy. Clients fall back to it automatically.
- Response bodies are buffered before being forwarded, so very large downloads use memory. Only the first
  10 MB of each body is kept for display.
- WebSockets and HTTP/3 (QUIC) are not intercepted.
- Hosts that pin their certificate can't be decrypted. They are passed through instead.
- No breakpoints (pausing a call to edit it) yet.
