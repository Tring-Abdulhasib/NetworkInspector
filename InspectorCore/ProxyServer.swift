import Foundation
import NIOCore
import NIOPosix
import NIOSSL

/// The HTTP(S) proxy every device points at.
///
/// Plain HTTP calls are read directly. HTTPS calls arrive as `CONNECT host:443` tunnels: the proxy answers
/// with a certificate for that host signed by the local root CA, reads the decrypted calls, and forwards
/// them. Hosts whose apps reject the certificate (pinning) are passed through undecrypted from then on.
public final class ProxyServer: @unchecked Sendable {

    public let certificateAuthority: CertificateAuthority
    public let overrides: OverrideStore
    let localPages: LocalPages
    let upstream = Upstream()
    let tlsHealth = TLSHealth()
    private let localProcesses = LocalProcessResolver()
    private let originsLock = NSLock()
    private var origins: [ObjectIdentifier: LocalOrigin] = [:]
    private var tunnelAgents: [ObjectIdentifier: String] = [:]
    private let onEvent: @Sendable (TrafficEvent) -> Void

    /// Response bodies larger than this are forwarded in full but only this much is kept for display.
    let bodyCaptureLimit = 10 * 1024 * 1024

    private let group = MultiThreadedEventLoopGroup(numberOfThreads: max(2, System.coreCount))
    private let lock = NSLock()
    private var serverChannel: Channel?
    private var boundPort: Int?

    public init(
        certificateAuthority: CertificateAuthority,
        overrides: OverrideStore,
        profile: @escaping @Sendable () -> Data?,
        profileIncludesWiFi: @escaping @Sendable () -> Bool = { false },
        setupIconPNG: Data? = nil,
        onEvent: @escaping @Sendable (TrafficEvent) -> Void
    ) {
        self.certificateAuthority = certificateAuthority
        self.overrides = overrides
        self.localPages = LocalPages(
            certificateDER: certificateAuthority.der,
            certificatePEM: certificateAuthority.pem,
            profile: profile,
            profileIncludesWiFi: profileIncludesWiFi,
            setupIconPNG: setupIconPNG
        )
        self.onEvent = onEvent
    }

    deinit {
        try? group.syncShutdownGracefully()
    }

    public var port: Int? {
        lock.lock(); defer { lock.unlock() }
        return boundPort
    }

    /// Starts listening on every interface, so phones and Apple TVs on the same Wi-Fi can reach it.
    public func start(port: Int) throws {
        stop()
        let bootstrap = ServerBootstrap(group: group)
            .serverChannelOption(ChannelOptions.backlog, value: 256)
            .serverChannelOption(ChannelOptions.socketOption(.so_reuseaddr), value: 1)
            .childChannelOption(ChannelOptions.socketOption(.tcp_nodelay), value: 1)
            .childChannelInitializer { [unowned self] channel in
                channel.eventLoop.makeCompletedFuture {
                    try channel.pipeline.syncOperations.addHandler(ConnectionRouter(server: self))
                }
            }
        let channel = try bootstrap.bind(host: "0.0.0.0", port: port).wait()
        lock.lock()
        serverChannel = channel
        boundPort = port
        lock.unlock()
    }

    public func stop() {
        lock.lock()
        let channel = serverChannel
        serverChannel = nil
        boundPort = nil
        lock.unlock()
        try? channel?.close().wait()
    }

    /// Hosts that are always passed through without decryption.
    public func setExcludedHosts(_ hosts: [String]) {
        tlsHealth.setExcluded(hosts)
    }

    /// Hosts that were passed through automatically because an app rejected the certificate.
    public var pinnedHosts: [String] { tlsHealth.pinned }

    public func clearPinnedHosts() { tlsHealth.clearPinned() }

    private var decryptsThisMacValue = false

    /// Mirrors "Capture this Mac". While it is off, HTTPS from apps on this Mac is passed through without
    /// decryption. Apps started while capture was on (Claude Code sessions, for one, are handed
    /// `HTTPS_PROXY=127.0.0.1:<port>`) keep using the proxy after it is turned off. Decrypting them would make
    /// every client that does not read the macOS keychain (Node, Python, Go…) fail the certificate check.
    public var decryptsThisMac: Bool {
        get { lock.lock(); defer { lock.unlock() }; return decryptsThisMacValue }
        set { lock.lock(); decryptsThisMacValue = newValue; lock.unlock() }
    }

    /// True for a TLS connection from an app on this Mac (not a simulator) while "Capture this Mac" is off.
    /// A local connection whose process can't be found counts as this Mac's: passing it through keeps it working.
    func passesThroughThisMac(_ channel: Channel) -> Bool {
        guard !decryptsThisMac, let ip = channel.remoteAddress?.ipAddress, Self.isLoopback(ip) else { return false }
        switch origin(of: channel) {
        case .simulator, .simulatorSystem: return false
        case .mac, nil: return true
        }
    }

    static func isLoopback(_ ip: String) -> Bool {
        ip.hasPrefix("127.") || ip == "::1" || ip == "::ffff:127.0.0.1"
    }

    func emit(_ event: TrafficEvent) { onEvent(event) }

    /// Finds which Mac app or simulator opened a connection from this Mac, once, when it opens.
    func registerOrigin(of channel: Channel) {
        guard let address = channel.remoteAddress, let ip = address.ipAddress, Self.isLoopback(ip),
              let clientPort = address.port, let serverPort = port,
              let origin = localProcesses.origin(clientPort: UInt16(clientPort), serverPort: UInt16(serverPort))
        else { return }
        let key = ObjectIdentifier(channel)
        originsLock.lock(); origins[key] = origin; originsLock.unlock()
        channel.closeFuture.whenComplete { [weak self] _ in
            guard let self else { return }
            self.originsLock.lock(); self.origins[key] = nil; self.originsLock.unlock()
        }
    }

    func origin(of channel: Channel) -> LocalOrigin? {
        originsLock.lock(); defer { originsLock.unlock() }
        return origins[ObjectIdentifier(channel)]
    }

    /// Remembers the User-Agent sent with a connection's `CONNECT`, for the calls made through that tunnel.
    func registerTunnelAgent(_ agent: String, of channel: Channel) {
        let key = ObjectIdentifier(channel)
        originsLock.lock(); tunnelAgents[key] = agent; originsLock.unlock()
        channel.closeFuture.whenComplete { [weak self] _ in
            guard let self else { return }
            self.originsLock.lock(); self.tunnelAgents[key] = nil; self.originsLock.unlock()
        }
    }

    func tunnelAgent(of channel: Channel) -> String? {
        originsLock.lock(); defer { originsLock.unlock() }
        return tunnelAgents[ObjectIdentifier(channel)]
    }

    private var cachedClientTLSContext: NIOSSLContext?

    /// TLS settings for connecting to real servers ourselves (WebSocket tunnels). HTTP/1.1 only, because
    /// an upgrade request cannot travel over HTTP/2.
    func clientTLSContext() throws -> NIOSSLContext {
        lock.lock(); defer { lock.unlock() }
        if let cachedClientTLSContext { return cachedClientTLSContext }
        var configuration = TLSConfiguration.makeClientConfiguration()
        configuration.applicationProtocols = ["http/1.1"]
        let context = try NIOSSLContext(configuration: configuration)
        cachedClientTLSContext = context
        return context
    }

    /// True if `host:port` is this proxy itself, so a request to it is answered locally instead of looping.
    func isSelf(host: String, port: Int) -> Bool {
        let host = host.lowercased()
        if host == LocalPages.setupHost { return true }
        guard port == self.port else { return false }
        var names: Set<String> = ["localhost", "127.0.0.1", "::1", "[::1]"]
        if let ip = NetworkInfo.primaryIPv4() { names.insert(ip) }
        if let name = NetworkInfo.localHostName() { names.insert(name.lowercased()) }
        return names.contains(host)
    }
}

/// Decides which hosts are decrypted, and explains failures.
///
/// If a device has not trusted the certificate yet, every HTTPS call fails. That must not be mistaken for
/// pinning, or every host would quietly be passed through. So a host only counts as pinned once its
/// client has completed at least one decrypted connection, and the host has failed twice (the Mac and
/// all simulators share 127.0.0.1, so one untrusted client there could otherwise look like pinning).
///
/// A device that does not trust the certificate must still have working internet. After failures on a few
/// different hosts its HTTPS is passed through undecrypted for a while, then decryption is tried again, so it
/// starts working on its own once trust is turned on.
///
/// Apple's own services (iCloud, push, Apple ID…) pin their certificates and reject every proxy. Devices
/// call them constantly, especially right after starting up, so they are always passed through and never
/// counted: otherwise a device that trusts the certificate would look untrusted and nothing would be decrypted.
final class TLSHealth: @unchecked Sendable {

    enum FailureVerdict: Equatable {
        case clientDoesNotTrustCertificate
        case clientDoesNotTrustCertificatePassingThrough
        case rejectedOnce
        case pinnedNowPassingThrough
    }

    static let failuresBeforePassThrough = 2
    /// Different hosts that must fail, with no success, before a device is treated as not trusting the certificate.
    static let untrustedFailuresBeforePassThrough = 3
    static let untrustedPassThroughDuration: TimeInterval = 60

    /// Apple services that pin their certificates; no proxy can decrypt them.
    static let applePinnedDomains = [
        "apple.com", "icloud.com", "icloud-content.com", "apple-cloudkit.com", "apple-dns.net", "apple.news"
    ]

    static func isApplePinned(_ host: String) -> Bool {
        let host = host.lowercased()
        return applePinnedDomains.contains { host == $0 || host.hasSuffix(".\($0)") }
    }

    private let lock = NSLock()
    private var trustedClients: Set<String> = []
    private var failureCounts: [String: Int] = [:]
    private var pinnedHosts: Set<String> = []
    private var excludedHosts: Set<String> = []
    private var untrustedFailures: [String: Set<String>] = [:]
    private var passThroughClientsUntil: [String: Date] = [:]

    func handshakeSucceeded(client: String) {
        lock.lock(); defer { lock.unlock() }
        trustedClients.insert(client)
        untrustedFailures[client] = nil
        passThroughClientsUntil[client] = nil
    }

    func handshakeFailed(client: String, host: String, now: Date = Date()) -> FailureVerdict {
        lock.lock(); defer { lock.unlock() }
        guard trustedClients.contains(client) else {
            var failedHosts = untrustedFailures[client, default: []]
            failedHosts.insert(host.lowercased())
            guard failedHosts.count >= Self.untrustedFailuresBeforePassThrough else {
                untrustedFailures[client] = failedHosts
                return .clientDoesNotTrustCertificate
            }
            untrustedFailures[client] = nil
            passThroughClientsUntil[client] = now.addingTimeInterval(Self.untrustedPassThroughDuration)
            return .clientDoesNotTrustCertificatePassingThrough
        }
        let host = host.lowercased()
        let failures = failureCounts[host, default: 0] + 1
        failureCounts[host] = failures
        guard failures >= Self.failuresBeforePassThrough else { return .rejectedOnce }
        pinnedHosts.insert(host)
        return .pinnedNowPassingThrough
    }

    func shouldPassThrough(host: String, client: String? = nil, now: Date = Date()) -> Bool {
        let host = host.lowercased()
        lock.lock(); defer { lock.unlock() }
        if let client, let until = passThroughClientsUntil[client] {
            if until > now { return true }
            passThroughClientsUntil[client] = nil
        }
        if pinnedHosts.contains(host) || Self.isApplePinned(host) { return true }
        return excludedHosts.contains { host == $0 || host.hasSuffix(".\($0)") }
    }

    func setExcluded(_ hosts: [String]) {
        let cleaned = hosts.map { $0.trimmingCharacters(in: .whitespaces).lowercased() }.filter { !$0.isEmpty }
        lock.lock(); defer { lock.unlock() }
        excludedHosts = Set(cleaned)
    }

    var pinned: [String] {
        lock.lock(); defer { lock.unlock() }
        return pinnedHosts.sorted()
    }

    /// Forget every pass-through decision, for example after the certificate was trusted.
    func clearPinned() {
        lock.lock(); defer { lock.unlock() }
        pinnedHosts.removeAll()
        failureCounts.removeAll()
        untrustedFailures.removeAll()
        passThroughClientsUntil.removeAll()
    }
}
