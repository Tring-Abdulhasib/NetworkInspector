# Network Inspector

A network inspector for macOS, like Charles or Proxyman, where setup takes as few steps as possible. It
captures HTTP and HTTPS traffic from this Mac, iOS and tvOS simulators, and physical iPhones and Apple TVs,
and it can answer calls with local data. Nothing is added to the apps being inspected.

## Run it

Open `NetworkInspector.xcodeproj` in Xcode and press **Run (`⌘R`)** (or **Test (`⌘U`)**).

Or build an app bundle from the command line:

```bash
Scripts/build-app.sh && open build/NetworkInspector.app
```

Or run the test suite from the command line:

```bash
xcodebuild -project NetworkInspector.xcodeproj -scheme NetworkInspector test
```

The proxy listens on port 9090 on every network interface. Closing the window quits the app.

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
from the Mac on your local network. The Wi-Fi password stays in your Keychain and is never uploaded.

Turning on certificate trust on the device is the one step Apple does not let any tool automate.

## Features

- **Traffic list** grouped by device and by app (from the User-Agent). GraphQL calls show their operation
  name. *Hide noise* removes analytics, ads, images, fonts and video segments.
- **Detail view** with formatted JSON, headers, Copy URL, and Copy cURL.
- **Overrides:** select a call and click *Override Response* to get a rule filled in with the real response,
  ready to edit. Match by method, host, path or GraphQL operation name. Set the status, headers, body and
  delay, or drop the connection. Rules are plain JSON: use Share › Export to keep a set in a repo for the
  team. A banner shows while any override is on.
- **Pinning-aware:** a host that rejects the certificate twice, from a device that otherwise trusts it,
  is passed through undecrypted so the app keeps working. If a device does not trust the certificate yet,
  the traffic list says so instead of failing silently.
- **Safe Mac proxy:** your previous proxy settings are saved before anything changes, and restored when
  you turn capture off, quit, press Ctrl-C, or relaunch after a crash.

## Layout

- `NetworkInspector.xcodeproj`: the macOS Xcode project (`NetworkInspector` app, `InspectorCore` static library, `InspectorCoreTests` test bundle).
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
