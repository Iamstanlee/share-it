// Writes the ShareIt .iconset using the app's own AppIcon renderer.
// Usage: swiftc Sources/ShareIt/Support/AppIcon.swift scripts/make_icon.swift -o make_icon && ./make_icon <out.iconset>
import AppKit

@main
struct MakeIcon {
    static func main() throws {
        let out = URL(fileURLWithPath: CommandLine.arguments[1])
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        for base in [16, 32, 128, 256, 512] {
            try AppIcon.png(pixels: base).write(to: out.appendingPathComponent("icon_\(base)x\(base).png"))
            try AppIcon.png(pixels: base * 2).write(to: out.appendingPathComponent("icon_\(base)x\(base)@2x.png"))
        }
    }
}
