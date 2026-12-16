import Foundation
import InspectorCore

/// The tools AI agents get over MCP: read captured calls, wait for new ones, send requests, and mock
/// responses with overrides.
final class InspectorMCPTools: MCPToolProvider, @unchecked Sendable {
    @MainActor weak var model: AppModel?

    @MainActor init(model: AppModel) { self.model = model }

    // MARK: Definitions

    private static let filterProperties: [String: JSONValue] = [
        "host": ["type": "string", "description": "Only calls whose host contains this, e.g. api.example.com"],
        "url_contains": ["type": "string", "description": "Only calls whose full URL contains this"],
        "method": ["type": "string", "description": "HTTP method, e.g. GET or POST"],
        "status": ["type": "integer", "description": "Exact status code, e.g. 404"],
        "status_class": ["type": "string", "enum": ["2xx", "3xx", "4xx", "5xx", "error", "pending"],
                         "description": "A class of status; error means the call failed without a response"],
        "graphql_operation": ["type": "string", "description": "GraphQL operation name"],
        "app": ["type": "string", "description": "App name as shown in the Apps list, e.g. MyApp"],
        "device": ["type": "string", "description": "Device or simulator name, OS or address, e.g. Apple TV or iPhone 16 Pro"],
        "body_contains": ["type": "string", "description": "Only calls whose request or response body contains this text"],
    ]

    let tools: [MCPTool] = [
        MCPTool(name: "get_status",
                description: "Where the proxy listens, how many calls are stored, and mac_system_proxy_on: whether this Mac's own apps are routed through Pigeon. Devices, simulators and tools pointed at the proxy directly (e.g. curl -x) are captured either way.",
                inputSchema: ["type": "object", "properties": [:]], readOnly: true),
        MCPTool(name: "list_devices",
                description: "Devices and simulators that sent traffic, with OS and call counts.",
                inputSchema: ["type": "object", "properties": [:]], readOnly: true),
        MCPTool(name: "list_apps",
                description: "Apps that sent traffic, busiest first, with call counts.",
                inputSchema: ["type": "object", "properties": [:]], readOnly: true),
        MCPTool(name: "list_calls",
                description: "Captured calls, newest first, as summaries (id, method, URL, status, time, app, device). Use get_call for headers and bodies.",
                inputSchema: ["type": "object", "properties": .object(filterProperties.merging([
                    "limit": ["type": "integer", "minimum": 1, "maximum": 500, "description": "Most calls to return (default 50, 1–500)"],
                    "after_id": ["type": "string", "description": "Only calls captured after the call with this id (an error if that call is no longer stored)"],
                ]) { $1 })], readOnly: true),
        MCPTool(name: "export_calls",
                description: "Saves captured calls in a format other tools open: har (Charles, Proxyman, Chrome and Safari dev tools, HTTP Toolkit), charles (Charles JSON session, .chlsj), csv, postman (collection v2.1), curl (one curl command per call) or pigeon (Pigeon session). Takes the same filters as list_calls. Secrets (Authorization, cookies, tokens, passwords) are replaced with \"redacted\" unless redact is false. With path, writes the file there and returns its size; without, returns the file's text, cut at 200000 characters.",
                inputSchema: ["type": "object", "required": ["format"], "properties": .object(filterProperties.merging([
                    "format": ["type": "string", "enum": ["har", "charles", "csv", "postman", "curl", "pigeon"]],
                    "path": ["type": "string", "description": "Absolute path of the file to write, e.g. /Users/me/Desktop/calls.har. Leave out to get the text back."],
                    "overwrite": ["type": "boolean", "description": "Replace a file already at path (default false)"],
                    "limit": ["type": "integer", "minimum": 1, "maximum": 5000, "description": "Only the most recent matching calls (default: all matching)"],
                    "redact": ["type": "boolean", "description": "Hide secrets (default true)"],
                    "include_bodies": ["type": "boolean", "description": "Include request and response bodies (default true)"],
                    "include_mocked": ["type": "boolean", "description": "Include calls answered by overrides (default true)"],
                ]) { $1 })], readOnly: false),
        MCPTool(name: "get_call",
                description: "One captured call in full: request and response headers and bodies (bodies as text, cut at max_body_chars).",
                inputSchema: ["type": "object", "required": ["id"], "properties": [
                    "id": ["type": "string", "description": "The call's id from list_calls"],
                    "max_body_chars": ["type": "integer", "minimum": 100, "description": "Longest body text to return (default 20000, at least 100)"],
                ]], readOnly: true),
        MCPTool(name: "wait_for_call",
                description: "Waits for the next call matching the filters to finish, then returns it in full. Only calls that start after this tool is called count. Call it, then trigger the action in the app. Waits at most 55 seconds, because MCP clients give up after about 60; call it again to keep waiting.",
                inputSchema: ["type": "object", "properties": .object(filterProperties.merging([
                    "timeout_seconds": ["type": "integer", "minimum": 1, "maximum": 55, "description": "How long to wait (default 30, max 55)"],
                ]) { $1 })], readOnly: true),
        MCPTool(name: "send_request",
                description: "Sends an HTTP request straight to the server (not through the proxy) and returns the response. Give either curl, or method and url.",
                inputSchema: ["type": "object", "properties": [
                    "curl": ["type": "string", "description": "A full cURL command"],
                    "method": ["type": "string", "description": "HTTP method (default GET, or POST with a body)"],
                    "url": ["type": "string"],
                    "headers": ["type": "object", "additionalProperties": ["type": ["string", "null"]],
                                "description": "Header names to values; null removes a header (e.g. one copied by from_call_id)"],
                    "body": ["type": "string"],
                    "from_call_id": ["type": "string", "description": "Resend a captured call; method, url, headers and body override its values"],
                    "max_body_chars": ["type": "integer", "minimum": 100, "description": "Longest response body text to return (default 20000, at least 100)"],
                ]], readOnly: false),
        MCPTool(name: "list_overrides",
                description: "Override rules that answer matching calls with a chosen response instead of the server, with what each one sends back.",
                inputSchema: ["type": "object", "properties": [:]], readOnly: true),
        MCPTool(name: "create_override",
                description: "Makes matching calls get this response instead of the server's, to test errors and edge cases in the app. At least one of method, host_contains, path_contains or graphql_operation is needed.",
                inputSchema: ["type": "object", "properties": [
                    "name": ["type": "string", "description": "Shown in Pigeon's Overrides list; made up from the other fields if left out"],
                    "method": ["type": "string"],
                    "host_contains": ["type": "string"],
                    "path_contains": ["type": "string"],
                    "graphql_operation": ["type": "string"],
                    "action": ["type": "string", "enum": ["respond", "fail"], "description": "fail drops the connection like a network error"],
                    "status_code": ["type": "integer", "minimum": 100, "maximum": 599, "description": "Default 200"],
                    "headers": ["type": "object", "additionalProperties": ["type": "string"], "description": "Default Content-Type: application/json"],
                    "body": ["type": "string"],
                    "delay_ms": ["type": "integer", "minimum": 0, "maximum": 60000, "description": "Wait before answering, to test slow networks (0–60000)"],
                ]], readOnly: false),
        MCPTool(name: "set_override_enabled",
                description: "Turns an override on or off.",
                inputSchema: ["type": "object", "required": ["id", "enabled"], "properties": [
                    "id": ["type": "string"], "enabled": ["type": "boolean"],
                ]], readOnly: false),
        MCPTool(name: "delete_override",
                description: "Deletes an override.",
                inputSchema: ["type": "object", "required": ["id"], "properties": ["id": ["type": "string"]]],
                readOnly: false, destructive: true),
        MCPTool(name: "clear_calls",
                description: "Empties the captured calls list, to start a test from a clean slate. The calls can't be brought back.",
                inputSchema: ["type": "object", "properties": [:]], readOnly: false, destructive: true),
    ]

    // MARK: Calls

    func callTool(_ name: String, arguments: JSONValue) async -> MCPToolResult {
        switch name {
        case "send_request": return await sendRequest(arguments)
        case "wait_for_call": return await waitForCall(arguments)
        default: return await MainActor.run { run(name, arguments) }
        }
    }

    @MainActor
    private func run(_ name: String, _ arguments: JSONValue) -> MCPToolResult {
        guard let model else { return .error("The app is closing.") }
        switch name {
        case "get_status":
            return .json([
                "proxy": .string("\(model.proxyHost):\(model.port)"),
                "mac_system_proxy_on": .bool(model.isCapturingMac),
                "recording": .bool(model.isRecording),
                "stored_calls": .number(Double(model.records.count)),
                "device_setup_url": .string(model.profileURL),
            ])
        case "list_devices":
            let entries = model.deviceEntries.map { ($0, "device") } + model.simulatorEntries.map { ($0, "simulator") }
            return .json(.array(entries.map { entry, kind in
                ["name": .string(entry.name), "kind": .string(kind), "detail": JSONValue(entry.detail), "calls": .number(Double(entry.count))]
            }))
        case "list_apps":
            return .json(.array(model.apps.map { app in
                ["name": .string(app.name), "calls": .number(Double(app.count)), "detail": JSONValue(app.detail), "system": .bool(app.isSystem)]
            }))
        case "list_calls":
            if let problem = filterProblem(arguments) { return .error(problem) }
            let limit = min(max(arguments["limit"]?.int ?? 50, 1), 500)
            var records = model.records
            if let after = arguments["after_id"]?.string {
                guard let index = records.firstIndex(where: { $0.id.uuidString == after }) else {
                    return .error("No stored call has the after_id \(after); it may have been cleared. Call list_calls without after_id.")
                }
                records = Array(records[(index + 1)...])
            }
            let found = records.reversed().filter { matches($0, arguments, model: model) }
            return .json([
                "total_matching": .number(Double(found.count)),
                "calls": .array(found.prefix(limit).map { summary($0, model: model) }),
            ])
        case "export_calls":
            return exportCalls(arguments, model: model)
        case "get_call":
            guard let id = arguments["id"]?.string, !id.isEmpty else { return .error("id is required. Use list_calls to find one.") }
            guard let record = model.records.first(where: { $0.id.uuidString == id }) else {
                return .error("No call with that id. Use list_calls to find one.")
            }
            return .json(details(record, model: model, maxBody: arguments["max_body_chars"]?.int ?? 20_000))
        case "list_overrides":
            return .json(.array(model.rules.map(rule)))
        case "create_override":
            var created = OverrideRule(name: "")
            created.method = arguments["method"]?.string?.uppercased() ?? ""
            created.hostContains = arguments["host_contains"]?.string ?? ""
            created.pathContains = arguments["path_contains"]?.string ?? ""
            created.graphQLOperation = arguments["graphql_operation"]?.string ?? ""
            switch arguments["action"]?.string ?? "respond" {
            case "respond": created.action = .respond
            case "fail": created.action = .fail
            case let other: return .error("action must be respond or fail, not \(other).")
            }
            created.statusCode = arguments["status_code"]?.int ?? 200
            guard OverrideRule.statusRange.contains(created.statusCode) else {
                return .error("status_code must be between 100 and 599.")
            }
            if let headers = arguments["headers"]?.objectValue {
                created.headers = headers.compactMap { name, value in value.string.map { HeaderField(name: name, value: $0) } }
            }
            created.body = arguments["body"]?.string ?? ""
            created.delayMilliseconds = arguments["delay_ms"]?.int ?? 0
            guard (0...60_000).contains(created.delayMilliseconds) else { return .error("delay_ms must be between 0 and 60000.") }
            guard created.hasCriteria else {
                return .error("Give at least one of method, host_contains, path_contains or graphql_operation, or the override would match every call.")
            }
            let given = arguments["name"]?.string?.trimmingCharacters(in: .whitespaces) ?? ""
            created.name = given.isEmpty ? defaultName(for: created) : given
            model.rules.append(created)
            return .json(["created": rule(created)])
        case "set_override_enabled":
            guard let id = arguments["id"]?.string, let index = model.rules.firstIndex(where: { $0.id.uuidString == id }) else {
                return .error("No override with that id. Use list_overrides.")
            }
            guard case .bool(let enabled)? = arguments["enabled"] else {
                return .error("enabled is required: true or false.")
            }
            model.rules[index].isEnabled = enabled
            return .json(["updated": rule(model.rules[index])])
        case "delete_override":
            guard let id = arguments["id"]?.string, let rule = model.rules.first(where: { $0.id.uuidString == id }) else {
                return .error("No override with that id. Use list_overrides.")
            }
            model.deleteRule(rule.id)
            return .json(["deleted": .string(id)])
        case "clear_calls":
            let count = model.records.count
            model.clearTraffic()
            return .json(["cleared": .number(Double(count))])
        default:
            return .error("Unknown tool \(name).")
        }
    }

    private func waitForCall(_ arguments: JSONValue) async -> MCPToolResult {
        if let problem = filterProblem(arguments) { return .error(problem) }
        let timeout = Double(min(max(arguments["timeout_seconds"]?.int ?? 30, 1), 55))
        let deadline = Date().addingTimeInterval(timeout)
        // Only calls that start after this moment count.
        let start = Date()
        while Date() < deadline {
            let found: JSONValue? = await MainActor.run {
                guard let model else { return nil }
                return model.records.first { record in
                    record.startedAt >= start && record.state != .pending && matches(record, arguments, model: model)
                }.map { details($0, model: model, maxBody: 20_000) }
            }
            if let found { return .json(found) }
            try? await Task.sleep(for: .milliseconds(300))
        }
        return .error("No matching call finished within \(Int(timeout)) seconds. Call wait_for_call again to keep waiting, check the filters with list_calls, or check that the device's traffic reaches the proxy.")
    }

    private func sendRequest(_ arguments: JSONValue) async -> MCPToolResult {
        var request: ComposedRequest
        if let curl = arguments["curl"]?.string, !curl.isEmpty {
            do { request = try CurlParser.parse(curl).request } catch {
                return .error(error.localizedDescription)
            }
        } else if let id = arguments["from_call_id"]?.string {
            let record: HTTPRecord? = await MainActor.run { model?.records.first { $0.id.uuidString == id } }
            guard let record else { return .error("No call with that id. Use list_calls to find one.") }
            request = ComposedRequest.from(record)
        } else {
            request = ComposedRequest()
        }
        if let url = arguments["url"]?.string { request.url = url }
        if let body = arguments["body"]?.string { request.body = body }
        if let method = arguments["method"]?.string {
            request.method = method.uppercased()
        } else if arguments["curl"] == nil, arguments["from_call_id"] == nil {
            request.method = request.body.isEmpty ? "GET" : "POST"
        }
        if let headers = arguments["headers"]?.objectValue {
            for (name, value) in headers {
                request.headers.removeAll { $0.name.caseInsensitiveCompare(name) == .orderedSame }
                if let value = value.string { request.headers.append(EditableField(name: name, value: value)) }
            }
        }
        guard !request.url.isEmpty else { return .error("Give curl, url or from_call_id.") }
        do {
            let response = try await RequestSender.shared.send(request)
            let maxBody = arguments["max_body_chars"]?.int ?? 20_000
            return .json([
                "status": .number(Double(response.statusCode)),
                "duration_ms": .number(Double(Int(response.duration * 1000))),
                "final_url": JSONValue(response.finalURL?.absoluteString),
                "headers": headerObject(response.headers),
                "body": bodyText(response.body, maxChars: maxBody),
                "body_bytes": .number(Double(response.body.count)),
            ])
        } catch {
            return .error(error.localizedDescription)
        }
    }

    @MainActor
    private func exportCalls(_ arguments: JSONValue, model: AppModel) -> MCPToolResult {
        if let problem = filterProblem(arguments) { return .error(problem) }
        guard let name = arguments["format"]?.string, let format = LogFormat(rawValue: name) else {
            return .error("format must be one of har, charles, csv, postman, curl, pigeon.")
        }
        var found = model.records.filter { matches($0, arguments, model: model) }
        if let limit = arguments["limit"]?.int { found = Array(found.suffix(max(1, limit))) }
        let options = ExportOptions(includeBodies: arguments["include_bodies"]?.bool ?? true,
                                    redactSecrets: arguments["redact"]?.bool ?? true,
                                    includeMocked: arguments["include_mocked"]?.bool ?? true)
        let included = LogExporter.exportable(found, as: format, options: options)
        guard !included.isEmpty else {
            return .error(found.isEmpty ? "No calls match these filters." : "None of the \(found.count) matching calls fit the \(format.title) format (calls still waiting or not decrypted are left out).")
        }
        var deviceNames: [UUID: String] = [:]
        var appNames: [UUID: String] = [:]
        for record in included {
            deviceNames[record.id] = model.deviceLabel(for: DeviceName.group(for: record))
            if let app = model.appLabel(for: record) { appNames[record.id] = app }
        }
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
        do {
            let data = try LogExporter.export(included, as: format, options: options,
                                              context: ExportContext(deviceNames: deviceNames, appNames: appNames, creatorVersion: version))
            if let path = arguments["path"]?.string, !path.isEmpty {
                let expanded = (path as NSString).expandingTildeInPath
                guard expanded.hasPrefix("/") else { return .error("path must be absolute, e.g. /Users/me/Desktop/calls.\(format.fileExtension).") }
                let url = URL(fileURLWithPath: expanded)
                if FileManager.default.fileExists(atPath: url.path), arguments["overwrite"]?.bool != true {
                    return .error("A file is already at \(url.path). Pass overwrite: true to replace it, or choose another path.")
                }
                try data.write(to: url, options: .atomic)
                return .json(["path": .string(url.path), "format": .string(format.rawValue),
                              "calls": .number(Double(included.count)), "bytes": .number(Double(data.count)),
                              "secrets_hidden": .bool(options.redactSecrets)])
            }
            var text = String(decoding: data, as: UTF8.self)
            let cut = text.count > 200_000
            if cut { text = String(text.prefix(200_000)) }
            return .json(["format": .string(format.rawValue), "calls": .number(Double(included.count)), "cut": .bool(cut),
                          "secrets_hidden": .bool(options.redactSecrets), "content": .string(text)])
        } catch {
            return .error("Couldn't export: \(error.localizedDescription)")
        }
    }

    // MARK: Formatting

    @MainActor
    private func matches(_ record: HTTPRecord, _ arguments: JSONValue, model: AppModel) -> Bool {
        func has(_ value: String, _ key: String) -> Bool {
            guard let wanted = arguments[key]?.string, !wanted.isEmpty else { return true }
            return value.localizedCaseInsensitiveContains(wanted)
        }
        guard has(record.host, "host"), has(record.url.absoluteString, "url_contains"),
              has(record.graphQLOperation ?? "", "graphql_operation"),
              has(model.appLabel(for: record) ?? "", "app"),
              has(model.deviceLabel(for: DeviceName.group(for: record)), "device") else { return false }
        if let method = arguments["method"]?.string, !method.isEmpty, record.method.caseInsensitiveCompare(method) != .orderedSame { return false }
        if let status = arguments["status"]?.int, record.statusCode != status { return false }
        if let statusClass = arguments["status_class"]?.string {
            switch statusClass {
            case "pending": if record.state != .pending { return false }
            case "error": if case .failed = record.state {} else { return false }
            default:
                guard let code = record.statusCode, let first = statusClass.first?.wholeNumberValue, code / 100 == first else { return false }
            }
        }
        if let text = arguments["body_contains"]?.string, !text.isEmpty {
            let request = String(decoding: record.requestBody, as: UTF8.self)
            let response = String(decoding: record.responseBody, as: UTF8.self)
            if !request.localizedCaseInsensitiveContains(text), !response.localizedCaseInsensitiveContains(text) { return false }
        }
        return true
    }

    @MainActor
    private func summary(_ record: HTTPRecord, model: AppModel) -> JSONValue {
        [
            "id": .string(record.id.uuidString),
            "time": .string(record.startedAt.formatted(.iso8601)),
            "method": .string(record.method),
            "url": .string(record.url.absoluteString),
            "status": JSONValue(record.statusCode),
            "state": .string(state(record)),
            "duration_ms": JSONValue(record.duration.map { Int($0 * 1000) }),
            "response_bytes": .number(Double(record.responseSize)),
            "graphql_operation": JSONValue(record.graphQLOperation),
            "app": JSONValue(model.appLabel(for: record)),
            "device": .string(model.deviceLabel(for: DeviceName.group(for: record))),
            "override": JSONValue(record.overrideName),
        ]
    }

    @MainActor
    private func details(_ record: HTTPRecord, model: AppModel, maxBody: Int) -> JSONValue {
        guard case .object(var fields) = summary(record, model: model) else { return [:] }
        fields["request_headers"] = headerObject(record.requestHeaders)
        fields["request_body"] = bodyText(record.requestBody, maxChars: maxBody)
        fields["response_headers"] = headerObject(record.responseHeaders)
        fields["response_body"] = bodyText(record.responseBody, maxChars: maxBody)
        fields["curl"] = .string(record.curlCommand)
        return .object(fields)
    }

    private func state(_ record: HTTPRecord) -> String {
        switch record.state {
        case .pending: "pending"
        case .completed: "completed"
        case .failed(let reason): "failed: \(reason)"
        case .tunneled(let reason): "not decrypted: \(reason)"
        }
    }

    private func headerObject(_ headers: [HeaderField]) -> JSONValue {
        var object: [String: JSONValue] = [:]
        for header in headers {
            if let existing = object[header.name]?.string {
                object[header.name] = .string(existing + ", " + header.value)
            } else {
                object[header.name] = .string(header.value)
            }
        }
        return .object(object)
    }

    private func bodyText(_ data: Data, maxChars: Int) -> JSONValue {
        guard !data.isEmpty else { return .string("") }
        guard let text = String(data: data, encoding: .utf8) else { return .string("<\(data.count) bytes of binary data>") }
        let limit = max(maxChars, 100)
        if text.count <= limit { return .string(text) }
        return .string(String(text.prefix(limit)) + "\n…cut at \(limit) of \(text.count) characters")
    }

    private func rule(_ rule: OverrideRule) -> JSONValue {
        [
            "id": .string(rule.id.uuidString),
            "name": .string(rule.name),
            "enabled": .bool(rule.isEnabled),
            "method": .string(rule.method),
            "host_contains": .string(rule.hostContains),
            "path_contains": .string(rule.pathContains),
            "graphql_operation": .string(rule.graphQLOperation),
            "action": .string(rule.action.rawValue),
            "status_code": .number(Double(rule.statusCode)),
            "delay_ms": .number(Double(rule.delayMilliseconds)),
            "response_headers": headerObject(rule.headers),
            "response_body": bodyText(Data(rule.body.utf8), maxChars: 2_000),
        ]
    }

    private func defaultName(for rule: OverrideRule) -> String {
        let target = [rule.method, rule.hostContains + rule.pathContains, rule.graphQLOperation]
            .filter { !$0.isEmpty }.joined(separator: " ")
        let result = rule.action == .fail ? "Fail" : String(rule.statusCode)
        return "\(result) for \(target)"
    }

    private static let statusClasses: Set<String> = ["2xx", "3xx", "4xx", "5xx", "error", "pending"]

    /// A reason the filters can't be used, so a typo is reported instead of quietly matching nothing.
    private func filterProblem(_ arguments: JSONValue) -> String? {
        if let statusClass = arguments["status_class"]?.string, !Self.statusClasses.contains(statusClass) {
            return "status_class must be one of 2xx, 3xx, 4xx, 5xx, error or pending, not \(statusClass)."
        }
        if let status = arguments["status"], status != .null, !(status.int.map(OverrideRule.statusRange.contains) ?? false) {
            return "status must be a status code between 100 and 599."
        }
        if let limit = arguments["limit"], limit != .null, limit.int == nil {
            return "limit must be a number from 1 to 500."
        }
        return nil
    }
}
