import Foundation
import NIOCore
import NIOHTTP1
import NIOPosix
import NIOSSL
import NIOTLS

/// Handles decoded HTTP requests on one client connection: records each call, answers it from an override
/// rule or a local page, or forwards it to the real server.
final class ProxyHTTPHandler: ChannelInboundHandler, RemovableChannelHandler {
    typealias InboundIn = HTTPServerRequestPart
    typealias OutboundOut = HTTPServerResponsePart

    enum Mode {
        /// A normal proxy request with an absolute URL (`GET http://host/path`), or a direct local-page request.
        case plain
        /// Decrypted HTTPS from a `CONNECT host:port` tunnel. Requests carry only the path.
        case decrypted(host: String, port: Int)
        /// Plain HTTP sent through a `CONNECT` tunnel.
        case plainThroughTunnel(host: String, port: Int)
    }

    private static let maxRequestBody = 64 * 1024 * 1024
    private static let excludedResponseHeaders: Set<String> = [
        "connection", "keep-alive", "proxy-connection", "transfer-encoding", "content-encoding", "content-length"
    ]

    private let server: ProxyServer
    private let mode: Mode
    private var head: HTTPRequestHead?
    private var body = Data()
    private var handshakeCompleted = false
    /// The upstream request in flight, cancelled if the client disconnects (or a stream would run forever).
    private var activeTask: URLSessionDataTask?
    /// Set once a WebSocket (or other protocol upgrade) request arrives; the connection becomes a tunnel.
    private var upgrading = false

    init(server: ProxyServer, mode: Mode) {
        self.server = server
        self.mode = mode
    }

    // MARK: - Channel events

    func channelRead(context: ChannelHandlerContext, data: NIOAny) {
        if upgrading { return }
        switch unwrapInboundIn(data) {
        case .head(let head):
            if Self.isUpgrade(head) {
                startUpgrade(context: context, head: head)
                return
            }
            self.head = head
            body = Data()
        case .body(let buffer):
            body.append(contentsOf: buffer.readableBytesView)
            if body.count > Self.maxRequestBody { context.close(promise: nil) }
        case .end:
            guard let head else { return }
            self.head = nil
            handle(context: context, head: head, body: body)
        }
    }

    func channelInactive(context: ChannelHandlerContext) {
        activeTask?.cancel()
        activeTask = nil
        context.fireChannelInactive()
    }

    func userInboundEventTriggered(context: ChannelHandlerContext, event: Any) {
        if case .handshakeCompleted = event as? TLSUserEvent {
            handshakeCompleted = true
            server.tlsHealth.handshakeSucceeded(client: clientAddress(context))
        }
        context.fireUserInboundEventTriggered(event)
    }

    func errorCaught(context: ChannelHandlerContext, error: Error) {
        if case .decrypted(let host, let port) = mode, !handshakeCompleted {
            reportRejectedCertificate(context: context, host: host, port: port, error: error)
        }
        context.close(promise: nil)
    }

    // MARK: - Requests

    private func handle(context: ChannelHandlerContext, head: HTTPRequestHead, body: Data) {
        let keepAlive = head.isKeepAlive

        if head.method == .CONNECT {
            write(context: context, version: head.version, status: 405, headers: [], body: Data("CONNECT must open a new connection".utf8), keepAlive: false)
            return
        }

        let target: URL
        switch resolve(head: head) {
        case .localPage(let path):
            let page = server.localPages.response(for: path, userAgent: head.headers.first(name: "User-Agent"))
            Log.connections.notice("Served \(path, privacy: .public) (\(page.status)) to \(context.channel.remoteAddress?.ipAddress ?? "?", privacy: .public), \(head.headers.first(name: "User-Agent") ?? "no user agent", privacy: .public)")
            write(context: context, version: head.version, status: page.status, headers: page.headers, body: page.body, keepAlive: keepAlive)
            return
        case .invalid:
            write(context: context, version: head.version, status: 400, headers: [], body: Data("Bad request".utf8), keepAlive: false)
            return
        case .remote(let url):
            target = url
        }

        let requestHeaders = head.headers.map { HeaderField(name: $0.name, value: $0.value) }
        let operation = GraphQL.operationName(url: target, body: body)
        var record = HTTPRecord(
            clientAddress: clientAddress(context),
            method: head.method.rawValue,
            url: target,
            requestHeaders: requestHeaders,
            requestBody: body,
            graphQLOperation: operation
        )
        record.localOrigin = server.origin(of: context.channel)
        record.tunnelUserAgent = server.tunnelAgent(of: context.channel)
        server.emit(.started(record))
        let startedAt = Date()

        let loopBoundContext = NIOLoopBound(context, eventLoop: context.eventLoop)
        let loopBoundSelf = NIOLoopBound(self, eventLoop: context.eventLoop)
        let server = self.server
        let isHead = head.method == .HEAD

        if let rule = server.overrides.firstMatch(method: head.method.rawValue, url: target, graphQLOperation: operation) {
            context.eventLoop.scheduleTask(in: .milliseconds(Int64(max(0, rule.delayMilliseconds)))) {
                let context = loopBoundContext.value
                record.overrideName = rule.name
                record.duration = Date().timeIntervalSince(startedAt)
                record.waitDuration = record.duration
                switch rule.action {
                case .fail:
                    record.state = .failed("Connection dropped by override")
                    server.emit(.updated(record))
                    context.close(promise: nil)
                case .respond:
                    let responseBody = Data(rule.body.utf8)
                    record.state = .completed
                    record.statusCode = rule.statusCode
                    record.responseHeaders = rule.headers
                    record.responseBody = responseBody
                    record.responseSize = responseBody.count
                    server.emit(.updated(record))
                    loopBoundSelf.value.write(context: context, version: head.version, status: rule.statusCode,
                                              headers: rule.headers, body: isHead ? Data() : responseBody, keepAlive: keepAlive)
                }
            }
            return
        }

        let exchange = Exchange(record: record, startedAt: startedAt, version: head.version,
                                keepAlive: keepAlive, isHead: isHead)
        let loopBoundExchange = NIOLoopBound(exchange, eventLoop: context.eventLoop)
        let eventLoop = context.eventLoop
        activeTask = server.upstream.send(
            method: head.method.rawValue, url: target, headers: requestHeaders, body: body,
            callbacks: Upstream.Callbacks(
                onResponse: { status, headers in
                    eventLoop.execute {
                        loopBoundSelf.value.streamHead(context: loopBoundContext.value, exchange: loopBoundExchange.value,
                                                       status: status, headers: headers)
                    }
                },
                onData: { data in
                    eventLoop.execute {
                        loopBoundSelf.value.streamBody(context: loopBoundContext.value, exchange: loopBoundExchange.value, data: data)
                    }
                },
                onComplete: { error in
                    eventLoop.execute {
                        loopBoundSelf.value.streamEnd(context: loopBoundContext.value, exchange: loopBoundExchange.value, error: error)
                    }
                }
            )
        )
    }

    // MARK: - Streaming responses

    /// One request/response in flight. Only touched on the connection's event loop.
    private final class Exchange {
        var record: HTTPRecord
        let startedAt: Date
        let version: HTTPVersion
        var keepAlive: Bool
        let isHead: Bool
        var headSent = false
        var ended = false
        var multipartBoundary: String?
        var startedMultipartPart = false

        init(record: HTTPRecord, startedAt: Date, version: HTTPVersion, keepAlive: Bool, isHead: Bool) {
            self.record = record
            self.startedAt = startedAt
            self.version = version
            self.keepAlive = keepAlive
            self.isHead = isHead
        }
    }

    private func streamHead(context: ChannelHandlerContext, exchange: Exchange, status: Int, headers: [HeaderField]) {
        guard !exchange.ended else { return }
        // Informational 1xx responses precede the final head; skipping them avoids sending an
        // early head before URLSession delivers the final status (or ending without a final head).
        guard !(100..<200).contains(status) else { return }
        // URLSession can call didReceive response: more than once on a single task (for example,
        // multipart/x-mixed-replace). Only one response head may be written per HTTP exchange.
        if exchange.headSent {
            if let boundary = exchange.multipartBoundary {
                streamMultipartPartHead(context: context, exchange: exchange, boundary: boundary, headers: headers)
            }
            return
        }

        let boundary = Self.multipartMixedReplaceBoundary(in: headers)
        exchange.record.statusCode = status
        exchange.record.responseHeaders = headers
        exchange.record.waitDuration = Date().timeIntervalSince(exchange.startedAt)
        server.emit(.updated(exchange.record))
        guard context.channel.isActive else { return }

        var httpHeaders = HTTPHeaders()
        var contentLength: String?
        var wasCompressed = false
        for header in headers {
            let name = header.name.lowercased()
            if name == "content-length" { contentLength = header.value }
            if name == "content-encoding", header.value.lowercased() != "identity" { wasCompressed = true }
            guard !Self.excludedResponseHeaders.contains(name) else { continue }
            httpHeaders.add(name: header.name, value: header.value)
        }
        if exchange.isHead {
            // No body follows; keep the advertised length so the client is not left waiting.
            httpHeaders.replaceOrAdd(name: "Content-Length", value: contentLength ?? "0")
        } else if let contentLength, !wasCompressed, boundary == nil {
            // URLSession hands back decompressed bytes, so the server's length only holds if it sent plain bytes.
            httpHeaders.replaceOrAdd(name: "Content-Length", value: contentLength)
        } else if exchange.version.minor == 0 {
            // HTTP/1.0 has no chunked encoding: the end of the body is marked by closing the connection.
            exchange.keepAlive = false
        }
        // Otherwise NIO frames the body with chunked transfer encoding as it streams.
        httpHeaders.replaceOrAdd(name: "Connection", value: exchange.keepAlive ? "keep-alive" : "close")

        let responseHead = HTTPResponseHead(version: exchange.version, status: HTTPResponseStatus(statusCode: OverrideRule.validStatus(status)), headers: httpHeaders)
        context.writeAndFlush(wrapOutboundOut(.head(responseHead)), promise: nil)
        exchange.headSent = true
        exchange.multipartBoundary = boundary
    }

    private func streamMultipartPartHead(context: ChannelHandlerContext, exchange: Exchange, boundary: String, headers: [HeaderField]) {
        guard !exchange.isHead else { return }
        var framing = exchange.startedMultipartPart ? "\r\n--\(boundary)\r\n" : "--\(boundary)\r\n"
        for header in headers where !Self.excludedResponseHeaders.contains(header.name.lowercased()) {
            framing += "\(header.name): \(header.value)\r\n"
        }
        framing += "\r\n"
        exchange.startedMultipartPart = true
        streamBody(context: context, exchange: exchange, data: Data(framing.utf8))
    }

    private func streamBody(context: ChannelHandlerContext, exchange: Exchange, data: Data) {
        guard !exchange.ended else { return }
        recordResponseChunk(data, exchange: exchange)
        guard exchange.headSent, !exchange.isHead, context.channel.isActive else { return }
        var buffer = context.channel.allocator.buffer(capacity: data.count)
        buffer.writeBytes(data)
        context.writeAndFlush(wrapOutboundOut(.body(.byteBuffer(buffer))), promise: nil)
    }

    private func recordResponseChunk(_ data: Data, exchange: Exchange) {
        exchange.record.responseSize += data.count
        let room = server.bodyCaptureLimit - exchange.record.responseBody.count
        if room > 0 { exchange.record.responseBody.append(data.prefix(room)) }
    }

    private func streamEnd(context: ChannelHandlerContext, exchange: Exchange, error: Error?) {
        guard !exchange.ended else { return }
        exchange.ended = true
        activeTask = nil
        exchange.record.duration = Date().timeIntervalSince(exchange.startedAt)

        if let error {
            let cancelled = (error as NSError).code == NSURLErrorCancelled
            exchange.record.state = .failed(cancelled ? "Cancelled: the client closed the connection" : error.localizedDescription)
            server.emit(.updated(exchange.record))
            if exchange.headSent || cancelled {
                // Part of the response already went out: the only honest signal left is closing the connection.
                context.close(promise: nil)
            } else {
                let host = exchange.record.url.host ?? "the server"
                let message = Data("Pigeon could not reach \(host): \(error.localizedDescription)".utf8)
                write(context: context, version: exchange.version, status: 502,
                      headers: [HeaderField(name: "Content-Type", value: "text/plain; charset=utf-8")],
                      body: message, keepAlive: false)
            }
            return
        }

        if let boundary = exchange.multipartBoundary, exchange.startedMultipartPart, !exchange.isHead, context.channel.isActive {
            let closing = Data("\r\n--\(boundary)--\r\n".utf8)
            recordResponseChunk(closing, exchange: exchange)
            var buffer = context.channel.allocator.buffer(capacity: closing.count)
            buffer.writeBytes(closing)
            context.write(wrapOutboundOut(.body(.byteBuffer(buffer))), promise: nil)
        }

        exchange.record.state = .completed
        server.emit(.updated(exchange.record))
        guard context.channel.isActive else { return }
        guard exchange.headSent else {
            // Never leave HTTPServerPipelineHandler waiting in responseEndPending if upstream sent no head.
            context.close(promise: nil)
            return
        }
        let channel = context.channel
        let keepAlive = exchange.keepAlive
        context.writeAndFlush(wrapOutboundOut(.end(nil))).whenComplete { _ in
            if !keepAlive { channel.close(promise: nil) }
        }
    }

    // MARK: - WebSockets and other protocol upgrades

    static func isUpgrade(_ head: HTTPRequestHead) -> Bool {
        guard !head.headers["upgrade"].isEmpty else { return false }
        return head.headers["connection"].contains { value in
            value.split(separator: ",").contains { $0.trimmingCharacters(in: .whitespaces).lowercased() == "upgrade" }
        }
    }

    /// Hands the connection to the real server unchanged. The upgrade request is recorded, but the frames that
    /// follow are not inspected. Turning the request into a URLSession call would break the upgrade.
    private func startUpgrade(context: ChannelHandlerContext, head: HTTPRequestHead) {
        upgrading = true
        guard case .remote(let url) = resolve(head: head), let host = url.host else {
            context.close(promise: nil)
            return
        }
        let useTLS = ["https", "wss"].contains(url.scheme?.lowercased() ?? "")
        let port = url.port ?? (useTLS ? 443 : 80)

        var record = HTTPRecord(clientAddress: clientAddress(context), method: head.method.rawValue, url: url,
                                requestHeaders: head.headers.map { HeaderField(name: $0.name, value: $0.value) },
                                requestBody: Data(), graphQLOperation: nil)
        record.localOrigin = server.origin(of: context.channel)
        record.tunnelUserAgent = server.tunnelAgent(of: context.channel)
        record.state = .tunneled("\(head.headers.first(name: "Upgrade") ?? "Protocol") upgrade: passed through to the server. Messages after the upgrade are not shown.")
        server.emit(.started(record))

        // Rebuild the request line in origin form: the server expects "GET /path", not the proxy's absolute URL.
        var path = url.path.isEmpty ? "/" : url.path
        if let query = url.query { path += "?\(query)" }
        var raw = "\(head.method.rawValue) \(path) HTTP/\(head.version.major).\(head.version.minor)\r\n"
        for header in head.headers where !["proxy-connection", "proxy-authorization"].contains(header.name.lowercased()) {
            raw += "\(header.name): \(header.value)\r\n"
        }
        raw += "\r\n"

        let server = self.server
        let loopBoundContext = NIOLoopBound(context, eventLoop: context.eventLoop)
        let loopBoundSelf = NIOLoopBound(self, eventLoop: context.eventLoop)
        let serverName = CertificateAuthority.ipAddressBytes(host) == nil ? host : nil

        ClientBootstrap(group: context.eventLoop)
            .channelInitializer { channel in
                channel.eventLoop.makeCompletedFuture {
                    if useTLS {
                        let tls = try NIOSSLClientHandler(context: server.clientTLSContext(), serverHostname: serverName)
                        try channel.pipeline.syncOperations.addHandler(tls)
                    }
                }
            }
            .connect(host: host, port: port)
            .whenComplete { result in
                let context = loopBoundContext.value
                let handler = loopBoundSelf.value
                switch result {
                case .success(let peer):
                    do {
                        let (local, remote) = GlueHandler.matchedPair()
                        try peer.pipeline.syncOperations.addHandler(remote)
                        peer.writeAndFlush(peer.allocator.buffer(string: raw), promise: nil)

                        // From here on the client connection carries raw bytes: drop the HTTP handlers.
                        let pipeline = context.pipeline.syncOperations
                        try pipeline.addHandler(local)
                        pipeline.removeHandler(try pipeline.handler(type: HTTPResponseEncoder.self), promise: nil)
                        pipeline.removeHandler(try pipeline.handler(type: HTTPServerPipelineHandler.self), promise: nil)
                        pipeline.removeHandler(try pipeline.handler(type: ByteToMessageHandler<HTTPRequestDecoder>.self), promise: nil)
                        pipeline.removeHandler(context: context, promise: nil)
                    } catch {
                        peer.close(promise: nil)
                        context.close(promise: nil)
                    }
                case .failure(let error):
                    handler.write(context: context, version: head.version, status: 502,
                                  headers: [HeaderField(name: "Content-Type", value: "text/plain; charset=utf-8")],
                                  body: Data("Pigeon could not reach \(host): \(error.localizedDescription)".utf8),
                                  keepAlive: false)
                }
            }
    }

    /// The full URL of a request that arrived through a `CONNECT host:port` tunnel.
    ///
    /// Requests there normally carry only a path (`/ServiceLogin?continue=https://…`). Only a target that
    /// starts with a scheme and has a host is a full URL: checking for "://" anywhere mistook paths with a URL
    /// in their query for full URLs, which left them with no host and failed Google sign-in with "unsupported URL".
    static func tunnelURL(uri: String, host: String, port: Int, decrypted: Bool) -> URL? {
        if !uri.hasPrefix("/"), let absolute = URL(string: uri), absolute.host != nil,
           ["http", "https"].contains(absolute.scheme?.lowercased() ?? "") {
            return absolute
        }
        let scheme = decrypted ? "https" : "http"
        let defaultPort = decrypted ? 443 : 80
        let hostPart = host.contains(":") ? "[\(host)]" : host
        let authority = port == defaultPort ? hostPart : "\(hostPart):\(port)"
        let path = uri.hasPrefix("/") ? uri : "/\(uri)"
        return URL(string: "\(scheme)://\(authority)\(path)")
    }

    private enum Resolution {
        case remote(URL)
        case localPage(String)
        case invalid
    }

    private func resolve(head: HTTPRequestHead) -> Resolution {
        let uri = head.uri
        switch mode {
        case .decrypted(let host, let port), .plainThroughTunnel(let host, let port):
            let isDecrypted: Bool
            if case .decrypted = mode { isDecrypted = true } else { isDecrypted = false }
            return Self.tunnelURL(uri: uri, host: host, port: port, decrypted: isDecrypted).map(Resolution.remote) ?? .invalid
        case .plain:
            if uri.hasPrefix("/") {
                // Not a proxy request: someone opened http://<mac-ip>:<port>/ directly.
                return .localPage(uri)
            }
            guard let url = URL(string: uri), let host = url.host else { return .invalid }
            let port = url.port ?? (url.scheme == "https" ? 443 : 80)
            if server.isSelf(host: host, port: port) {
                var path = url.path.isEmpty ? "/" : url.path
                if let query = url.query { path += "?\(query)" }
                return .localPage(path)
            }
            return .remote(url)
        }
    }

    // MARK: - Responses

    private func write(
        context: ChannelHandlerContext,
        version: HTTPVersion,
        status: Int,
        headers: [HeaderField],
        body: Data,
        keepAlive: Bool,
        isHead: Bool = false
    ) {
        guard context.channel.isActive else { return }
        var httpHeaders = HTTPHeaders()
        var originalLength: String?
        for header in headers {
            let name = header.name.lowercased()
            if name == "content-length" { originalLength = header.value }
            guard !Self.excludedResponseHeaders.contains(name) else { continue }
            httpHeaders.add(name: header.name, value: header.value)
        }
        let bodyless = status == 204 || status == 304 || (100..<200).contains(status)
        if !bodyless {
            httpHeaders.replaceOrAdd(name: "Content-Length", value: isHead ? (originalLength ?? "0") : "\(body.count)")
        }
        httpHeaders.replaceOrAdd(name: "Connection", value: keepAlive ? "keep-alive" : "close")

        let responseHead = HTTPResponseHead(version: version, status: HTTPResponseStatus(statusCode: OverrideRule.validStatus(status)), headers: httpHeaders)
        context.write(wrapOutboundOut(.head(responseHead)), promise: nil)
        if !body.isEmpty, !isHead, !bodyless {
            var buffer = context.channel.allocator.buffer(capacity: body.count)
            buffer.writeBytes(body)
            context.write(wrapOutboundOut(.body(.byteBuffer(buffer))), promise: nil)
        }
        let channel = context.channel
        context.writeAndFlush(wrapOutboundOut(.end(nil))).whenComplete { _ in
            if !keepAlive { channel.close(promise: nil) }
        }
    }

    // MARK: - Helpers

    private static func multipartMixedReplaceBoundary(in headers: [HeaderField]) -> String? {
        guard let contentType = headers.first(where: { $0.name.lowercased() == "content-type" })?.value else {
            return nil
        }
        let parts = contentType.split(separator: ";").map { $0.trimmingCharacters(in: .whitespaces) }
        guard let mediaType = parts.first, mediaType.lowercased() == "multipart/x-mixed-replace" else {
            return nil
        }
        for param in parts.dropFirst() {
            let pair = param.split(separator: "=", maxSplits: 1)
            guard pair.count == 2, pair[0].trimmingCharacters(in: .whitespaces).lowercased() == "boundary" else {
                continue
            }
            var boundary = pair[1].trimmingCharacters(in: .whitespaces)
            if boundary.hasPrefix("\""), boundary.hasSuffix("\""), boundary.count >= 2 {
                boundary = String(boundary.dropFirst().dropLast())
            }
            return boundary.isEmpty ? nil : boundary
        }
        return nil
    }

    private func clientAddress(_ context: ChannelHandlerContext) -> String {
        context.channel.remoteAddress?.ipAddress ?? "unknown"
    }

    private func reportRejectedCertificate(context: ChannelHandlerContext, host: String, port: Int, error: Error) {
        let client = clientAddress(context)
        let verdict = server.tlsHealth.handshakeFailed(client: client, host: host)
        let reason: String
        switch verdict {
        case .clientDoesNotTrustCertificate:
            reason = "This device does not trust the Pigeon certificate yet. Install the profile, then turn on trust in Settings › General › About › Certificate Trust Settings."
        case .clientDoesNotTrustCertificatePassingThrough:
            reason = "This device does not trust the Pigeon certificate. To keep its internet working, its HTTPS traffic is passed through without decryption for a minute, then decryption is tried again. Turn on trust in Settings › General › About › Certificate Trust Settings (on a Mac: Setup › Trust Certificate)."
        case .rejectedOnce:
            reason = "The app rejected the certificate for \(host). If it happens again, \(host) will be passed through without decryption."
        case .pinnedNowPassingThrough:
            reason = "The app rejected the certificate (likely pinning). \(host) is now passed through without decryption."
        }
        let authority = ConnectionRouter.formatAuthority(host: host, port: port)
        guard let url = URL(string: "https://\(authority)") else { return }
        var record = HTTPRecord(clientAddress: client, method: "CONNECT", url: url,
                                requestHeaders: [], requestBody: Data(), graphQLOperation: nil)
        record.localOrigin = server.origin(of: context.channel)
        record.tunnelUserAgent = server.tunnelAgent(of: context.channel)
        record.state = .failed(reason)
        server.emit(.started(record))
    }
}
