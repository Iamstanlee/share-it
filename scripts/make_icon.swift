// Writes ShareIt icons using the app's own AppIcon renderer.
// Usage: swiftc Sources/ShareIt/Support/AppIcon.swift scripts/make_icon.swift -o make_icon
//   ./make_icon <out.iconset>              macOS .iconset (feed to iconutil)
//   ./make_icon --android <app/src/main/res>  Android adaptive-icon layers + in-app logo PNGs
import AppKit

@main
struct MakeIcon {
    static func write(_ rep: NSBitmapImageRep, _ url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try rep.representation(using: .png, properties: [:])!.write(to: url)
    }

    static func main() throws {
        let args = CommandLine.arguments
        if args.count == 3, args[1] == "--android" {
            let res = URL(fileURLWithPath: args[2])
            for (dpi, px) in [("mdpi", 108), ("hdpi", 162), ("xhdpi", 216), ("xxhdpi", 324), ("xxxhdpi", 432)] {
                try write(AppIcon.adaptiveForeground(pixels: px), res.appendingPathComponent("mipmap-\(dpi)/ic_launcher_foreground.png"))
                try write(AppIcon.adaptiveBackground(pixels: px), res.appendingPathComponent("mipmap-\(dpi)/ic_launcher_background.png"))
            }
            try write(AppIcon.bitmap(pixels: 384, inset: 0), res.appendingPathComponent("drawable-nodpi/ic_app_logo.png"))
            // Logo without waves; the app animates the waves on top (send empty state).
            try write(AppIcon.bitmap(pixels: 384, inset: 0, waves: false), res.appendingPathComponent("drawable-nodpi/ic_app_logo_base.png"))
            return
        }
        let out = URL(fileURLWithPath: args[1])
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        for base in [16, 32, 128, 256, 512] {
            try AppIcon.png(pixels: base).write(to: out.appendingPathComponent("icon_\(base)x\(base).png"))
            try AppIcon.png(pixels: base * 2).write(to: out.appendingPathComponent("icon_\(base)x\(base)@2x.png"))
        }
    }
}
