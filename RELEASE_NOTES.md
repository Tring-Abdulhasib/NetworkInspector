# Release notes

## 0.4.1: Sign-ins keep working while this Mac is captured

### What changed for people using the app

- **No more surprise logouts.** When a server set several cookies at once, Pigeon passed them on as one
  header, so the browser kept only the first. ChatGPT lost its session and signed out, Slack kept failing to
  refresh its session and logged out, and OAuth sign-ins could not finish. Every cookie now reaches the app
  on its own, as the server sent it. The Composer shows each cookie on its own line too.
- **Google sign-in works.** Pages whose address carries another URL in it, such as Google's
  `ServiceLogin?continue=https://…`, failed with "Pigeon could not reach the server: unsupported URL".
  They now load normally.

## 0.4.0: Custom detail layouts, JWT decoder and in-place overrides

### What changed for people using the app

- **Custom layouts for call details.** Arrange the parts of a call's details (Response, Request, Query
  parameters, Headers, Timing, Summary) inline, drag the split between two columns, and merge the request's
  body, headers and query parameters into one tabbed panel.
- **JWT decoder.** A new screen decodes tokens, and calls that carry a token get a Decode tag.
- **Live token expiry.** Bearer tokens in a call's headers show how long they have left.
- **Overrides in place.** Edit and toggle an override from a call's details, and see overrides in the call list.
- **Traffic by URL path.** Calls can be grouped into folders by path, with animated expand and collapse.
- **Liquid Glass.** Traffic controls, pickers and filter toggles use the new look, with a live Apple TV
  profile state in Setup.
- **HTTPS pass-through.** This Mac's HTTPS passes through untouched when capture is off, and Pigeon warns
  before you quit while capture is on.
- **Fixes.** An editor crash when editing an override in place, picker compatibility, sidebar badges, and
  gaps between side-by-side detail cards.

## 0.3.0: New layout, filters and export

This release gives Pigeon a new layout and a light and dark theme in the icon's colours: ivory, ash and white. It adds a filter
language, a tree view for JSON, and export to formats that Charles, Proxyman, browser dev tools and Postman
can open. All the features from 0.2.0 are still there.

### What changed for people using the app

**New layout.**
- A rail on the left holds the four screens: Traffic, Composer, Overrides and Setup (⌘1 to ⌘4). It shows
  badges, a green dot on Traffic while recording, the proxy status, and "Mac on" while this Mac is captured.
- The appearance button at the bottom of the rail switches between Auto, Light and Dark (right-click to pick
  one). Light mode is white with ivory panels and ash text; dark mode is ash with ivory text. Auto follows
  the Mac.
- **Device cards** sit above the calls. Each card shows a 15-minute sparkline, calls, failures, p50 and the
  top apps. Its ⋯ menu offers Pin, Show only this device, Merge apps, Export, and Hide this device. The cards
  shrink to a row of chips when you pick a device, press *Collapse cards*, or scroll down the list.
- **Devices and Apps** sit side by side under the header. Each shows *All* and three more up front: pinned
  ones first, then the busiest, and always the one you picked. The rest are in its *N more* menu, which also
  shows hidden devices. Right-click an app to pin or merge it; the Apps section lists the chosen device's apps.
- The call list has two views: **By time**, with pinned endpoints at the top, and **By host**, with a health
  bar for each host. The *Pinned only* and *Hide noise* chips are next to them.
- The calls are on the left and the chosen call's details on the right. Drag the line between them to resize
  the list; it remembers the width, and a double-click resets it. Arrow keys move through the calls, Return
  or a double-click opens one in the Composer. The details have:
  - a bar to jump to the Response, Request, Query parameters, Headers and Timing, and a *Side by side*
    button that puts these parts in two columns.
  - the status, a title and a sentence about what happened, with the actions right under them: Open in
    Composer, Override response, Copy cURL, Pin endpoint and More.
  - each part in its own panel. Bodies have the format switch, a *Filter fields* box for the Tree and Table
    views, and *Copy ▾* in the panel's title bar.
  - a **Tree** view for JSON, which folds and copies a value, a path or a key.
  - timing bars that split waiting for the server from receiving the body.
  - four facts at the bottom: duration, size, override, and the same endpoint today.
- The Composer, Overrides and Setup follow the same style. Composer shows the request beside the response.
  Overrides edits a rule in three panels: Rule, Match and Respond with. Setup has its own sidebar: Proxy, This Mac,
  Simulators, iPhone & Apple TV, Apple TV install, Decryption and AI agents, each with its state. It shows one
  section at a time and remembers the last one.

**Apple TV install shows each TV's real state.** Pigeon asks every awake TV which profiles it has, every 30
seconds while the page is open, and each row shows only the buttons that fit:
- *Not installed*: Install Profile.
- *Installed* (this Mac's current profile): Remove.
- *Old address* (this Mac's profile, made for another proxy address or Wi-Fi network): Update and Remove.
- *Another Mac's profile* (Pigeon on a teammate's Mac): Replace and Remove.
- *Waiting* (sent, not yet selected in the TV's Settings): Send Again. It turns to Installed once confirmed.
- *Asleep*: no buttons, with what the TV last reported.

The button under the list installs only on awake TVs that need the profile. Remove can also take the profile
off a TV, checking the TV afterwards because removing its Wi-Fi network can cut devicectl's connection.

**No password prompt at every launch.** Pigeon kept the Wi-Fi password in the Keychain, and because
it's signed ad hoc, macOS treated each build and each new version as a different app and asked for your
password to let it read the item. The password now lives in `wifi-passwords.json` in Pigeon's Application
Support folder, readable only by your user, next to the certificate's private key. The first launch of this
version reads the old Keychain item once (one last prompt; click Always Allow) and doesn't ask again.

**Filter language.** Type in the filter bar (⌘F):
`status:4xx`, `status:>=400`, `method:POST`, `host:api`, `path:/v1`, `app:MyApp`, `is:failed`,
`is:mocked`, `is:pending`, `is:slow`, `time>500`, `time<2s`. Put `-` in front of a term to exclude it, and
quotes around a phrase. Anything else is searched as plain text. The `{ }` button lists every term, and
the bar points out a term it doesn't understand.

**Export** (⇧⌘E, or *Export…* in the header, on a device card or in a call's menu)

| Format | File | Opens in |
|---|---|---|
| HAR | `.har` | Charles, Proxyman, Chrome, Safari and Firefox dev tools |
| Charles session | `.chlsj` | Charles; Proxyman can open it too |
| CSV summary | `.csv` | Numbers, Excel, Google Sheets |
| Postman collection | `.postman_collection.json` | Postman, Insomnia, Bruno |
| cURL commands | `.sh` | Terminal |
| Pigeon session | `.pigeon` | Another Pigeon, with devices and apps kept |

- You choose the calls: the ones shown now, all of them, the selected call, one device or one host.
- *Hide secrets* is on by default. It replaces `Authorization`, cookies, API keys and token-like query,
  form and JSON values with "redacted", so the file is safe to share.
- Calls still waiting or not decrypted are left out of HAR and Charles files. The dialog tells you how many.

**Open** (⌘O, or drop a file on the window) opens HAR, Charles `.chlsj` and Pigeon files. The calls appear
under the file's name in the device cards. Charles's binary `.chls` files can't be read; Pigeon says how to
export them from Charles as HAR or JSON instead.

**AI agents:** a new MCP tool, `export_calls`, takes the same filters as `list_calls` and writes any of the
formats above. It only overwrites an existing file when asked. Without a path it returns the content. The
server now has 13 tools.

### Fixes

- **Apple TV profile install:** `devicectl` refused the unsigned profile with "Profile validation failed".
  The profile is now signed with Pigeon's root certificate, in the app and in `Scripts/install-tv-profile.sh`.
  The app reports "Sent" and tells you to select the Pigeon profile in the TV's Settings, since tvOS still
  asks for that one confirmation. The reason for a failure is now shown in full.

### Notes for contributors

- **New files**, all added to `project.pbxproj`:
  - `InspectorCore/`: `TrafficQuery.swift` (the filter language), `LogExport.swift`, `LogImport.swift`
    and `Redactor.swift`.
  - `NetworkInspector/`: `Theme.swift` (colours, panels, segmented controls, chips, sparklines, formatting),
    `AppModel+Insights.swift` (device summaries, endpoint stats, export and open) and `Views/ExportSheet.swift`.
  - `Assets.xcassets/AccentColor.colorset`.
- **Model:** `HTTPRecord.waitDuration` is new: the time until the response head came back. `BodyDisplay.tree`
  and `BodyContent.jsonTree` are new.
- **Rewritten views:** `ContentView` (rail instead of sidebar), `TrafficView` (the call list
  is now SwiftUI rows instead of a `Table`), the top of `RecordDetailView`, and the layout of `ComposerView`,
  `OverridesView` and `SetupView` (panels instead of grouped forms; Setup has a sidebar of sections). The window uses `.hiddenTitleBar`.
- **Colours:** `Theme` and `JSONCodeTheme` take ivory `#F2EDE0`, ash `#4D5969`, deep ash `#2B3340` and
  white from the icon. `AppModel.DetailLayout` now means one or two columns of a call's parts.
- **Removed:** `SidebarItem`, `sidebarSelection` and `StatusBadge`.
- **Tests:** 120, all passing, including new tests for export, redaction, import, the filter language and
  the JSON tree.

### Known limits

- Imported HAR and Charles files have no device or app details, so their calls are grouped under the file.
- Exports leave out the `Accept` headers that Apple's networking adds, since the captured calls don't have them.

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
