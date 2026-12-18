import Foundation
import NIOCore
import NIOHTTP1
import NIOPosix
import NIOSSL
import os

/// The first handler on every client connection. Reads just enough to decide what the connection is,
/// installs the right pipeline, and removes itself:
///
/// - `CONNECT host:port` followed by a TLS handshake → decrypt (or tunnel if the host is passed through).
/// - `CONNECT` followed by anything else → plain tunnel.
/// - Any other request → plain HTTP proxying, or a local page such as the device profile.
final class ConnectionRouter: ChannelInboundHandler, RemovableChannelHandler {
    typealias InboundIn = ByteBuffer
    typealias InboundOut = ByteBuffer

    private enum State {
        case readingPreamble
        case awaitingFirstTunnelBytes(host: String, port: Int)
        case connectingTunnel
        case done
    }

    private static let maxPreambleBytes = 64 * 1024
    private static let headerTerminator: [UInt8] = Array("\r\n\r\n".utf8)

    private let server: ProxyServer
    private var state: State = .readingPreamble
    private var buffered: ByteBuffer?

    init(server: ProxyServer) {
        self.server = server
    }

    /// Every connection from another device is logged, so "the device can't reach the Mac" can be told apart
    /// from "the device reached the Mac and something failed". Watch with:
    /// `log stream --predicate 'subsystem == "com.networkinspector.app"'`
    func channelActive(context: ChannelHandlerContext) {
        server.registerOrigin(of: context.channel)
        if let ip = context.channel.remoteAddress?.ipAddress, !ip.hasPrefix("127."), ip != "::1" {
            Log.connections.notice("Connection from \(ip, privacy: .public)")
        }
        context.fireChannelActive()
    }

    func channelRead(context: ChannelHandlerContext, data: NIOAny) {
        var incoming = unwrapInboundIn(data)
        if buffered == nil {
            buffered = incoming
        } else {
            buffered!.writeBuffer(&incoming)
        }
        process(context: context)
    }

    func errorCaught(context: ChannelHandlerContext, error: Error) {
        context.close(promise: nil)
    }

    private func process(context: ChannelHandlerContext) {
        switch state {
        case .readingPreamble:
            readPreamble(context: context)
        case .awaitingFirstTunnelBytes(let host, let port):
            guard let buffer = buffered, buffer.readableBytes > 0,
                  let firstByte = buffer.getInteger(at: buffer.readerIndex, as: UInt8.self) else { return }
            let isTLSHandshake = firstByte == 0x16
            let client = context.channel.remoteAddress?.ipAddress
            if isTLSHandshake, server.passesThroughThisMac(context.channel) {
                startTunnel(context: context, host: host, port: port,
                            reason: "Passed through without decryption: Capture this Mac is off. Turn it on in Setup to decrypt this Mac's calls.")
            } else if isTLSHandshake, !server.tlsHealth.shouldPassThrough(host: host, client: client) {
                install(context: context, mode: .decrypted(host: host, port: port))
            } else if !isTLSHandshake, Self.looksLikeHTTP(buffer) {
                install(context: context, mode: .plainThroughTunnel(host: host, port: port))
            } else {
                startTunnel(context: context, host: host, port: port, reason: isTLSHandshake
                    ? "Passed through without decryption (pinned or excluded host, or the device does not trust the certificate yet)"
                    : "Passed through: not HTTP")
            }
        case .connectingTunnel, .done:
            break
        }
    }

    private func readPreamble(context: ChannelHandlerContext) {
        guard var buffer = buffered else { return }
        let bytes = buffer.readableBytesView
        guard let terminator = bytes.firstRange(of: Self.headerTerminator) else {
            if buffer.readableBytes > Self.maxPreambleBytes { context.close(promise: nil) }
            return
        }
        let preambleLength = terminator.upperBound - bytes.startIndex
        let preamble = String(decoding: bytes.prefix(preambleLength), as: UTF8.self)
        let requestLine = preamble.split(separator: "\r\n", maxSplits: 1).first.map(String.init) ?? ""
        let parts = requestLine.split(separator: " ")

        guard parts.count >= 2, parts[0].uppercased() == "CONNECT" else {
            install(context: context, mode: .plain)
            return
        }
        guard let (host, port) = Self.parseAuthority(String(parts[1])) else {
            context.close(promise: nil)
            return
        }

        if let agent = Self.header("User-Agent", in: preamble) {
            server.registerTunnelAgent(agent, of: context.channel)
            Log.connections.debug("CONNECT \(host, privacy: .public) user agent: \(agent, privacy: .public)")
        }

        buffer.moveReaderIndex(forwardBy: preambleLength)
        buffered = buffer
        state = .awaitingFirstTunnelBytes(host: host, port: port)

        var reply = context.channel.allocator.buffer(capacity: 64)
        reply.writeString("HTTP/1.1 200 Connection Established\r\n\r\n")
        context.writeAndFlush(NIOAny(reply), promise: nil)

        if buffer.readableBytes > 0 { process(context: context) }
    }

    /// A header's value from a raw request preamble.
    static func header(_ name: String, in preamble: String) -> String? {
        for line in preamble.split(separator: "\r\n").dropFirst() {
            guard let colon = line.firstIndex(of: ":") else { continue }
            if line[..<colon].trimmingCharacters(in: .whitespaces).caseInsensitiveCompare(name) == .orderedSame {
                let value = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
                return value.isEmpty ? nil : value
            }
        }
        return nil
    }

    private func install(context: ChannelHandlerContext, mode: ProxyHTTPHandler.Mode) {
        do {
            var handlers: [ChannelHandler] = []
            if case .decrypted(let host, _) = mode {
                handlers.append(NIOSSLServerHandler(context: try server.certificateAuthority.serverContext(for: host)))
            }
            handlers.append(HTTPResponseEncoder())
            handlers.append(ByteToMessageHandler(HTTPRequestDecoder(leftOverBytesStrategy: .dropBytes)))
            handlers.append(HTTPServerPipelineHandler())
            handlers.append(ProxyHTTPHandler(server: server, mode: mode))
            try context.pipeline.syncOperations.addHandlers(handlers, position: .after(self))
        } catch {
            context.close(promise: nil)
            return
        }
        handOff(context: context)
    }

    /// Sends what has been read so far to the newly installed handlers, then leaves the pipeline.
    private func handOff(context: ChannelHandlerContext) {
        state = .done
        if let data = buffered, data.readableBytes > 0 {
            buffered = nil
            context.fireChannelRead(wrapInboundOut(data))
            // Tunnels only flush on read-complete, so without this the first bytes would sit unsent.
            context.fireChannelReadComplete()
        }
        buffered = nil
        context.pipeline.syncOperations.removeHandler(context: context, promise: nil)
    }

    private func startTunnel(context: ChannelHandlerContext, host: String, port: Int, reason: String) {
        state = .connectingTunnel
        let client = context.channel.remoteAddress?.ipAddress ?? "unknown"
        if let url = URL(string: "https://\(Self.formatAuthority(host: host, port: port))") {
            var record = HTTPRecord(clientAddress: client, method: "CONNECT", url: url,
                                    requestHeaders: [], requestBody: Data(), graphQLOperation: nil)
            record.state = .tunneled(reason)
            record.localOrigin = server.origin(of: context.channel)
            record.tunnelUserAgent = server.tunnelAgent(of: context.channel)
            server.emit(.started(record))
        }

        let loopBoundContext = NIOLoopBound(context, eventLoop: context.eventLoop)
        let loopBoundSelf = NIOLoopBound(self, eventLoop: context.eventLoop)
        ClientBootstrap(group: context.eventLoop)
            .connect(host: host, port: port)
            .whenComplete { result in
                let context = loopBoundContext.value
                let router = loopBoundSelf.value
                switch result {
                case .success(let peer):
                    do {
                        let (local, remote) = GlueHandler.matchedPair()
                        try context.pipeline.syncOperations.addHandler(local, position: .after(router))
                        try peer.pipeline.syncOperations.addHandler(remote)
                        router.handOff(context: context)
                    } catch {
                        peer.close(promise: nil)
                        context.close(promise: nil)
                    }
                case .failure:
                    context.close(promise: nil)
                }
            }
    }

    // MARK: - Parsing

    static func parseAuthority(_ authority: String) -> (String, Int)? {
        if authority.hasPrefix("[") {
            // [ipv6]:port
            guard let close = authority.firstIndex(of: "]") else { return nil }
            let host = String(authority[authority.index(after: authority.startIndex)..<close])
            let rest = authority[authority.index(after: close)...]
            let port = rest.hasPrefix(":") ? Int(rest.dropFirst()) ?? 443 : 443
            return (host, port)
        }
        let pieces = authority.split(separator: ":")
        guard let host = pieces.first, !host.isEmpty else { return nil }
        let port = pieces.count > 1 ? Int(pieces[1]) ?? 443 : 443
        return (String(host), port)
    }

    static func formatAuthority(host: String, port: Int) -> String {
        let hostPart = host.contains(":") ? "[\(host)]" : host
        return port == 443 ? hostPart : "\(hostPart):\(port)"
    }

    private static func looksLikeHTTP(_ buffer: ByteBuffer) -> Bool {
        guard let prefix = buffer.getString(at: buffer.readerIndex, length: min(8, buffer.readableBytes)) else {
            return false
        }
        return ["GET ", "POST", "PUT ", "HEAD", "DELE", "PATC", "OPTI"].contains { prefix.hasPrefix($0) }
    }
}

/// Joins two channels so bytes flow both ways untouched. From the swift-nio connect-proxy example.
final class GlueHandler: ChannelDuplexHandler {
    typealias InboundIn = NIOAny
    typealias OutboundIn = NIOAny
    typealias OutboundOut = NIOAny

    private var partner: GlueHandler?
    private var context: ChannelHandlerContext?
    private var pendingRead = false

    static func matchedPair() -> (GlueHandler, GlueHandler) {
        let first = GlueHandler()
        let second = GlueHandler()
        first.partner = second
        second.partner = first
        return (first, second)
    }

    private func partnerWrite(_ data: NIOAny) { context?.write(data, promise: nil) }
    private func partnerFlush() { context?.flush() }
    private func partnerWriteEOF() { context?.close(mode: .output, promise: nil) }
    private func partnerCloseFull() { context?.close(promise: nil) }
    private var partnerWritable: Bool { context?.channel.isWritable ?? false }

    private func partnerBecameWritable() {
        if pendingRead {
            pendingRead = false
            context?.read()
        }
    }

    func handlerAdded(context: ChannelHandlerContext) { self.context = context }

    func handlerRemoved(context: ChannelHandlerContext) {
        self.context = nil
        partner = nil
    }

    func channelRead(context: ChannelHandlerContext, data: NIOAny) { partner?.partnerWrite(data) }
    func channelReadComplete(context: ChannelHandlerContext) { partner?.partnerFlush() }
    func channelInactive(context: ChannelHandlerContext) { partner?.partnerCloseFull() }
    func errorCaught(context: ChannelHandlerContext, error: Error) { partner?.partnerCloseFull() }

    func userInboundEventTriggered(context: ChannelHandlerContext, event: Any) {
        if let event = event as? ChannelEvent, case .inputClosed = event {
            partner?.partnerWriteEOF()
        }
    }

    func channelWritabilityChanged(context: ChannelHandlerContext) {
        if context.channel.isWritable { partner?.partnerBecameWritable() }
    }

    func read(context: ChannelHandlerContext) {
        if let partner, partner.partnerWritable {
            context.read()
        } else {
            pendingRead = true
        }
    }
}

enum Log {
    static let connections = Logger(subsystem: "com.networkinspector.app", category: "connections")
}
