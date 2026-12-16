// Build the macOS application artwork. Run with swift Icon.swift Name.iconset or Name.icns.
import AppKit

private func color(_ rgb: Int, _ alpha: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat(rgb >> 16 & 255) / 255,
            green: CGFloat(rgb >> 8 & 255) / 255,
            blue: CGFloat(rgb & 255) / 255, alpha: alpha)
}

private func gradient(_ colors: NSColor...) -> NSGradient {
    NSGradient(colors: colors)!
}

private func shadow(_ shape: NSBezierPath, _ rgb: Int, alpha: CGFloat, y: CGFloat, blur: CGFloat,
                    scale: CGFloat, fill: NSColor) {
    NSGraphicsContext.saveGraphicsState()
    let shade = NSShadow()
    shade.shadowOffset = NSSize(width: 0, height: y * scale)
    shade.shadowBlurRadius = blur * scale
    shade.shadowColor = color(rgb, alpha)
    shade.set()
    fill.setFill()
    shape.fill()
    NSGraphicsContext.restoreGraphicsState()
}

private func tile(inset: CGFloat) -> NSBezierPath {
    let path = NSBezierPath()
    let k = (412 - inset) / 412
    func p(_ x: CGFloat, _ y: CGFloat) -> NSPoint {
        NSPoint(x: 512 + x * k, y: 512 + y * k)
    }
    path.move(to: p(0, 412))
    for n in 0..<4 {
        func rotated(_ x: CGFloat, _ y: CGFloat) -> NSPoint {
            switch n {
            case 0: return p(x, y)
            case 1: return p(y, -x)
            case 2: return p(-x, -y)
            default: return p(-y, x)
            }
        }
        path.line(to: rotated(148, 412))
        path.curve(to: rotated(353, 353), controlPoint1: rotated(250, 412), controlPoint2: rotated(306, 401))
        path.curve(to: rotated(412, 148), controlPoint1: rotated(401, 306), controlPoint2: rotated(412, 250))
        path.line(to: rotated(412, 0))
    }
    path.close()
    return path
}

private func cloud() -> NSBezierPath {
    let path = NSBezierPath()
    path.move(to: NSPoint(x: 346, y: 326))
    func arc(_ x: CGFloat, _ y: CGFloat, _ ax: CGFloat, _ ay: CGFloat, _ bx: CGFloat, _ by: CGFloat) {
        path.curve(to: NSPoint(x: x, y: y), controlPoint1: NSPoint(x: ax, y: ay), controlPoint2: NSPoint(x: bx, y: by))
    }
    arc(209, 458, 266, 326, 209, 382)
    arc(291, 580, 209, 513, 244, 562)
    arc(390, 642, 303, 627, 345, 654)
    arc(536, 727, 424, 695, 475, 727)
    arc(708, 567, 627, 727, 700, 658)
    arc(815, 448, 770, 559, 815, 510)
    arc(687, 326, 815, 380, 761, 326)
    path.close()
    return path
}

private func paint(pixels: Int, scale: CGFloat) {
    let small = pixels <= 64
    let base = tile(inset: 0)
    shadow(base, 0x011947, alpha: 0.26, y: -11, blur: 20, scale: scale, fill: color(0x0b41bf))
    gradient(color(0x88e6ff), color(0x439fff), color(0x2036cd), color(0x1229a0)).draw(in: base, angle: -72)
    let face = tile(inset: 5)
    gradient(color(0x31c9ff), color(0x1183ff), color(0x1458f4), color(0x2931dc)).draw(in: face, angle: -69)
    NSGraphicsContext.saveGraphicsState()
    face.addClip()
    gradient(color(0x8febff, 0.52), color(0x42dbff, 0.0)).draw(fromCenter: NSPoint(x: 294, y: 978), radius: 5,
                                                             toCenter: NSPoint(x: 294, y: 978), radius: 630, options: [])
    gradient(color(0x7143ed, 0.6), color(0x4038ec, 0)).draw(fromCenter: NSPoint(x: 850, y: 0), radius: 5,
                                                          toCenter: NSPoint(x: 850, y: 0), radius: 670, options: [])
    NSGraphicsContext.restoreGraphicsState()
    let rim = tile(inset: 9)
    rim.lineWidth = 3
    color(0xffffff, 0.13).setStroke()
    rim.stroke()

    NSGraphicsContext.saveGraphicsState()
    if small {
        let ctx = NSGraphicsContext.current!.cgContext
        ctx.translateBy(x: 512, y: 512)
        ctx.scaleBy(x: 1.06, y: 1.06)
        ctx.translateBy(x: -512, y: -512)
    }
    let body = cloud()
    let foot = cloud()
    foot.transform(using: AffineTransform(translationByX: 0, byY: -10))
    shadow(foot, 0x000873, alpha: 0.34, y: -34, blur: 53, scale: scale, fill: color(0x79aaf7))
    shadow(foot, 0x051882, alpha: 0.22, y: -8, blur: 14, scale: scale, fill: color(0x8fbdff))
    gradient(color(0xffffff), color(0xfafcff), color(0xd3e7ff), color(0x9abbfe)).draw(in: body, angle: -90)
    NSGraphicsContext.saveGraphicsState()
    body.addClip()
    gradient(color(0xffffff), color(0xfafdff, 0.95), color(0xf7fcff, 0.81), color(0xedf6ff, 0.0))
        .draw(fromCenter: NSPoint(x: 472, y: 643), radius: 24,
              toCenter: NSPoint(x: 472, y: 643), radius: 357, options: [.drawsBeforeStartingLocation])
    color(0xffffff, 0.68).setStroke()
    body.lineWidth = 9
    body.stroke()
    NSGraphicsContext.restoreGraphicsState()

    for sign: CGFloat in [-1, 1] {
        let w: CGFloat = small ? 83 : 73
        let cx = 512 + sign * (small ? 73 : 64)
        let rect = NSRect(x: cx - w / 2, y: small ? 386 : 393, width: w, height: small ? 201 : 187)
        let r: CGFloat = small ? 21 : 22
        let lip = NSBezierPath(roundedRect: rect.insetBy(dx: -4, dy: -5), xRadius: r + 4, yRadius: r + 4)
        gradient(color(0xadc9ef), color(0xd4e8ff), color(0xffffff)).draw(in: lip, angle: -90)
        let well = NSBezierPath(roundedRect: rect, xRadius: r, yRadius: r)
        gradient(color(0x08389e), color(0x1b74eb), color(0x2455df)).draw(in: well, angle: -90)
        NSGraphicsContext.saveGraphicsState()
        well.addClip()
        let interior = NSBezierPath(roundedRect: rect.offsetBy(dx: 1, dy: -8), xRadius: r, yRadius: r)
        gradient(color(0x175cdb), color(0x2084fb), color(0x245eea)).draw(in: interior, angle: -90)
        NSGraphicsContext.restoreGraphicsState()
    }
    NSGraphicsContext.restoreGraphicsState()
}

private func render(_ n: Int) -> Data {
    func bitmap(_ size: Int) -> NSBitmapImageRep {
        NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size,
                         bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                         colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    }
    let side = min(1024, n * 8)
    let original = bitmap(side)
    let scale = CGFloat(side) / 1024
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: original)
    NSGraphicsContext.current!.cgContext.scaleBy(x: scale, y: scale)
    paint(pixels: n, scale: scale)
    let output = bitmap(n)
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: output)
    let ctx = NSGraphicsContext.current!.cgContext
    ctx.interpolationQuality = .high
    ctx.draw(original.cgImage!, in: CGRect(x: 0, y: 0, width: n, height: n))
    NSGraphicsContext.restoreGraphicsState()
    return output.representation(using: .png, properties: [:])!
}

// The ICNS container stores each PNG as a FourCC, a big-endian byte count
// (including its 8-byte header), and the encoded image. The outer block is 'icns'.
private func block(_ tag: String, _ payload: Data) -> Data {
    let length = UInt32(payload.count + 8).bigEndian
    return Data(tag.utf8) + withUnsafeBytes(of: length) { Data($0) } + payload
}

guard CommandLine.arguments.count == 2 else { fatalError("Usage: swift Icon.swift Name.iconset|Name.icns") }
let destination = URL(fileURLWithPath: CommandLine.arguments[1])
let bundled = destination.pathExtension == "icns"
if !bundled {
    guard destination.pathExtension == "iconset" else { fatalError("Expected .iconset or .icns") }
    try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)
}
var chunks = Data()
let sizes = [(16, "icp4", "ic11"), (32, "icp5", "ic12"), (128, "ic07", "ic13"),
             (256, "ic08", "ic14"), (512, "ic09", "ic10")]
for (points, normal, retina) in sizes {
    for (multiplier, tag) in [(1, normal), (2, retina)] {
        let image = render(points * multiplier)
        if bundled {
            chunks.append(block(tag, image))
        } else {
            let suffix = multiplier == 2 ? "@2x" : ""
            try image.write(to: destination.appendingPathComponent("icon_\(points)x\(points)\(suffix).png"))
        }
    }
}
if bundled { try block("icns", chunks).write(to: destination, options: .atomic) }
