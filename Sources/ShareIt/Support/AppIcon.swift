import AppKit

/// Single source of truth for the ShareIt icon. Used for the .icns (scripts/make_icon.swift),
/// the popover header and the phone web page / favicon.
enum AppIcon {
    private static let green = NSColor(red: 0.24, green: 0.86, blue: 0.59, alpha: 1)
    private static let blue = NSColor(red: 0.30, green: 0.55, blue: 1.0, alpha: 1)

    /// Full-colour icon. `inset` is the transparent margin (0.1 matches the macOS icon grid; 0 fills the canvas).
    static func bitmap(pixels px: Int, inset insetFraction: CGFloat = 0.1) -> NSBitmapImageRep {
        let s = CGFloat(px)
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8,
                                   samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                   colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        let ctx = NSGraphicsContext.current!.cgContext

        let inset = s * insetFraction
        let body = CGRect(x: inset, y: inset, width: s - 2 * inset, height: s - 2 * inset)
        let path = CGPath(roundedRect: body, cornerWidth: body.width * 0.225, cornerHeight: body.width * 0.225, transform: nil)

        ctx.saveGState()
        if insetFraction > 0 {
            ctx.setShadow(offset: CGSize(width: 0, height: -s * 0.012), blur: s * 0.03,
                          color: NSColor.black.withAlphaComponent(0.45).cgColor)
        }
        ctx.addPath(path)
        ctx.setFillColor(NSColor(red: 0.07, green: 0.08, blue: 0.10, alpha: 1).cgColor)
        ctx.fillPath()
        ctx.restoreGState()

        ctx.saveGState()
        ctx.addPath(path); ctx.clip()
        let glow = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                              colors: [blue.withAlphaComponent(0.28).cgColor, NSColor.clear.cgColor] as CFArray,
                              locations: [0, 1])!
        let top = CGPoint(x: s / 2, y: body.minY + body.height * 0.94)
        ctx.drawRadialGradient(glow, startCenter: top, startRadius: 0, endCenter: top, endRadius: body.width * 0.85, options: [])
        ctx.restoreGState()

        ctx.saveGState()
        ctx.addPath(arrows(in: body))
        ctx.setLineWidth(body.width * 0.075); ctx.setLineCap(.round); ctx.setLineJoin(.round)
        ctx.replacePathWithStrokedPath(); ctx.clip()
        let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                              colors: [green.cgColor, blue.cgColor] as CFArray, locations: [0, 1])!
        ctx.drawLinearGradient(grad, start: CGPoint(x: body.minX, y: body.maxY),
                               end: CGPoint(x: body.maxX, y: body.minY), options: [])
        ctx.restoreGState()
        return rep
    }

    static func png(pixels: Int, inset: CGFloat = 0.1) -> Data {
        bitmap(pixels: pixels, inset: inset).representation(using: .png, properties: [:])!
    }

    static func image(points: CGFloat, inset: CGFloat = 0) -> NSImage {
        let img = NSImage(size: NSSize(width: points, height: points))
        img.addRepresentation(bitmap(pixels: Int(points * 3), inset: inset))
        return img
    }

    /// Up arrow on the left, down arrow on the right.
    private static func arrows(in body: CGRect) -> CGPath {
        let w = body.width, cx = body.midX, cy = body.midY
        let a = w * 0.13, gap = w * 0.115, len = w * 0.25
        let p = CGMutablePath()
        p.move(to: CGPoint(x: cx - gap, y: cy - len)); p.addLine(to: CGPoint(x: cx - gap, y: cy + len))
        p.move(to: CGPoint(x: cx - gap - a, y: cy + len - a)); p.addLine(to: CGPoint(x: cx - gap, y: cy + len))
        p.addLine(to: CGPoint(x: cx - gap + a, y: cy + len - a))
        p.move(to: CGPoint(x: cx + gap, y: cy + len)); p.addLine(to: CGPoint(x: cx + gap, y: cy - len))
        p.move(to: CGPoint(x: cx + gap - a, y: cy - len + a)); p.addLine(to: CGPoint(x: cx + gap, y: cy - len))
        p.addLine(to: CGPoint(x: cx + gap + a, y: cy - len + a))
        return p
    }
}
