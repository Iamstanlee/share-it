import AppKit

/// Single source of truth for the ShareIt icon: a folded white paper plane on an electric-blue tile.
/// Used for the .icns and Android launcher/logo PNGs (scripts/make_icon.swift), the popover header and
/// the phone web page / favicon.
enum AppIcon {
    // Tile
    private static let blueTop = NSColor(red: 0.322, green: 0.580, blue: 1.000, alpha: 1)      // #5294FF
    private static let blueBottom = NSColor(red: 0.255, green: 0.502, blue: 0.976, alpha: 1)   // #4180F9
    // Paper faces, lit from the top right
    private static let wingTop = NSColor.white
    private static let wingLow = NSColor(red: 0.871, green: 0.910, blue: 0.988, alpha: 1)      // #DEE8FC
    private static let keel = NSColor(red: 0.690, green: 0.776, blue: 0.945, alpha: 1)         // #B0C6F1
    private static let shadow = NSColor(red: 0.04, green: 0.13, blue: 0.42, alpha: 0.38)

    /// Plane corners in tile units (0…1, y measured from the top).
    static let nose = CGPoint(x: 0.79, y: 0.21)
    static let wingTip = CGPoint(x: 0.17, y: 0.47)
    static let fold = CGPoint(x: 0.43, y: 0.56)
    static let keelTip = CGPoint(x: 0.48, y: 0.70)
    static let tail = CGPoint(x: 0.57, y: 0.83)

    /// Full icon: tile + plane. `inset` is the transparent margin (0.1 = macOS icon grid; 0 fills the canvas).
    static func bitmap(pixels px: Int, inset insetFraction: CGFloat = 0.1) -> NSBitmapImageRep {
        render(pixels: px) { ctx, s in
            let inset = s * insetFraction
            let body = CGRect(x: inset, y: inset, width: s - 2 * inset, height: s - 2 * inset)
            let tile = CGPath(roundedRect: body, cornerWidth: body.width * 0.225, cornerHeight: body.width * 0.225, transform: nil)

            ctx.saveGState()
            if insetFraction > 0 {   // standard macOS icon drop shadow
                ctx.setShadow(offset: CGSize(width: 0, height: -s * 0.01), blur: s * 0.025,
                              color: NSColor.black.withAlphaComponent(0.3).cgColor)
            }
            ctx.addPath(tile)
            ctx.setFillColor(blueBottom.cgColor)
            ctx.fillPath()
            ctx.restoreGState()

            // Very gentle top-to-bottom shade so the tile isn't a dead flat swatch.
            ctx.saveGState()
            ctx.addPath(tile); ctx.clip()
            let shade = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                   colors: [blueTop.cgColor, blueBottom.cgColor] as CFArray, locations: [0, 1])!
            ctx.drawLinearGradient(shade, start: CGPoint(x: 0, y: body.maxY), end: CGPoint(x: 0, y: body.minY), options: [])
            ctx.restoreGState()

            drawPlane(ctx, in: body)
        }
    }

    /// Android adaptive-icon foreground: plane only, sized to the 72dp visible area of the 108dp layer.
    static func adaptiveForeground(pixels px: Int) -> NSBitmapImageRep {
        render(pixels: px) { ctx, s in
            let visible = s * 72 / 108
            drawPlane(ctx, in: CGRect(x: (s - visible) / 2, y: (s - visible) / 2, width: visible, height: visible))
        }
    }

    private static func drawPlane(_ ctx: CGContext, in body: CGRect) {
        let w = body.width
        func p(_ u: CGPoint) -> CGPoint { CGPoint(x: body.minX + u.x * w, y: body.maxY - u.y * w) }

        // Dashed flight trail behind the plane.
        ctx.saveGState()
        let trail = CGMutablePath()
        trail.move(to: p(CGPoint(x: 0.15, y: 0.86)))
        trail.addQuadCurve(to: p(CGPoint(x: 0.37, y: 0.68)), control: p(CGPoint(x: 0.19, y: 0.67)))
        ctx.addPath(trail)
        ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.55).cgColor)
        ctx.setLineWidth(w * 0.024)
        ctx.setLineCap(.round)
        ctx.setLineDash(phase: 0, lengths: [w * 0.04, w * 0.045])
        ctx.strokePath()
        ctx.restoreGState()

        // Plane faces, composited in one layer so they cast a single soft shadow.
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: -w * 0.012, height: -w * 0.03), blur: w * 0.06, color: shadow.cgColor)
        ctx.beginTransparencyLayer(auxiliaryInfo: nil)
        func face(_ pts: [CGPoint], _ color: NSColor) {
            let path = CGMutablePath()
            path.addLines(between: pts.map(p))
            path.closeSubpath()
            ctx.addPath(path)
            ctx.setFillColor(color.cgColor)
            ctx.setStrokeColor(color.cgColor)
            ctx.setLineWidth(w * 0.02)     // rounds the corners and hides seams
            ctx.setLineJoin(.round)
            ctx.drawPath(using: .fillStroke)
        }
        face([nose, fold, keelTip], keel)          // inner crease (darkest)
        face([nose, keelTip, tail], wingLow)       // lower wing
        face([nose, wingTip, fold], wingTop)       // upper wing (brightest, on top)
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

    static func png(pixels: Int, inset: CGFloat = 0.1) -> Data {
        bitmap(pixels: pixels, inset: inset).representation(using: .png, properties: [:])!
    }

    static func image(points: CGFloat, inset: CGFloat = 0) -> NSImage {
        let img = NSImage(size: NSSize(width: points, height: points))
        img.addRepresentation(bitmap(pixels: Int(points * 3), inset: inset))
        return img
    }
}
