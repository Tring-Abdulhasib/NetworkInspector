import Foundation
import NIOCore
import NIOHTTP1
import NIOPosix

// MARK: - JSON

/// A JSON value that is `Sendable`, for MCP messages and tool arguments.
public enum JSONValue: Equatable, Sendable, ExpressibleByStringLiteral, ExpressibleByIntegerLiteral,
    ExpressibleByBooleanLiteral, ExpressibleByArrayLiteral, ExpressibleByDictionaryLiteral, ExpressibleByNilLiteral {
    case null
    case bool(Bool)
    case number(Double)
    case string(String)
    case array([JSONValue])
    case object([String: JSONValue])

    public init(stringLiteral value: String) { self = .string(value) }
    public init(integerLiteral value: Int) { self = .number(Double(value)) }
    public init(booleanLiteral value: Bool) { self = .bool(value) }
    public init(arrayLiteral elements: JSONValue...) { self = .array(elements) }
    public init(dictionaryLiteral elements: (String, JSONValue)...) {
        self = .object(Dictionary(elements, uniquingKeysWith: { $1 }))
    }
    public init(nilLiteral: ()) { self = .null }

    public init(_ value: String?) { self = value.map(JSONValue.string) ?? .null }
    public init(_ value: Int?) { self = value.map { .number(Double($0)) } ?? .null }

    /// From `JSONSerialization` output.
    public init(any: Any?) {
        switch any {
        case nil, is NSNull: self = .null
        case let number as NSNumber where CFGetTypeID(number) == CFBooleanGetTypeID(): self = .bool(number.boolValue)
        case let number as NSNumber: self = .number(number.doubleValue)
        case let string as String: self = .string(string)
        case let array as [Any]: self = .array(array.map { JSONValue(any: $0) })
        case let object as [String: Any]: self = .object(object.mapValues { JSONValue(any: $0) })
        default: self = .string("\(any!)")
        }
    }

    public static func parse(_ data: Data) -> JSONValue? {
        guard let object = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]) else { return nil }
        return JSONValue(any: object)
    }

    public var anyValue: Any {
        switch self {
        case .null: NSNull()
        case .bool(let value): value
        case .number(let value): value.rounded() == value && abs(value) < 9e15 ? Int(value) as Any : value
        case .string(let value): value
        case .array(let values): values.map(\.anyValue)
        case .object(let values): values.mapValues(\.anyValue)
        }
    }

    public func encoded(pretty: Bool = false) -> Data {
        var options: JSONSerialization.WritingOptions = [.fragmentsAllowed, .withoutEscapingSlashes]
        if pretty { options.formUnion([.prettyPrinted, .sortedKeys]) }
        return (try? JSONSerialization.data(withJSONObject: anyValue, options: options)) ?? Data("null".utf8)
    }

    public subscript(key: String) -> JSONValue? {
        if case .object(let values) = self { return values[key] }
        return nil
    }

    public var string: String? {
        switch self {
        case .string(let value): value
        case .number(let value): value.rounded() == value ? String(Int(value)) : String(value)
        case .bool(let value): String(value)
        default: nil
        }
    }

    public var int: Int? {
        switch self {
        case .number(let value): Int(value)
        case .string(let value): Int(value)
        default: nil
        }
    }

    public var bool: Bool? {
        switch self {
        case .bool(let value): value
        case .string(let value): ["true", "1", "yes"].contains(value.lowercased())
        case .number(let value): value != 0
        default: nil
        }
    }

    public var objectValue: [String: JSONValue]? {
        if case .object(let values) = self { return values }
        return nil
    }
}

// MARK: - Tools

public struct MCPTool: Sendable {
    public var name: String
    public var description: String
    /// A JSON Schema object describing the arguments.
    public var inputSchema: JSONValue
    /// True for tools that only read, so clients can run them without asking.
    public var readOnly: Bool
    /// True for tools that delete something, so clients can ask before running them.
    public var destructive: Bool

    public init(name: String, description: String, inputSchema: JSONValue, readOnly: Bool, destructive: Bool = false) {
        self.name = name
        self.description = description
        self.inputSchema = inputSchema
        self.readOnly = readOnly
        self.destructive = destructive
    }
}

public struct MCPToolResult: Sendable {
    public var content: JSONValue
    public var isError: Bool

    /// A result the agent reads as JSON text.
    public static func json(_ value: JSONValue) -> MCPToolResult {
        MCPToolResult(content: value, isError: false)
    }

    public static func error(_ message: String) -> MCPToolResult {
        MCPToolResult(content: .string(message), isError: true)
    }

    public init(content: JSONValue, isError: Bool) {
        self.content = content
        self.isError = isError
    }
}

public protocol MCPToolProvider: Sendable {
    var tools: [MCPTool] { get }
    func callTool(_ name: String, arguments: JSONValue) async -> MCPToolResult
}

// MARK: - Protocol

/// The Model Context Protocol's JSON-RPC methods: initialize, ping, tools/list and tools/call.
public struct MCPProtocol: Sendable {
    public static let supportedVersions = ["2025-06-18", "2025-03-26", "2024-11-05"]

    public var name = "pigeon"
    public var title = "Pigeon"
    public var version = "0.1.0"
    public var instructions = """
        Pigeon is a proxy on the user's Mac that captures HTTP(S) traffic from this Mac, iOS and \
        tvOS simulators, and iPhones and Apple TVs on the same Wi-Fi. Use list_calls and get_call to see what \
        an app sent and received, wait_for_call after triggering an action in the app, send_request to call an \
        API directly, and create_override to make the app receive a chosen response (errors, empty lists, edge \
        cases). Remove overrides you created when you are done.
        """

    public init() {}

    /// Handles one HTTP body. Returns nil when the body held only notifications (answer 202 Accepted).
    public func handle(_ data: Data, provider: MCPToolProvider) async -> Data? {
        guard let message = JSONValue.parse(data) else {
            return Self.error(id: .null, code: -32700, message: "Parse error").encoded()
        }
        if case .array(let batch) = message {
            var responses: [JSONValue] = []
            for item in batch {
                if let response = await respond(to: item, provider: provider) { responses.append(response) }
            }
            return responses.isEmpty ? nil : JSONValue.array(responses).encoded()
        }
        return await respond(to: message, provider: provider)?.encoded()
    }

    func respond(to message: JSONValue, provider: MCPToolProvider) async -> JSONValue? {
        guard case .object(let fields) = message, let method = fields["method"]?.string else {
            return Self.error(id: message["id"] ?? .null, code: -32600, message: "Invalid request")
        }
        // Notifications (no id) get no answer.
        guard let id = fields["id"], id != .null else { return nil }
        let params = fields["params"] ?? [:]

        switch method {
        case "initialize":
            let requested = params["protocolVersion"]?.string ?? Self.supportedVersions[0]
            let negotiated = Self.supportedVersions.contains(requested) ? requested : Self.supportedVersions[0]
            return Self.result(id: id, [
                "protocolVersion": .string(negotiated),
                "capabilities": ["tools": ["listChanged": false]],
                "serverInfo": ["name": .string(name), "title": .string(title), "version": .string(version)],
                "instructions": .string(instructions),
            ])
        case "ping":
            return Self.result(id: id, [:])
        case "tools/list":
            let tools: [JSONValue] = provider.tools.map { tool in
                [
                    "name": .string(tool.name),
                    "description": .string(tool.description),
                    "inputSchema": tool.inputSchema,
                    "annotations": [
                        "readOnlyHint": .bool(tool.readOnly),
                        "destructiveHint": .bool(tool.destructive),
                        "openWorldHint": .bool(tool.name == "send_request"),
                    ],
                ]
            }
            return Self.result(id: id, ["tools": .array(tools)])
        case "tools/call":
            guard let name = params["name"]?.string else {
                return Self.error(id: id, code: -32602, message: "tools/call needs a tool name")
            }
            guard provider.tools.contains(where: { $0.name == name }) else {
                return Self.error(id: id, code: -32602, message: "Unknown tool: \(name)")
            }
            let outcome = await provider.callTool(name, arguments: params["arguments"] ?? [:])
            let text: String
            if case .string(let message) = outcome.content {
                text = message
            } else {
                text = String(decoding: outcome.content.encoded(pretty: true), as: UTF8.self)
            }
            return Self.result(id: id, [
                "content": [["type": "text", "text": .string(text)]],
                "isError": .bool(outcome.isError),
            ])
        default:
            return Self.error(id: id, code: -32601, message: "Method not found: \(method)")
        }
    }

    static func result(id: JSONValue, _ result: JSONValue) -> JSONValue {
        ["jsonrpc": "2.0", "id": id, "result": result]
    }

    static func error(id: JSONValue, code: Int, message: String) -> JSONValue {
        ["jsonrpc": "2.0", "id": id, "error": ["code": .number(Double(code)), "message": .string(message)]]
    }

    /// Browsers send an Origin; a page on another site must not reach the server (DNS rebinding).
    public static func isAllowedOrigin(_ origin: String?) -> Bool {
        guard let origin, !origin.isEmpty, origin != "null" else { return true }
        guard let host = URL(string: origin)?.host?.lowercased() else { return false }
        return host == "localhost" || host == "127.0.0.1" || host == "::1" || host == "[::1]"
    }
}

// MARK: - HTTP server

/// Serves MCP over Streamable HTTP at `http://127.0.0.1:<port>/mcp`, for this Mac only.
public final class MCPServer: @unchecked Sendable {
    private let group = MultiThreadedEventLoopGroup(numberOfThreads: 1)
    private let lock = NSLock()
    private var channel: Channel?
    private let provider: MCPToolProvider
    private let mcp = MCPProtocol()

    public init(provider: MCPToolProvider) {
        self.provider = provider
    }

    public var isRunning: Bool {
        lock.lock(); defer { lock.unlock() }
        return channel != nil
    }

    public func start(port: Int) throws {
        stop()
        let provider = self.provider
        let mcp = self.mcp
        let bootstrap = ServerBootstrap(group: group)
            .serverChannelOption(ChannelOptions.backlog, value: 64)
            .serverChannelOption(ChannelOptions.socketOption(.so_reuseaddr), value: 1)
            .childChannelInitializer { channel in
                channel.pipeline.configureHTTPServerPipeline(withErrorHandling: true).flatMap {
                    channel.pipeline.addHandler(MCPHTTPHandler(mcp: mcp, provider: provider))
                }
            }
        // Loopback only: agents on this Mac can connect, nothing else on the network can.
        let bound = try bootstrap.bind(host: "127.0.0.1", port: port).wait()
        lock.lock(); channel = bound; lock.unlock()
    }

    public func stop() {
        lock.lock()
        let current = channel
        channel = nil
        lock.unlock()
        try? current?.close().wait()
    }
}

private final class MCPHTTPHandler: ChannelInboundHandler, @unchecked Sendable {
    typealias InboundIn = HTTPServerRequestPart
    typealias OutboundOut = HTTPServerResponsePart

    private let mcp: MCPProtocol
    private let provider: MCPToolProvider
    private var head: HTTPRequestHead?
    private var body = Data()
    private static let maxBody = 8 * 1024 * 1024

    init(mcp: MCPProtocol, provider: MCPToolProvider) {
        self.mcp = mcp
        self.provider = provider
    }

    func channelRead(context: ChannelHandlerContext, data: NIOAny) {
        switch unwrapInboundIn(data) {
        case .head(let requestHead):
            head = requestHead
            body = Data()
        case .body(var buffer):
            if body.count < Self.maxBody, let bytes = buffer.readBytes(length: buffer.readableBytes) { body.append(contentsOf: bytes) }
        case .end:
            guard let head else { return }
            self.head = nil
            route(head: head, body: body, context: context)
        }
    }

    private func route(head: HTTPRequestHead, body: Data, context: ChannelHandlerContext) {
        let path = head.uri.split(separator: "?").first.map(String.init) ?? "/"
        let keepAlive = head.isKeepAlive
        guard MCPProtocol.isAllowedOrigin(head.headers.first(name: "Origin")) else {
            return write(context: context, status: .forbidden, body: Data("Origin not allowed".utf8), keepAlive: keepAlive)
        }
        guard path == "/mcp" || path == "/mcp/" else {
            let text = "Pigeon MCP server. Connect your agent to http://127.0.0.1:\(context.channel.localAddress?.port ?? 0)/mcp\n"
            return write(context: context, status: .ok, body: Data(text.utf8), contentType: "text/plain; charset=utf-8", keepAlive: keepAlive)
        }
        switch head.method {
        case .POST:
            let channel = context.channel
            let isInitialize = String(decoding: body.prefix(4096), as: UTF8.self).contains("\"initialize\"")
            let mcp = self.mcp
            let provider = self.provider
            Task {
                let response = await mcp.handle(body, provider: provider)
                channel.eventLoop.execute {
                    var extra = HTTPHeaders()
                    if isInitialize { extra.add(name: "Mcp-Session-Id", value: UUID().uuidString) }
                    if let response {
                        Self.write(channel: channel, status: .ok, body: response, contentType: "application/json",
                                   extraHeaders: extra, keepAlive: keepAlive)
                    } else {
                        Self.write(channel: channel, status: .accepted, body: Data(), contentType: nil,
                                   extraHeaders: extra, keepAlive: keepAlive)
                    }
                }
            }
        case .GET:
            // No server-initiated stream: every answer comes back on its POST.
            var headers = HTTPHeaders()
            headers.add(name: "Allow", value: "POST, DELETE")
            write(context: context, status: .methodNotAllowed, body: Data(), extraHeaders: headers, keepAlive: keepAlive)
        case .DELETE:
            write(context: context, status: .ok, body: Data(), keepAlive: keepAlive)
        case .OPTIONS:
            write(context: context, status: .noContent, body: Data(), keepAlive: keepAlive)
        default:
            write(context: context, status: .methodNotAllowed, body: Data(), keepAlive: keepAlive)
        }
    }

    private func write(context: ChannelHandlerContext, status: HTTPResponseStatus, body: Data,
                       contentType: String? = nil, extraHeaders: HTTPHeaders = HTTPHeaders(), keepAlive: Bool) {
        Self.write(channel: context.channel, status: status, body: body, contentType: contentType,
                   extraHeaders: extraHeaders, keepAlive: keepAlive)
    }

    private static func write(channel: Channel, status: HTTPResponseStatus, body: Data, contentType: String?,
                              extraHeaders: HTTPHeaders, keepAlive: Bool) {
        var headers = extraHeaders
        if let contentType { headers.add(name: "Content-Type", value: contentType) }
        headers.add(name: "Content-Length", value: String(body.count))
        headers.add(name: "Connection", value: keepAlive ? "keep-alive" : "close")
        var buffer = channel.allocator.buffer(capacity: body.count)
        buffer.writeBytes(body)
        channel.write(HTTPServerResponsePart.head(HTTPResponseHead(version: .http1_1, status: status, headers: headers)), promise: nil)
        if !body.isEmpty { channel.write(HTTPServerResponsePart.body(.byteBuffer(buffer)), promise: nil) }
        let done = channel.writeAndFlush(HTTPServerResponsePart.end(nil))
        if !keepAlive { done.whenComplete { _ in channel.close(promise: nil) } }
    }
}
