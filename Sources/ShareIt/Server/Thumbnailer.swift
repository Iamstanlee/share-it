import AppKit
import QuickLookThumbnailing

/// Quick Look thumbnails, used by the menu lists and served to the phone (`/api/thumb/<id>`).
enum Thumbnailer {
    /// Real content previews only (photos, videos, PDFs, documents…). Returns nil for files that
    /// would only get a generic icon, so callers can fall back to their own type badge.
    static func jpeg(for url: URL, pixels: CGFloat = 192, completion: @escaping (Data?) -> Void) {
        let request = QLThumbnailGenerator.Request(fileAt: url, size: CGSize(width: pixels, height: pixels),
                                                   scale: 1, representationTypes: .thumbnail)
        QLThumbnailGenerator.shared.generateBestRepresentation(for: request) { rep, _ in
            guard let cg = rep?.cgImage else { completion(nil); return }
            completion(flattenedJPEG(cg))
        }
    }

    /// JPEG has no alpha: draw onto the app's surface colour so transparent images don't turn black.
    private static func flattenedJPEG(_ image: CGImage) -> Data? {
        let w = image.width, h = image.height
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        ctx.setFillColor(CGColor(red: 0.086, green: 0.098, blue: 0.129, alpha: 1))   // #161921
        ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        guard let flat = ctx.makeImage() else { return nil }
        return NSBitmapImageRep(cgImage: flat).representation(using: .jpeg, properties: [.compressionFactor: 0.8])
    }

    /// Thumbnail if Quick Look has one, otherwise the Finder icon. Second value: true if it's a real preview.
    static func image(for url: URL, points: CGFloat, scale: CGFloat) async -> (NSImage, Bool)? {
        await withCheckedContinuation { cont in
            let request = QLThumbnailGenerator.Request(fileAt: url, size: CGSize(width: points, height: points),
                                                       scale: scale, representationTypes: .all)
            QLThumbnailGenerator.shared.generateBestRepresentation(for: request) { rep, _ in
                guard let rep else { cont.resume(returning: nil); return }
                cont.resume(returning: (rep.nsImage, rep.type == .thumbnail))
            }
        }
    }
}
