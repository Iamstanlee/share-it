import AppKit
import CoreText
import CoreImage
import CoreImage.CIFilterBuiltins
import SwiftUI

// MARK: - Network

enum NetworkInfo {
    /// Best LAN IPv4 address: Wi‑Fi/Ethernet first, then hotspot bridges.
    static func localIPv4() -> String? {
        var head: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&head) == 0, let first = head else { return nil }
        defer { freeifaddrs(head) }

        var found: [(rank: Int, ip: String)] = []
        for ptr in sequence(first: first, next: { $0.pointee.ifa_next }) {
            let flags = Int32(ptr.pointee.ifa_flags)
            guard flags & IFF_UP != 0, flags & IFF_RUNNING != 0, flags & IFF_LOOPBACK == 0,
                  let sa = ptr.pointee.ifa_addr, sa.pointee.sa_family == UInt8(AF_INET) else { continue }

            let name = String(cString: ptr.pointee.ifa_name)
            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            guard getnameinfo(sa, socklen_t(sa.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0 else { continue }
            let ip = String(cString: host)
            if ip.hasPrefix("169.254.") { continue }

            let rank: Int
            if name == "en0" { rank = 0 }
            else if name.hasPrefix("en") { rank = 1 }
            else if name.hasPrefix("bridge") { rank = 2 }
            else if name.hasPrefix("utun") || name.hasPrefix("awdl") || name.hasPrefix("llw") { continue }
            else { rank = 3 }
            found.append((rank, ip))
        }
        return found.min(by: { $0.rank < $1.rank })?.ip
    }
}

// MARK: - QR

enum QRCode {
    static func image(for string: String, scale: CGFloat = 10) -> NSImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(string.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage?.transformed(by: CGAffineTransform(scaleX: scale, y: scale)) else { return nil }
        let context = CIContext()
        guard let cg = context.createCGImage(output, from: output.extent) else { return nil }
        return NSImage(cgImage: cg, size: NSSize(width: output.extent.width, height: output.extent.height))
    }
}

// MARK: - Formatting

enum Fmt {
    private static let bytes: ByteCountFormatter = {
        let f = ByteCountFormatter()
        f.countStyle = .file
        return f
    }()
    private static let relative: RelativeDateTimeFormatter = {
        let f = RelativeDateTimeFormatter()
        f.unitsStyle = .short
        return f
    }()

    static func size(_ n: Int64) -> String { bytes.string(fromByteCount: n) }

    static func ago(_ date: Date) -> String {
        Date().timeIntervalSince(date) < 10 ? "just now" : relative.localizedString(for: date, relativeTo: Date())
    }

    static func prettyPath(_ url: URL) -> String {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        return url.path.hasPrefix(home) ? "~" + url.path.dropFirst(home.count) : url.path
    }
}

// MARK: - Font

enum AppFont {
    /// Registers the bundled Rubik variable font for this process (call once at launch).
    static func register() {
        let candidates = [
            Bundle.main.url(forResource: "Rubik", withExtension: "ttf"),
            URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("Resources/Rubik.ttf"),
        ]
        guard let url = candidates.compactMap({ $0 }).first(where: { FileManager.default.fileExists(atPath: $0.path) }) else { return }
        CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
    }
}

extension Font {
    static func rubik(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .custom("Rubik", size: size).weight(weight)
    }
}

// MARK: - Theme

enum Theme {
    static let bg = Color(red: 0.055, green: 0.063, blue: 0.082)          // #0E1015
    static let surface = Color.white.opacity(0.045)
    static let surfaceHover = Color.white.opacity(0.08)
    static let stroke = Color.white.opacity(0.07)
    static let text = Color(white: 0.93)
    static let muted = Color(red: 0.55, green: 0.57, blue: 0.63)
    static let accent = Color(red: 0.30, green: 0.55, blue: 1.0)           // #4C8DFF electric blue: primary
    static let ok = Color(red: 0.24, green: 0.86, blue: 0.59)              // #3DDC97 green: live / done
    static let danger = Color(red: 1.0, green: 0.42, blue: 0.42)

    static let spring = Animation.spring(response: 0.38, dampingFraction: 0.82)
}

extension View {
    func card(cornerRadius: CGFloat = 14, fill: Color = Theme.surface) -> some View {
        background(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(fill)
                .overlay(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous).strokeBorder(Theme.stroke))
        )
    }
}
