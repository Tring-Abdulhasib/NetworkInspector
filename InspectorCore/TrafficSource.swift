import Darwin
import Foundation

/// Which process on this Mac opened a connection to the proxy. The Mac's own apps and every simulator all
/// connect from 127.0.0.1, so the address alone cannot tell them apart; the process's executable path can.
public enum LocalOrigin: Equatable, Hashable, Sendable {
    /// An app inside a simulator. The path holds the simulator's device ID.
    case simulator(udid: String, app: String?)
    /// A simulator's own system process (its path is inside the runtime, which names no device).
    case simulatorSystem
    /// An app running on the Mac itself.
    case mac(app: String)

    /// `…/CoreSimulator/Devices/<UDID>/data/Containers/Bundle/Application/<ID>/My App.app/My App`
    /// → `.simulator(udid: <UDID>, app: "My App")`.
    public static func from(executablePath path: String) -> LocalOrigin {
        let components = path.split(separator: "/").map(String.init)
        if let devices = components.firstIndex(of: "Devices"), devices > 0,
           components[devices - 1] == "CoreSimulator", devices + 1 < components.count {
            return .simulator(udid: components[devices + 1], app: outermostApp(in: components))
        }
        if path.contains("/CoreSimulator/") || path.contains("/RuntimeRoot/") {
            return .simulatorSystem
        }
        return .mac(app: outermostApp(in: components) ?? components.last ?? path)
    }

    /// The first `.app` in the path, so helpers like `Google Chrome.app/…/Google Chrome Helper.app` count as
    /// "Google Chrome".
    private static func outermostApp(in components: [String]) -> String? {
        components.first { $0.hasSuffix(".app") }.map { String($0.dropLast(4)) }
    }
}

/// Maps a connection's client port to the process that owns it, using the kernel's per-process socket list.
/// A full scan of every process takes a few milliseconds, so results are cached and a new scan only runs
/// when a port is not in the latest one.
final class LocalProcessResolver: @unchecked Sendable {
    struct Owner: Equatable {
        let pid: pid_t
        let path: String
    }

    private let lock = NSLock()
    private var portsToOwners: [UInt16: Owner] = [:]
    private var lastScan = Date.distantPast
    private static let minimumScanInterval: TimeInterval = 0.005

    func origin(clientPort: UInt16, serverPort: UInt16) -> LocalOrigin? {
        lock.lock(); defer { lock.unlock() }
        if portsToOwners[clientPort] == nil, Date().timeIntervalSince(lastScan) >= Self.minimumScanInterval {
            portsToOwners = Self.scan(serverPort: serverPort)
            lastScan = Date()
        }
        guard let owner = portsToOwners[clientPort] else { return nil }
        let origin = LocalOrigin.from(executablePath: owner.path)
        // Built-in simulator apps (Safari, background downloads) run from the shared runtime; the
        // simulator's own launchd_sim above them names the device.
        if origin == .simulatorSystem, let udid = Self.simulatorDevice(above: owner.pid) {
            return .simulator(udid: udid, app: Self.outermostAppName(owner.path))
        }
        return origin
    }

    /// Every TCP connection on this Mac whose remote port is `serverPort`, keyed by its local port.
    /// Processes of other users (system daemons) cannot be read and are simply missing.
    static func scan(serverPort: UInt16) -> [UInt16: Owner] {
        var result: [UInt16: Owner] = [:]
        for pid in allPIDs() {
            var path: String?
            for port in clientPorts(of: pid, serverPort: serverPort) {
                if path == nil { path = executablePath(of: pid) }
                if let path { result[port] = Owner(pid: pid, path: path) }
            }
        }
        return result
    }

    /// Walks up from `pid` to the simulator's `launchd_sim`, whose arguments hold
    /// `…/CoreSimulator/Devices/<UDID>/data/var/run/launchd_bootstrap.plist`.
    static func simulatorDevice(above pid: pid_t) -> String? {
        var current = pid
        for _ in 0..<4 {
            guard let parent = parentPID(of: current), parent > 1 else { return nil }
            if executablePath(of: parent)?.hasSuffix("/launchd_sim") == true {
                return arguments(of: parent).lazy.compactMap(deviceID(inPath:)).first
            }
            current = parent
        }
        return nil
    }

    static func deviceID(inPath path: String) -> String? {
        let components = path.split(separator: "/").map(String.init)
        guard let devices = components.firstIndex(of: "Devices"), devices > 0,
              components[devices - 1] == "CoreSimulator", devices + 1 < components.count else { return nil }
        return components[devices + 1]
    }

    private static func outermostAppName(_ path: String) -> String? {
        path.split(separator: "/").first { $0.hasSuffix(".app") }.map { String($0.dropLast(4)) }
    }

    private static func parentPID(of pid: pid_t) -> pid_t? {
        var info = proc_bsdinfo()
        let size = Int32(MemoryLayout<proc_bsdinfo>.size)
        guard proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, size) == size else { return nil }
        return pid_t(info.pbi_ppid)
    }

    /// The process's command-line arguments (KERN_PROCARGS2: argc, executable path, then the arguments).
    private static func arguments(of pid: pid_t) -> [String] {
        var mib: [Int32] = [CTL_KERN, KERN_PROCARGS2, pid]
        var size = 0
        guard sysctl(&mib, 3, nil, &size, nil, 0) == 0, size > MemoryLayout<Int32>.size else { return [] }
        var buffer = [UInt8](repeating: 0, count: size)
        guard sysctl(&mib, 3, &buffer, &size, nil, 0) == 0 else { return [] }
        let argc = buffer.withUnsafeBytes { $0.load(as: Int32.self) }
        // Skip argc and the executable path, then the padding NULs before argv[0].
        var index = MemoryLayout<Int32>.size
        while index < size, buffer[index] != 0 { index += 1 }
        while index < size, buffer[index] == 0 { index += 1 }
        var result: [String] = []
        while index < size, result.count < Int(argc) {
            let start = index
            while index < size, buffer[index] != 0 { index += 1 }
            result.append(String(decoding: buffer[start..<index], as: UTF8.self))
            index += 1
        }
        return result
    }

    private static func allPIDs() -> [pid_t] {
        let size = MemoryLayout<pid_t>.size
        let count = Int(proc_listpids(UInt32(PROC_ALL_PIDS), 0, nil, 0)) / size
        guard count > 0 else { return [] }
        var buffer = [pid_t](repeating: 0, count: count + 64)
        let bytes = Int(proc_listpids(UInt32(PROC_ALL_PIDS), 0, &buffer, Int32(buffer.count * size)))
        return buffer.prefix(max(0, bytes / size)).filter { $0 > 0 }
    }

    private static func executablePath(of pid: pid_t) -> String? {
        var buffer = [CChar](repeating: 0, count: Int(MAXPATHLEN) * 4)
        guard proc_pidpath(pid, &buffer, UInt32(buffer.count)) > 0 else { return nil }
        return String(cString: buffer)
    }

    private static func clientPorts(of pid: pid_t, serverPort: UInt16) -> [UInt16] {
        let fdSize = MemoryLayout<proc_fdinfo>.size
        let needed = proc_pidinfo(pid, PROC_PIDLISTFDS, 0, nil, 0)
        guard needed > 0 else { return [] }
        var fds = [proc_fdinfo](repeating: proc_fdinfo(), count: Int(needed) / fdSize + 16)
        let got = proc_pidinfo(pid, PROC_PIDLISTFDS, 0, &fds, Int32(fds.count * fdSize))
        guard got > 0 else { return [] }

        var ports: [UInt16] = []
        let socketInfoSize = Int32(MemoryLayout<socket_fdinfo>.size)
        for fd in fds.prefix(Int(got) / fdSize) where fd.proc_fdtype == UInt32(PROX_FDTYPE_SOCKET) {
            var info = socket_fdinfo()
            guard proc_pidfdinfo(pid, fd.proc_fd, PROC_PIDFDSOCKETINFO, &info, socketInfoSize) == socketInfoSize,
                  info.psi.soi_kind == SOCKINFO_TCP else { continue }
            let addresses = info.psi.soi_proto.pri_tcp.tcpsi_ini
            // Ports are stored in network byte order in the low 16 bits.
            let remotePort = UInt16(bigEndian: UInt16(truncatingIfNeeded: addresses.insi_fport))
            if remotePort == serverPort {
                ports.append(UInt16(bigEndian: UInt16(truncatingIfNeeded: addresses.insi_lport)))
            }
        }
        return ports
    }
}

/// What kind of device sent a call and which OS it runs, read from its User-Agent.
public struct DeviceDescriptor: Equatable, Sendable {
    public enum Kind: String, Sendable {
        case appleTV = "Apple TV"
        case iPhone = "iPhone"
        case iPad = "iPad"
        case mac = "Mac"
        case unknown = "Device"
    }

    public var kind: Kind
    /// For example "tvOS 27.2". Nil when the User-Agent does not say.
    public var os: String?

    public init(kind: Kind, os: String?) {
        self.kind = kind
        self.os = os
    }

    /// How much this descriptor tells; used to keep the most informative one seen for a device.
    public var detail: Int { (kind == .unknown ? 0 : 1) + (os == nil ? 0 : 2) }

    /// Reads browser-style (`Apple TV; CPU OS 27_2`, `iPhone; CPU iPhone OS 18_0`) and library-style
    /// (`tvOS 27.2.0`, `iOS 18.0`) User-Agents. Plain `App/1 CFNetwork/… Darwin/…` says neither, and gives nil.
    public static func parse(userAgent: String) -> DeviceDescriptor? {
        let ua = userAgent
        let kind: Kind
        if ua.contains("Apple TV") || ua.contains("AppleTV") || ua.contains("tvOS") {
            kind = .appleTV
        } else if ua.contains("iPad") {
            kind = .iPad
        } else if ua.contains("iPhone") || ua.contains("iOS") {
            kind = .iPhone
        } else if ua.contains("Macintosh") || ua.contains("macOS") {
            kind = .mac
        } else {
            kind = .unknown
        }

        let os = explicitOS(in: ua) ?? cpuOS(in: ua, kind: kind)
        let descriptor = DeviceDescriptor(kind: kind, os: os)
        return descriptor.detail > 0 ? descriptor : nil
    }

    /// `tvOS 27.2.0`, `iOS/18.0`, `iPadOS 18.1`, `macOS 26.1`, but not `MyApp-tvOS/10.0`.
    private static func explicitOS(in ua: String) -> String? {
        for name in ["tvOS", "iPadOS", "iOS", "macOS"] {
            // A word of its own: `MyApp-tvOS/10.2` is an app name and version, not the OS.
            guard let range = ua.range(of: "(?<![A-Za-z0-9_-])\(name)[ /]([0-9]+(?:[._][0-9]+){0,2})", options: .regularExpression) else { continue }
            let match = String(ua[range])
            let version = match.dropFirst(name.count + 1).replacingOccurrences(of: "_", with: ".")
            return "\(name) \(trim(version))"
        }
        return nil
    }

    /// `CPU OS 27_2 like Mac OS X` / `CPU iPhone OS 18_0 like Mac OS X`; the OS name comes from the device kind.
    private static func cpuOS(in ua: String, kind: Kind) -> String? {
        guard let range = ua.range(of: "CPU (?:iPhone )?OS ([0-9]+(?:_[0-9]+){0,2})", options: .regularExpression),
              let versionStart = ua[range].lastIndex(of: " ") else { return nil }
        let version = trim(ua[range][ua.index(after: versionStart)...].replacingOccurrences(of: "_", with: "."))
        switch kind {
        case .appleTV: return "tvOS \(version)"
        case .iPad: return "iPadOS \(version)"
        default: return "iOS \(version)"
        }
    }

    /// `27.2.0` → `27.2`.
    private static func trim(_ version: String) -> String {
        version.hasSuffix(".0") && version.filter({ $0 == "." }).count == 2 ? String(version.dropLast(2)) : version
    }
}
