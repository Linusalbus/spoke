// Draws the Spoke app icon:  swift Scripts/make_icon.swift Resources/AppIcon.iconset  (then iconutil -c icns)
import Cocoa

func draw(_ px: Int) -> NSBitmapImageRep {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let s = CGFloat(px)
    let inset = s * 0.06
    let r = NSRect(x: inset, y: inset, width: s - 2 * inset, height: s - 2 * inset)
    let tile = NSBezierPath(roundedRect: r, xRadius: s * 0.225, yRadius: s * 0.225)
    NSGradient(colors: [NSColor(red: 0.50, green: 0.36, blue: 1, alpha: 1), NSColor(red: 0.20, green: 0.10, blue: 0.55, alpha: 1)])!.draw(in: tile, angle: -70)
    let c = NSPoint(x: s / 2, y: s / 2)
    let n = 6, gap: CGFloat = 3.2
    for i in 0..<n {
        let step = 360.0 / CGFloat(n)
        let a1 = CGFloat(i) * step - step / 2 + gap + 90, a2 = CGFloat(i) * step + step / 2 - gap + 90
        let p = NSBezierPath()
        let outer = s * 0.36, inner = s * 0.14
        p.appendArc(withCenter: c, radius: outer, startAngle: a1, endAngle: a2)
        p.appendArc(withCenter: c, radius: inner, startAngle: a2, endAngle: a1, clockwise: true)
        p.close()
        (i == 1 ? NSColor.white : NSColor.white.withAlphaComponent(0.28)).setFill()
        p.fill()
    }
    NSGraphicsContext.restoreGraphicsState()
    return rep
}

let out = CommandLine.arguments[1]
try? FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)
for (name, px) in [("16x16", 16), ("16x16@2x", 32), ("32x32", 32), ("32x32@2x", 64), ("128x128", 128), ("128x128@2x", 256), ("256x256", 256), ("256x256@2x", 512), ("512x512", 512), ("512x512@2x", 1024)] {
    try! draw(px).representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(out)/icon_\(name).png"))
}
