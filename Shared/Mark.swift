import AppKit

/// The Dextra mark: a letter D with one menu row sliding out to the right.
/// Every icon uses these outlines, `docs/icon.swift` included. They are symmetric, so a flipped canvas is fine.
enum Mark {
    /// Stands in for a system symbol name where a menu entry needs the mark.
    static let symbol = "dextra"
    /// Width for a height of 1.
    static let aspect = 0.93

    static func letter(_ size: CGFloat) -> CGPath {
        let bowl = CGMutablePath()
        let width = size * 0.82, corner = size * 0.07
        bowl.move(to: CGPoint(x: 0, y: size / 2))
        bowl.addArc(tangent1End: .zero, tangent2End: CGPoint(x: width, y: 0), radius: corner)
        bowl.addArc(center: CGPoint(x: width - size / 2, y: size / 2), radius: size / 2, startAngle: -.pi / 2, endAngle: .pi / 2, clockwise: false)
        bowl.addArc(tangent1End: CGPoint(x: 0, y: size), tangent2End: CGPoint(x: 0, y: size / 2), radius: corner)
        bowl.closeSubpath()
        let slot = CGRect(x: size * 0.235, y: size * 0.295, width: size, height: size * 0.41)
        return bowl.subtracting(CGPath(roundedRect: slot, cornerWidth: size * 0.13, cornerHeight: size * 0.13, transform: nil))
    }

    static func row(_ size: CGFloat) -> CGPath {
        let height = size * 0.25
        return CGPath(roundedRect: CGRect(x: size * 0.325, y: (size - height) / 2, width: size * 0.605, height: height),
                      cornerWidth: height / 2, cornerHeight: height / 2, transform: nil)
    }

    /// One color. macOS tints it to match the menu or bar it sits in.
    static func template(_ height: CGFloat, in side: CGFloat) -> NSImage {
        let image = NSImage.bitmap(side) { context in
            context.translateBy(x: (side - height * aspect) / 2, y: (side - height) / 2)
            context.addPath(letter(height))
            context.addPath(row(height))
            context.fillPath()
        }
        image.isTemplate = true
        return image
    }
}

extension NSImage {
    /// A small square bitmap at double resolution. Finder receives a copy of every menu image, so it stays light.
    static func bitmap(_ side: CGFloat, draw: (CGContext) -> Void) -> NSImage {
        let size = NSSize(width: side, height: side)
        let image = NSImage(size: size)
        guard let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(side * 2), pixelsHigh: Int(side * 2), bitsPerSample: 8,
                                            samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return image }
        bitmap.size = size
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        if let context = NSGraphicsContext.current?.cgContext { draw(context) }
        image.addRepresentation(bitmap)
        return image
    }
}
