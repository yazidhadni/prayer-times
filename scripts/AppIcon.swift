// Draws the app icon (Kaaba under a night sky) as vectors and writes a full
// macOS iconset, 16 to 1024 px, each size rendered from scratch so nothing is upscaled.
// Usage: make icon  (compiles this file with swiftc, then runs iconutil)
import AppKit
import ImageIO
import UniformTypeIdentifiers

func rgb(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(
        srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
        green: CGFloat((hex >> 8) & 0xFF) / 255,
        blue: CGFloat(hex & 0xFF) / 255,
        alpha: alpha)
}

let space = CGColorSpace(name: CGColorSpace.sRGB)!

func gradient(_ colors: [CGColor], _ locations: [CGFloat]? = nil) -> CGGradient {
    CGGradient(colorsSpace: space, colors: colors as CFArray, locations: locations)!
}

func polygon(_ points: [CGPoint]) -> CGPath {
    let path = CGMutablePath()
    path.addLines(between: points)
    path.closeSubpath()
    return path
}

/// Fills `path` with a linear gradient running from `start` to `end`.
func fill(_ ctx: CGContext, _ path: CGPath, _ g: CGGradient, from start: CGPoint, to end: CGPoint) {
    ctx.saveGState()
    ctx.addPath(path)
    ctx.clip()
    ctx.drawLinearGradient(g, start: start, end: end, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    ctx.restoreGState()
}

/// Draws in a 1024 x 1024 space, y up.
func drawIcon(_ ctx: CGContext) {
    // Background tile on Apple's macOS grid: 824 pt square, 100 pt margin.
    let tileRect = CGRect(x: 100, y: 100, width: 824, height: 824)
    let tile = CGPath(roundedRect: tileRect, cornerWidth: 185, cornerHeight: 185, transform: nil)

    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -10), blur: 24, color: rgb(0x000000, 0.35))
    ctx.addPath(tile)
    ctx.setFillColor(rgb(0x0C1B2E))
    ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(tile)
    ctx.clip()

    // Night sky.
    ctx.drawLinearGradient(
        gradient([rgb(0x24456E), rgb(0x112640), rgb(0x0A1626)], [0, 0.55, 1]),
        start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 100), options: [])

    // Warm glow behind the Kaaba.
    ctx.drawRadialGradient(
        gradient([rgb(0xE8B95A, 0.30), rgb(0xE8B95A, 0)]),
        startCenter: CGPoint(x: 512, y: 520), startRadius: 0,
        endCenter: CGPoint(x: 512, y: 520), endRadius: 420, options: [])

    // Stars.
    ctx.setFillColor(rgb(0xFFFFFF, 0.75))
    for (x, y, r) in [(250.0, 800.0, 7.0), (330, 870, 4.5), (190, 690, 4), (420, 835, 3.5),
                      (610, 875, 4), (860, 620, 3.5), (165, 600, 3)] {
        ctx.fillEllipse(in: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r))
    }

    // Crescent: a disc minus an offset disc, clipped to the first.
    let moon = CGRect(x: 725, y: 750, width: 110, height: 110)
    ctx.saveGState()
    ctx.addEllipse(in: moon)
    ctx.clip()
    ctx.addEllipse(in: moon)
    ctx.addEllipse(in: moon.offsetBy(dx: 32, dy: 20))
    ctx.setFillColor(rgb(0xF2CF7A))
    ctx.fillPath(using: .evenOdd)
    ctx.restoreGState()

    // Marble floor (mataf) and the Kaaba's shadow on it.
    ctx.drawRadialGradient(
        gradient([rgb(0xFFFFFF, 0.16), rgb(0xFFFFFF, 0)]),
        startCenter: CGPoint(x: 512, y: 330), startRadius: 0,
        endCenter: CGPoint(x: 512, y: 330), endRadius: 400, options: [])
    ctx.saveGState()
    ctx.translateBy(x: 512, y: 345)
    ctx.scaleBy(x: 1, y: 0.34)
    ctx.drawRadialGradient(
        gradient([rgb(0x000000, 0.55), rgb(0x000000, 0)]),
        startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: 360, options: [])
    ctx.restoreGState()

    // Cube corners, seen from slightly above.
    let w: CGFloat = 232, slope: CGFloat = 100, h: CGFloat = 300
    let midY: CGFloat = 690 // height of the left and right top corners
    let top = CGPoint(x: 512, y: midY + slope)
    let left = CGPoint(x: 512 - w, y: midY)
    let center = CGPoint(x: 512, y: midY - slope)
    let right = CGPoint(x: 512 + w, y: midY)
    func down(_ p: CGPoint, _ d: CGFloat) -> CGPoint { CGPoint(x: p.x, y: p.y - d) }
    let leftBottom = down(left, h), centerBottom = down(center, h), rightBottom = down(right, h)

    let leftFace = polygon([left, center, centerBottom, leftBottom])
    let rightFace = polygon([center, right, rightBottom, centerBottom])
    let roof = polygon([top, left, center, right])

    // Black kiswah: light from the upper left, so the left side is a touch brighter.
    fill(ctx, leftFace, gradient([rgb(0x2C2C2E), rgb(0x141415)]), from: left, to: centerBottom)
    fill(ctx, rightFace, gradient([rgb(0x19191A), rgb(0x070708)]), from: center, to: rightBottom)
    fill(ctx, roof, gradient([rgb(0x4A4A4D), rgb(0x2A2A2C)]), from: top, to: center)

    // Gold band (hizam), parallel to the top edges.
    let gold = gradient([rgb(0xF6DC8E), rgb(0xD9A93E), rgb(0xA9771F)], [0, 0.5, 1])
    let bandDrop: CGFloat = 62, bandHeight: CGFloat = 34
    for (a, b, lit) in [(left, center, true), (center, right, false)] {
        let band = polygon([down(a, bandDrop), down(b, bandDrop),
                            down(b, bandDrop + bandHeight), down(a, bandDrop + bandHeight)])
        ctx.saveGState()
        if !lit { ctx.setAlpha(0.82) }
        // Run the gradient across the band (perpendicular to it), not straight down.
        let dx = b.x - a.x, dy = b.y - a.y, length = (dx * dx + dy * dy).squareRoot()
        let across = bandHeight * abs(dx) / length
        let start = CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2 - bandDrop)
        let normal = CGPoint(x: dy / length * (dx > 0 ? 1 : -1), y: -abs(dx) / length)
        fill(ctx, band, gold, from: start,
             to: CGPoint(x: start.x + normal.x * across, y: start.y + normal.y * across))
        ctx.restoreGState()
    }

    // Golden door on the right side, raised above the floor.
    func onRightFace(_ t: CGFloat, _ height: CGFloat) -> CGPoint {
        CGPoint(x: centerBottom.x + t * (rightBottom.x - centerBottom.x),
                y: centerBottom.y + t * (rightBottom.y - centerBottom.y) + height)
    }
    let door = polygon([onRightFace(0.30, 55), onRightFace(0.56, 55),
                        onRightFace(0.56, 165), onRightFace(0.30, 165)])
    ctx.saveGState()
    ctx.setAlpha(0.85)
    fill(ctx, door, gold, from: onRightFace(0.30, 165), to: onRightFace(0.56, 55))
    ctx.restoreGState()

    // Soft highlight on the front edge and the roof's front edges.
    ctx.setLineCap(.round)
    ctx.setStrokeColor(rgb(0xFFFFFF, 0.10))
    ctx.setLineWidth(3)
    ctx.move(to: center)
    ctx.addLine(to: centerBottom)
    ctx.strokePath()
    ctx.setStrokeColor(rgb(0xFFFFFF, 0.14))
    ctx.addLines(between: [left, center, right])
    ctx.strokePath()

    ctx.restoreGState()
}

func render(pixels: Int, to url: URL) {
    let ctx = CGContext(
        data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
        space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.interpolationQuality = .high
    ctx.setShouldAntialias(true)
    let scale = CGFloat(pixels) / 1024
    ctx.scaleBy(x: scale, y: scale)
    drawIcon(ctx)
    let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, ctx.makeImage()!, nil)
    guard CGImageDestinationFinalize(dest) else { fatalError("could not write \(url.path)") }
}

let outDir = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "AppIcon.iconset")
try FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)
for base in [16, 32, 128, 256, 512] {
    render(pixels: base, to: outDir.appendingPathComponent("icon_\(base)x\(base).png"))
    render(pixels: base * 2, to: outDir.appendingPathComponent("icon_\(base)x\(base)@2x.png"))
}
print("Wrote \(outDir.path)")
