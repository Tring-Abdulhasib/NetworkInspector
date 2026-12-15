# Release notes

## 0.2.0: Pigeon, the Composer and AI agents

This release renames the app to **Pigeon** and adds two features: the **Composer**, a small Postman-like
request builder, and an **MCP server** so AI agents (Cursor, Claude Code, VS Code, Claude Desktop) can use
Pigeon to test apps. It also groups one app's calls as one app, and installs the profile on Apple TVs
without typing on the TV.

### What changed for people using the app

**Renamed to Pigeon, with a new icon.** The build is now `build/Pigeon.app`, and every name people see
says Pigeon: the window, Setup, the device setup page and the profile. The new icon is an ivory carrier pigeon
on slate. Existing setups keep working:
- The bundle ID stays `com.networkinspector.app`, so saved settings, overrides and pins carry over.
- The root certificate already installed on devices keeps its old name, "Network Inspector Root CA", and stays
  trusted. Only a new setup gets "Pigeon Root CA". No device needs the profile again.

**Composer** (sidebar › Tools › Composer)
- Paste a cURL command from Chrome, Safari, Postman or Pigeon itself into the address field or *Paste cURL…*,
  and the method, URL, query parameters, headers and body are filled in.
- Or choose *Open in Composer* on any captured call, from its details or by right-clicking it in the traffic list.
- Edit the method, URL, query parameters (as rows that stay in sync with the URL), headers (each can be switched
  off) and body (*Format JSON*, Content-Type menu).
- *Send* (⌘↩) shows the status, time, size, headers and body, in the same viewer as captured calls.
- Requests go straight to the server, never through Pigeon's proxy, so overrides don't affect them.
- There are tabs (⌘T for a new one), *Duplicate*, and *Copy as cURL*. Tabs are kept between launches.
- To keep it simple, there are no collections, environments or scripts.

**AI agents over MCP** (Setup › AI Agents)
- It's off by default. When turned on, it serves `http://127.0.0.1:9091/mcp` (Streamable HTTP), reachable only
  from this Mac.
- Setup shows a ready-to-copy snippet for each client. For example, in Claude Code:
  `claude mcp add --transport http pigeon http://127.0.0.1:9091/mcp`
- ChatGPT only connects to servers on the internet, so it would need a tunnel to the Mac.
- The tools:

  | Tool | What it does |
  |---|---|
  | `get_status` | Proxy address, stored call count, whether this Mac's apps are routed through Pigeon |
  | `list_devices`, `list_apps` | Who sent traffic, with call counts |
  | `list_calls` | Call summaries, filtered by host, URL, method, status, status class, GraphQL operation, app, device or body text |
  | `get_call` | One call in full: headers, bodies, and a cURL command |
  | `wait_for_call` | Waits (up to 55 s) for the next matching call. The agent calls it, then triggers the action in the app |
  | `send_request` | Sends a request directly, from a cURL string, from fields, or by resending a captured call with changes |
  | `list_overrides`, `create_override`, `set_override_enabled`, `delete_override` | Mock responses: status, headers, body, delay, or a dropped connection |
  | `clear_calls` | Starts a test from an empty list |

- It was tested end to end with a real client (Claude Code): it picked the right tool on the first try
  each time, and bad input gets a clear error that says what to send instead.

**One app shows as one app.** Calls from the same app used to appear as several apps (for example `MyApp`,
`MyApp-tvOS`, `AppleCoreMedia` and an SDK's beacon). Now:
- Name variants are grouped together.
- Helper agents are listed under the app that used them, shown as "MyApp · VLBeacon SDK": media playback, web
  views and SDKs.
- Calls through a tunnel, which carry no User-Agent, are matched to the app too.
- The Apps list has *Merge Into* and *Separate Merged Apps* for any case it gets wrong.

**Apple TV profile without typing on the TV.** Setup › Apple TV lists the Apple TVs paired with this Mac's
Xcode and installs the profile over the network with `xcrun devicectl`. `Scripts/install-tv-profile.sh` does the
same from Terminal. The TV must be awake. It hasn't been tested on a real TV yet.

### Fixes

- **Crash:** an override with a status code outside 100–599 (for example `-1`) crashed the app on the next
  matching call, and again after every restart, because the rule is saved. Such codes are now sent as 500, the
  Overrides editor warns about them, and the MCP tool refuses them.
- A device's OS is no longer misread from an app's User-Agent. `MyApp-tvOS/10.0` used to show the device as
  "tvOS 10.0".

### Notes for contributors

- **Build output:** the app target's `PRODUCT_NAME` is now `Pigeon`, so Xcode builds `Pigeon.app` and the
  executable is `Pigeon`. The project, scheme, target, module folder and bundle ID keep their `NetworkInspector`
  names on purpose: renaming them would lose saved settings and the trust already set up on devices.
- **New files**, all added to `project.pbxproj`:
  - `InspectorCore/`: `ComposedRequest.swift` (cURL parser and request model), `RequestSender.swift`,
    `MCPServer.swift` (JSON-RPC and HTTP transport, no app dependencies), `AppIdentity.swift`,
    `AppAttribution.swift` and `AppleTVInstaller.swift`.
  - `NetworkInspector/`: `ComposerModel.swift`, `MCPTools.swift` (the tools, on top of `AppModel`) and
    `Views/ComposerView.swift`.
- **Changes to existing views:**
  - In `RecordDetailView.swift`, `BodyView` and `KeyValueTable` are no longer `private`, so the Composer
    reuses them for responses. The detail header and the traffic list's right-click menu have a new
    *Open in Composer* item.
  - `ContentView.swift` has the Composer item in the sidebar and an app row with Merge.
  - `SetupView.swift` has the Apple TV and AI Agents sections.
- **Removed:** `HTTPRecord.clientApp` is replaced by `agentIdentity`, and calls carry `tunnelUserAgent`.
- **Icon:** drawn by `Scripts/make-icon.swift`. Run `Scripts/build-icon.sh` after changing it.
- **Tests:** 98, all passing, including new tests for the cURL parser, the MCP protocol, app grouping, the
  Apple TV device list and the status code fix.

### Known limits

- Apple's networking adds `Accept`, `Accept-Encoding` and `Accept-Language` to requests the Composer and
  `send_request` send, and to calls the proxy forwards. The captured request doesn't show them.
- The MCP server doesn't check session IDs. It only accepts connections from this Mac.
- `get_call` returns `Authorization` headers in full, so an agent may repeat a real token in its answer.
- The Composer doesn't read request bodies from files (`-d @file`) or send multipart forms (`-F`). It says so
  when a pasted cURL command uses them.
