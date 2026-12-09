import CoreWLAN
import Foundation
import SystemConfiguration

/// Facts about this Mac's network that the device profile needs.
public enum NetworkInfo {

    /// The Mac's LAN IPv4 address, preferring Wi-Fi (en0) and then other active interfaces.
    public static func primaryIPv4() -> String? {
        var addresses: [(name: String, ip: String)] = []
        var head: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&head) == 0, let first = head else { return nil }
        defer { freeifaddrs(head) }

        for pointer in sequence(first: first, next: { $0.pointee.ifa_next }) {
            let entry = pointer.pointee
            let flags = Int32(entry.ifa_flags)
            guard let addr = entry.ifa_addr, addr.pointee.sa_family == UInt8(AF_INET),
                  flags & IFF_UP != 0, flags & IFF_LOOPBACK == 0 else { continue }
            var buffer = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            guard getnameinfo(addr, socklen_t(addr.pointee.sa_len), &buffer, socklen_t(buffer.count),
                              nil, 0, NI_NUMERICHOST) == 0 else { continue }
            let ip = String(cString: buffer)
            guard !ip.hasPrefix("169.254.") else { continue } // link-local: unreachable from other devices
            addresses.append((String(cString: entry.ifa_name), ip))
        }

        for preferred in ["en0", "en1"] {
            if let match = addresses.first(where: { $0.name == preferred }) { return match.ip }
        }
        return addresses.first(where: { $0.name.hasPrefix("en") })?.ip ?? addresses.first?.ip
    }

    /// The Mac's Bonjour name, such as `Jane-MacBook-Pro.local`.
    public static func localHostName() -> String? {
        guard let name = SCDynamicStoreCopyLocalHostName(nil) as String? else { return nil }
        return "\(name).local"
    }

    /// The current Wi-Fi network name. macOS hides it unless the app has Location access, so this is often nil
    /// and the user types it once.
    public static func currentSSID() -> String? {
        CWWiFiClient.shared().interface()?.ssid()
    }
}
