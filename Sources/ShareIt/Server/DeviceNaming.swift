import Foundation

/// Works out a human name for a phone. Modern Chrome on Android reports every phone as
/// "Android 10; K", so we combine several sources, best first:
///   1. the name the phone's page sends (set by the user, stored in its localStorage)
///   2. the model from the User-Agent (Samsung Internet, Firefox forks, older Chrome)
///   3. the phone's DHCP hostname via reverse DNS on the LAN (e.g. "Pixel-8-Pro.lan")
///   4. a generic fallback
enum DeviceNaming {
    static func cleanProvided(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let name = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .components(separatedBy: .controlCharacters).joined()
        guard !name.isEmpty else { return nil }
        return String(name.prefix(40))
    }

    static func model(fromUserAgent ua: String) -> String? {
        guard let range = ua.range(of: #"Android [\d.]+; ([^;)]+)"#, options: .regularExpression) else { return nil }
        var model = ua[range].components(separatedBy: "; ").last?.trimmingCharacters(in: .whitespaces) ?? ""
        if let build = model.range(of: " Build/") { model = String(model[..<build.lowerBound]) }
        model = model.replacingOccurrences(of: "SAMSUNG ", with: "")
        let generic: Set<String> = ["K", "Mobile", "wv", "Tablet", ""]
        return generic.contains(model) ? nil : model
    }

    static func generic(fromUserAgent ua: String) -> String {
        if ua.contains("Android") { return ua.contains("Mobile") ? "Android phone" : "Android tablet" }
        if ua.contains("iPhone") { return "iPhone" }
        if ua.contains("iPad") { return "iPad" }
        return "Browser"
    }

    /// Reverse-resolves an IPv4 address and turns the hostname into a display name, or nil.
    static func reverseLookup(_ ip: String) -> String? {
        var addr = sockaddr_in()
        addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        addr.sin_family = sa_family_t(AF_INET)
        guard inet_pton(AF_INET, ip, &addr.sin_addr) == 1 else { return nil }

        var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
        let rc = withUnsafePointer(to: &addr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                getnameinfo($0, socklen_t(MemoryLayout<sockaddr_in>.size), &host, socklen_t(host.count), nil, 0, NI_NAMEREQD)
            }
        }
        guard rc == 0 else { return nil }
        return prettify(hostname: String(cString: host), ip: ip)
    }

    static func prettify(hostname: String, ip: String) -> String? {
        guard let label = hostname.split(separator: ".").first.map(String.init), !label.isEmpty, hostname != ip else { return nil }
        let lower = label.lowercased()
        // Skip meaningless names: "android-1a2b3c4d5e6f", "localhost", bare hex/digits, router-generated "dhcp-192-168-…".
        if lower == "localhost" || lower.hasPrefix("dhcp") || lower.hasPrefix("host-") || lower.hasPrefix("ip-") { return nil }
        if lower.range(of: #"^android[-_]?[0-9a-f]{6,}$"#, options: .regularExpression) != nil { return nil }
        if lower.range(of: #"^[0-9a-f\-_]+$"#, options: .regularExpression) != nil { return nil }
        let name = label.replacingOccurrences(of: "-", with: " ").replacingOccurrences(of: "_", with: " ")
        return String(name.prefix(40))
    }
}
