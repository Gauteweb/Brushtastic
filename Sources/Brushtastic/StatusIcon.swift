import AppKit

/// Menu bar icon: the motif from `ikon.svg` (an open circle stroke with the pointer where the
/// stroke ends), drawn as a template image so macOS tints it for light and dark menu bars.
enum StatusIcon {
    static func image(active: Bool) -> NSImage {
        let size: CGFloat = 18
        // Flipped, so the coordinates below are the ones in ikon.svg (1024 box, y down).
        let image = NSImage(size: NSSize(width: size, height: size), flipped: true) { _ in
            // The motif spans roughly 800 units around (512, 580); the app icon's background is left out.
            let scale = size / 800
            let transform = NSAffineTransform()
            transform.scale(by: scale)
            transform.translateX(by: 400 - 512, yBy: 400 - 580)
            transform.concat()

            let center = NSPoint(x: 512, y: 512)
            NSColor.black.setStroke()
            NSColor.black.setFill()

            let arc = NSBezierPath()
            arc.appendArc(withCenter: center, radius: 290, startAngle: 105, endAngle: 338)
            // ikon.svg uses 34; that is under one pixel at menu bar size.
            arc.lineWidth = 72
            arc.lineCapStyle = .round
            arc.stroke()

            if active {
                NSBezierPath(ovalIn: NSRect(x: center.x - 110, y: center.y - 110, width: 220, height: 220)).fill()
            }

            // Pointer outline from ikon.svg, enlarged so it stays legible at 18 pt.
            let pointer = NSBezierPath()
            let points: [NSPoint] = [NSPoint(x: 0, y: 150), NSPoint(x: 34, y: 120), NSPoint(x: 57, y: 172),
                                     NSPoint(x: 84, y: 161), NSPoint(x: 61, y: 110), NSPoint(x: 106, y: 104)]
            pointer.move(to: .zero)
            points.forEach(pointer.line(to:))
            pointer.close()
            let place = NSAffineTransform()
            place.translateX(by: 540, yBy: 640)
            place.rotate(byDegrees: -8)
            place.scale(by: 2.1)
            pointer.transform(using: place as AffineTransform)
            pointer.fill()
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "Brushtastic"
        return image
    }
}
