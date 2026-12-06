import AppKit

/// Single source of truth for the ShareIt "Waves" icon: a file broadcasting both ways, on a softly lit
/// electric-blue tile. Used for the .icns and Android launcher/logo PNGs (scripts/make_icon.swift), the
/// popover header, the phone web page / favicon, and the brand board (brand/tools/render.swift).
enum AppIcon {
    // Tile: deeper blue with soft light from the top.
    static let tileDeep = CGColor(srgbRed: 0.173, green: 0.384, blue: 0.890, alpha: 1)    // #2C62E3
    static let tileMid = CGColor(srgbRed: 0.298, green: 0.553, blue: 1.000, alpha: 1)     // #4C8DFF
    static let tileLight = CGColor(srgbRed: 0.463, green: 0.690, blue: 1.000, alpha: 1)   // #76B0FF
    // Mark
    static let paper = CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1)
    static let fold = CGColor(srgbRed: 0.812, green: 0.878, blue: 1.000, alpha: 1)        // #CFE0FF
    static let shadow = CGColor(srgbRed: 0.04, green: 0.13, blue: 0.44, alpha: 0.35)

    /// Wave radii (tile units) and their resting opacity. Line width is 0.05 tile; each arc spans ±0.6 rad.
    static let waves: [(radius: CGFloat, alpha: CGFloat)] = [(0.24, 0.85), (0.34, 0.5)]
    static let waveWidth: CGFloat = 0.05, waveSpan: CGFloat = 0.6

    /// Full icon: tile + mark. `inset` is the transparent margin (0.1 = macOS icon grid; 0 fills the canvas).
    static func bitmap(pixels px: Int, inset insetFraction: CGFloat = 0.1, waves: Bool = true) -> NSBitmapImageRep {
        render(pixels: px) { ctx, s in
            let inset = s * insetFraction
            let body = CGRect(x: inset, y: inset, width: s - 2 * inset, height: s - 2 * inset)
            let tile = CGPath(roundedRect: body, cornerWidth: body.width * 0.225, cornerHeight: body.width * 0.225, transform: nil)
            ctx.saveGState()
            if insetFraction > 0 {   // standard macOS icon drop shadow
                ctx.setShadow(offset: CGSize(width: 0, height: -s * 0.01), blur: s * 0.025,
                              color: CGColor(gray: 0, alpha: 0.3))
            }
            ctx.addPath(tile); ctx.setFillColor(tileDeep); ctx.fillPath()
            ctx.restoreGState()
            ctx.saveGState()
            ctx.addPath(tile); ctx.clip()
            drawLight(ctx, in: body)
            ctx.restoreGState()
            drawMark(ctx, in: body, waves: waves)
        }
    }

    /// Android adaptive-icon background: the lit tile, full bleed, aligned with the 72dp visible area.
    static func adaptiveBackground(pixels px: Int) -> NSBitmapImageRep {
        render(pixels: px) { ctx, s in
            ctx.setFillColor(tileDeep); ctx.fill(CGRect(x: 0, y: 0, width: s, height: s))
            drawLight(ctx, in: visibleArea(s))
        }
    }

    /// Android adaptive-icon foreground: the mark only, inside the 72dp visible area of the 108dp layer.
    static func adaptiveForeground(pixels px: Int) -> NSBitmapImageRep {
        render(pixels: px) { ctx, s in drawMark(ctx, in: visibleArea(s)) }
    }

    /// Mark alone in one colour (template glyph for menu bars, notifications, themed icons).
    static func glyph(pixels px: Int, color: CGColor = CGColor(gray: 0, alpha: 1)) -> NSBitmapImageRep {
        render(pixels: px) { ctx, s in
            let b = CGRect(x: -s * 0.12, y: -s * 0.12, width: s * 1.24, height: s * 1.24)   // the mark spans ~68% of a tile
            drawMark(ctx, in: b, mono: color)
        }
    }

    private static func visibleArea(_ s: CGFloat) -> CGRect {
        let v = s * 72 / 108
        return CGRect(x: (s - v) / 2, y: (s - v) / 2, width: v, height: v)
    }

    private static func drawLight(_ ctx: CGContext, in body: CGRect) {
        let c = CGPoint(x: body.midX, y: body.maxY - body.width * 0.22)
        let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                           colors: [tileLight, tileMid, tileDeep] as CFArray, locations: [0, 0.5, 1])!
        ctx.drawRadialGradient(g, startCenter: c, startRadius: 0, endCenter: c, endRadius: body.width,
                               options: [.drawsAfterEndLocation])
    }

    /// Waves on both sides of a document. Geometry in tile units (0…1, y from the top).
    private static func drawMark(_ ctx: CGContext, in body: CGRect, mono: CGColor? = nil, waves: Bool = true) {
        let w = body.width
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: body.minX + x * w, y: body.maxY - y * w) }
        let center = p(0.5, 0.5)

        // Waves: inner pair stronger, outer pair fainter.
        for (r, alpha) in waves ? Self.waves : [] {
            for side in [CGFloat.pi, 0] {
                let arc = CGMutablePath()
                arc.addArc(center: center, radius: r * w, startAngle: side - waveSpan, endAngle: side + waveSpan, clockwise: false)
                ctx.addPath(arc)
                ctx.setStrokeColor(mono ?? paper.copy(alpha: alpha)!)
                ctx.setLineWidth(w * waveWidth); ctx.setLineCap(.round)
                ctx.strokePath()
            }
        }

        // Document with a folded corner, lifted with a soft shadow.
        let x: CGFloat = 0.40, y: CGFloat = 0.36, dw: CGFloat = 0.20, dh: CGFloat = 0.28
        let c = dw * 0.32, r = dw * 0.12
        let doc = CGMutablePath()
        doc.move(to: p(x + dw - c, y))
        doc.addArc(tangent1End: p(x, y), tangent2End: p(x, y + dh), radius: r * w)
        doc.addArc(tangent1End: p(x, y + dh), tangent2End: p(x + dw, y + dh), radius: r * w)
        doc.addArc(tangent1End: p(x + dw, y + dh), tangent2End: p(x + dw, y + c), radius: r * w)
        doc.addLine(to: p(x + dw, y + c)); doc.closeSubpath()
        let flap = CGMutablePath()
        flap.move(to: p(x + dw - c, y)); flap.addLine(to: p(x + dw - c, y + c * 0.8))
        flap.addQuadCurve(to: p(x + dw - c * 0.8, y + c), control: p(x + dw - c, y + c))
        flap.addLine(to: p(x + dw, y + c)); flap.closeSubpath()

        ctx.saveGState()
        if mono == nil {
            ctx.setShadow(offset: CGSize(width: 0, height: -w * 0.025), blur: w * 0.06, color: shadow)
        }
        ctx.beginTransparencyLayer(auxiliaryInfo: nil)
        ctx.addPath(doc); ctx.setFillColor(mono ?? paper); ctx.fillPath()
        if mono == nil {
            ctx.addPath(flap); ctx.setFillColor(fold); ctx.fillPath()
        } else {
            ctx.addPath(flap); ctx.setFillColor(mono!); ctx.fillPath()
        }
        ctx.endTransparencyLayer()
        ctx.restoreGState()
    }

    private static func render(pixels px: Int, draw: (CGContext, CGFloat) -> Void) -> NSBitmapImageRep {
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8,
                                   samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                   colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        draw(NSGraphicsContext.current!.cgContext, CGFloat(px))
        return rep
    }

    static func png(pixels: Int, inset: CGFloat = 0.1, waves: Bool = true) -> Data {
        bitmap(pixels: pixels, inset: inset, waves: waves).representation(using: .png, properties: [:])!
    }

    static func image(points: CGFloat, inset: CGFloat = 0, waves: Bool = true) -> NSImage {
        let img = NSImage(size: NSSize(width: points, height: points))
        img.addRepresentation(bitmap(pixels: Int(points * 3), inset: inset, waves: waves))
        return img
    }
}
