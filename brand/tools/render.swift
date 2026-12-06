// ShareIt brand renderer: the "Waves" icon. Compiled together with Sources/ShareIt/Support/AppIcon.swift
// (the same code the apps ship), so the brand assets and the apps can never drift apart.
// Run from anywhere:  ./brand/tools/render.sh
import AppKit
import CoreText

@main
struct RenderBrand {
    static func main() {
        CTFontManagerRegisterFontsForURL(URL(fileURLWithPath: "Resources/Rubik.ttf") as CFURL, .process, nil)
        let out = "brand"

        // Icons
        for px in [1024, 512, 256, 128, 64, 32, 16] {
            save(AppIcon.bitmap(pixels: px, inset: 0), "\(out)/icon/icon-\(px).png")            // full-bleed tile
            save(AppIcon.bitmap(pixels: px, inset: 0.1), "\(out)/icon/macos/icon-\(px).png")    // macOS grid + shadow
        }
        save(AppIcon.glyph(pixels: 512), "\(out)/icon/glyph-black.png")
        save(AppIcon.glyph(pixels: 512, color: white), "\(out)/icon/glyph-white.png")
        save(AppIcon.glyph(pixels: 512, color: blue), "\(out)/icon/glyph-blue.png")

        smallSizes("\(out)/sheets/small-sizes.png")
        lockup(dark: true, "\(out)/lockups/lockup-dark.png")
        lockup(dark: false, "\(out)/lockups/lockup-light.png")
        socialCard("\(out)/lockups/social-card.png")
        print("Rendered Waves brand assets into \(out)/")
    }

    static let ink = hex(0x0E1015), white = hex(0xFFFFFF), muted = hex(0x8B91A1), blue = hex(0x4C8DFF)

    static func hex(_ v: UInt32, _ a: CGFloat = 1) -> CGColor {
        CGColor(srgbRed: CGFloat((v >> 16) & 0xFF) / 255, green: CGFloat((v >> 8) & 0xFF) / 255,
                blue: CGFloat(v & 0xFF) / 255, alpha: a)
    }

    static func render(_ w: Int, _ h: Int, _ draw: (CGContext) -> Void) -> NSBitmapImageRep {
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: w, pixelsHigh: h, bitsPerSample: 8,
                                   samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                   colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        draw(NSGraphicsContext.current!.cgContext)
        NSGraphicsContext.restoreGraphicsState()
        return rep
    }

    static func save(_ rep: NSBitmapImageRep, _ path: String) {
        let url = URL(fileURLWithPath: path)
        try! FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try! rep.representation(using: .png, properties: [:])!.write(to: url)
    }

    static func rubik(_ size: CGFloat, _ weight: CGFloat) -> CTFont {
        let desc = CTFontDescriptorCreateWithAttributes([
            kCTFontFamilyNameAttribute: "Rubik",
            kCTFontVariationAttribute: [0x77676874: weight],   // 'wght'
        ] as CFDictionary)
        return CTFontCreateWithFontDescriptor(desc, size, nil)
    }

    static func text(_ ctx: CGContext, _ s: String, _ font: CTFont, _ color: CGColor, x: CGFloat, baseline y: CGFloat,
                     align: CGFloat = 0, kern: CGFloat = 0) {
        let attr = NSAttributedString(string: s, attributes: [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): color,
            NSAttributedString.Key(kCTKernAttributeName as String): kern,
        ])
        let line = CTLineCreateWithAttributedString(attr)
        let width = CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
        ctx.textPosition = CGPoint(x: x - width * align, y: y)
        CTLineDraw(line, ctx)
    }

    static func icon(_ ctx: CGContext, in r: CGRect, shadow: Bool = false) {
        ctx.saveGState()
        if shadow { ctx.setShadow(offset: CGSize(width: 0, height: -r.width * 0.04), blur: r.width * 0.12, color: hex(0x000000, 0.5)) }
        ctx.interpolationQuality = .high
        ctx.draw(AppIcon.bitmap(pixels: Int(r.width * 3), inset: 0).cgImage!, in: r)
        ctx.restoreGState()
    }

    /// 16/32/64/128 px at actual pixels, on dark and light.
    static func smallSizes(_ path: String) {
        let sizes = [16, 32, 64, 128], gap: CGFloat = 40
        let half = CGFloat(sizes.reduce(0, +)) + gap * CGFloat(sizes.count + 1)
        let W = Int(half * 2), H = 220
        save(render(W, H) { ctx in
            ctx.setFillColor(ink); ctx.fill(CGRect(x: 0, y: 0, width: half, height: CGFloat(H)))
            ctx.setFillColor(hex(0xF4F6FA)); ctx.fill(CGRect(x: half, y: 0, width: half, height: CGFloat(H)))
            ctx.interpolationQuality = .none
            for side in 0..<2 {
                var x = CGFloat(side) * half + gap
                for px in sizes {
                    ctx.draw(AppIcon.bitmap(pixels: px, inset: 0).cgImage!,
                             in: CGRect(x: x, y: ((CGFloat(H) - CGFloat(px)) / 2).rounded(), width: CGFloat(px), height: CGFloat(px)))
                    x += CGFloat(px) + gap
                }
            }
        }, path)
    }

    static func lockup(dark: Bool, _ path: String) {
        let W = 1600, H = 520, s: CGFloat = 260
        save(render(W, H) { ctx in
            ctx.setFillColor(dark ? ink : white); ctx.fill(CGRect(x: 0, y: 0, width: W, height: H))
            icon(ctx, in: CGRect(x: 150, y: (CGFloat(H) - s) / 2, width: s, height: s))
            let tx: CGFloat = 150 + s + 70
            text(ctx, "ShareIt", rubik(168, 600), dark ? white : ink, x: tx, baseline: CGFloat(H) / 2 - 6, kern: -3)
            text(ctx, "Files between your Mac and Android", rubik(40, 400), dark ? muted : hex(0x5B6170),
                 x: tx + 6, baseline: CGFloat(H) / 2 - 80)
        }, path)
    }

    static func socialCard(_ path: String) {
        save(render(1200, 630) { ctx in
            ctx.setFillColor(ink); ctx.fill(CGRect(x: 0, y: 0, width: 1200, height: 630))
            let s: CGFloat = 220
            icon(ctx, in: CGRect(x: (1200 - s) / 2, y: 290, width: s, height: s), shadow: true)
            text(ctx, "ShareIt", rubik(92, 600), white, x: 600, baseline: 170, align: 0.5, kern: -1.5)
            text(ctx, "Files between your Mac and Android, over Wi-Fi", rubik(30, 400), muted, x: 600, baseline: 112, align: 0.5)
        }, path)
    }
}
