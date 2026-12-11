import AppKit

/// Monochrome Kaaba for the menu bar: a cube seen from slightly above, with
/// the kiswah's band cut out across both sides. Template image, so macOS tints
/// it for light/dark menu bars like the system icons.
enum KaabaIcon {
    static let image: NSImage = {
        let size = NSSize(width: 16, height: 16)
        let image = NSImage(size: size, flipped: false) { _ in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }

            // Cube corners (y up).
            let top = CGPoint(x: 8, y: 15.5)
            let left = CGPoint(x: 1.5, y: 12.2)
            let center = CGPoint(x: 8, y: 9)
            let right = CGPoint(x: 14.5, y: 12.2)
            let leftBottom = CGPoint(x: 1.5, y: 3.7)
            let centerBottom = CGPoint(x: 8, y: 0.5)
            let rightBottom = CGPoint(x: 14.5, y: 3.7)

            func face(_ points: [CGPoint], alpha: CGFloat) {
                ctx.beginPath()
                ctx.addLines(between: points)
                ctx.closePath()
                ctx.setFillColor(NSColor.black.withAlphaComponent(alpha).cgColor)
                ctx.fillPath()
            }

            // Shading through alpha keeps the 3D read in a single tint.
            face([top, left, center, right], alpha: 0.45)          // roof
            face([left, center, centerBottom, leftBottom], alpha: 1) // left side
            face([center, right, rightBottom, centerBottom], alpha: 0.8) // right side

            // Band (hizam): a gap parallel to the top edges, ~1/4 down the sides.
            let drop: CGFloat = 2.6
            let thickness: CGFloat = 1.1
            ctx.setBlendMode(.clear)
            for (a, b) in [(left, center), (center, right)] {
                ctx.beginPath()
                ctx.addLines(between: [
                    CGPoint(x: a.x, y: a.y - drop),
                    CGPoint(x: b.x, y: b.y - drop),
                    CGPoint(x: b.x, y: b.y - drop - thickness),
                    CGPoint(x: a.x, y: a.y - drop - thickness),
                ])
                ctx.closePath()
                ctx.fillPath()
            }

            // Thin edge between the two sides so the corner stays visible.
            ctx.setBlendMode(.clear)
            ctx.setLineWidth(0.6)
            ctx.move(to: CGPoint(x: center.x, y: center.y - 0.2))
            ctx.addLine(to: CGPoint(x: centerBottom.x, y: centerBottom.y + 0.2))
            ctx.strokePath()
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "Prayer times"
        return image
    }()
}
