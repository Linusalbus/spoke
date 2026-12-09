import Cocoa

final class WheelView: NSView {
    var items: [ResolvedItem] = []
    var title = ""
    var backTitle: String? = nil          // set while inside a submenu
    var centerPoint = CGPoint.zero
    var hover: Int? = nil
    var appear: CGFloat = 0
    var hoverAnim: [CGFloat] = []
    var onClick: (() -> Void)?
    var onCancel: (() -> Void)?
    var onNumber: ((Int) -> Void)?

    var innerR: CGFloat { 78 }
    var outerR: CGFloat { items.count > 10 ? 214 : 196 }

    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    func setItems(_ new: [ResolvedItem]) {
        items = new
        hover = nil
        hoverAnim = [CGFloat](repeating: 0, count: new.count)
    }

    func sliceIndex(for p: CGPoint) -> Int? {
        guard !items.isEmpty else { return nil }
        let dx = p.x - centerPoint.x, dy = p.y - centerPoint.y
        if hypot(dx, dy) < innerR * 0.7 { return nil }
        var deg = 90 - atan2(dy, dx) * 180 / .pi      // 0 = top, clockwise
        let step = 360.0 / Double(items.count)
        var idx = Int((deg / step).rounded()) % items.count
        if idx < 0 { idx += items.count }
        deg = 0
        return idx
    }

    func slicePath(_ i: Int, outer: CGFloat, inner: CGFloat, gap: CGFloat) -> NSBezierPath {
        let step = 360.0 / CGFloat(items.count)
        let theta = 90 - CGFloat(i) * step
        let path = NSBezierPath()
        path.appendArc(withCenter: centerPoint, radius: outer, startAngle: theta - step / 2 + gap, endAngle: theta + step / 2 - gap, clockwise: false)
        path.appendArc(withCenter: centerPoint, radius: inner, startAngle: theta + step / 2 - gap, endAngle: theta - step / 2 + gap, clockwise: true)
        path.close()
        return path
    }

    override func draw(_ dirtyRect: NSRect) {
        let ease = 1 - pow(1 - appear, 3)
        NSColor.black.withAlphaComponent(0.28 * ease).setFill()
        bounds.fill()
        guard !items.isEmpty else { return }

        let scale = 0.82 + 0.18 * ease
        let n = CGFloat(items.count)
        let step = 360.0 / n
        let big: CGFloat = items.count > 10 ? 42 : 50

        for (i, r) in items.enumerated() {
            let h = hoverAnim[i]
            let path = slicePath(i, outer: (outerR + 10 * h) * scale, inner: innerR * scale, gap: 1.6)

            NSGraphicsContext.saveGraphicsState()
            let shadow = NSShadow()
            shadow.shadowColor = NSColor.black.withAlphaComponent(0.4 * ease)
            shadow.shadowBlurRadius = 14
            shadow.shadowOffset = .zero
            shadow.set()
            NSColor(srgbRed: 0.10, green: 0.09, blue: 0.16, alpha: 0.90 * ease).setFill()
            path.fill()
            NSGraphicsContext.restoreGraphicsState()

            if h > 0.01 { r.color.withAlphaComponent(0.92 * h * ease).setFill(); path.fill() }
            NSColor.white.withAlphaComponent((0.07 + 0.25 * h) * ease).setStroke()
            path.lineWidth = 1
            path.stroke()

            let theta = (90 - CGFloat(i) * step) * .pi / 180
            let mid = ((innerR + outerR) / 2 + 6 * h) * scale
            let cx = centerPoint.x + cos(theta) * mid, cy = centerPoint.y + sin(theta) * mid
            let isz = (big + 8 * h) * scale
            let rect = NSRect(x: cx - isz / 2, y: cy - isz / 2 + 7, width: isz, height: isz)

            switch r.tile {
            case "light", "full":
                let sq = NSBezierPath(roundedRect: rect, xRadius: isz * 0.30, yRadius: isz * 0.30)
                NSGraphicsContext.saveGraphicsState()
                sq.addClip()
                if r.tile == "light" {
                    NSColor(srgbRed: 0.97, green: 0.96, blue: 1.0, alpha: ease).setFill(); rect.fill()
                    r.image.draw(in: rect.insetBy(dx: isz * 0.19, dy: isz * 0.19), from: .zero, operation: .sourceOver, fraction: ease)
                } else {
                    r.image.draw(in: rect, from: .zero, operation: .sourceOver, fraction: ease)
                }
                NSGraphicsContext.restoreGraphicsState()
                NSColor.white.withAlphaComponent(0.18 * ease).setStroke(); sq.lineWidth = 1; sq.stroke()
            default:
                r.image.draw(in: rect.insetBy(dx: isz * 0.08, dy: isz * 0.08), from: .zero, operation: .sourceOver, fraction: ease)
            }

            let s = NSAttributedString(string: r.item.name, attributes: [
                .font: NSFont.systemFont(ofSize: 11.5, weight: .semibold),
                .foregroundColor: NSColor.white.withAlphaComponent((0.65 + 0.35 * h) * ease)])
            let sz = s.size()
            s.draw(at: NSPoint(x: cx - sz.width / 2, y: cy - isz / 2 - 11))
        }

        // hub
        let hubR = (innerR - 14) * scale
        let hub = NSBezierPath(ovalIn: NSRect(x: centerPoint.x - hubR, y: centerPoint.y - hubR, width: hubR * 2, height: hubR * 2))
        NSColor(srgbRed: 0.08, green: 0.07, blue: 0.13, alpha: 0.92 * ease).setFill(); hub.fill()
        NSColor.white.withAlphaComponent(0.12 * ease).setStroke(); hub.stroke()

        let head: String, sub: String
        if let h = hover { head = items[h].item.name; sub = items[h].item.subtitle ?? items[h].item.kindLabel }
        else if let b = backTitle { head = "Back"; sub = "‹ " + b }
        else { head = title; sub = "CHOOSE" }
        let t = NSAttributedString(string: head, attributes: [.font: NSFont.systemFont(ofSize: 17, weight: .bold), .foregroundColor: NSColor.white.withAlphaComponent(ease)])
        let ts = t.size()
        t.draw(at: NSPoint(x: centerPoint.x - min(ts.width, hubR * 1.8) / 2, y: centerPoint.y - ts.height / 2 + 6))
        let u = NSAttributedString(string: sub.uppercased(), attributes: [.font: NSFont.systemFont(ofSize: 9, weight: .semibold), .kern: 1.2, .foregroundColor: NSColor.white.withAlphaComponent(0.5 * ease)])
        let us = u.size()
        u.draw(at: NSPoint(x: centerPoint.x - us.width / 2, y: centerPoint.y - us.height / 2 - 12))
    }

    override func mouseDown(with event: NSEvent) { onClick?() }
    override func rightMouseDown(with event: NSEvent) { onCancel?() }
    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { onCancel?(); return }
        if let c = event.charactersIgnoringModifiers, let n = Int(c), n >= 1, n <= min(9, items.count) { onNumber?(n - 1) }
    }
}
