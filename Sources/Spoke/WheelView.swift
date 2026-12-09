import Cocoa

final class WheelView: NSView {
    var items: [ResolvedItem] = []
    var title = ""
    var backTitle: String? = nil          // set while inside a submenu
    var centerPoint = CGPoint.zero
    var hover: Int? = nil
    var appear: CGFloat = 0
    var hoverAnim: [CGFloat] = []
    /// This wheel's own accent, falling back to the app-wide one.
    var accent: NSColor? = ThemeStore.accent
    var onClick: (() -> Void)?
    var onCancel: (() -> Void)?
    var onNumber: ((Int) -> Void)?

    /// User-chosen size of the whole wheel (Settings → Appearance).
    let k: CGFloat = {
        let v = UserDefaults.standard.double(forKey: "wheelSize")
        return v == 0 ? 1 : CGFloat(min(max(v, 0.6), 1.5))
    }()
    var innerR: CGFloat { 78 * k }
    var outerR: CGFloat { (items.count > 10 ? 214 : 196) * k }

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

    /// Slices are separated by a gap of constant width, so the seams stay parallel instead of widening towards the rim.
    func slicePath(_ i: Int, outer: CGFloat, inner: CGFloat, gap: CGFloat) -> NSBezierPath {
        let step = 360.0 / CGFloat(items.count)
        let theta = 90 - CGFloat(i) * step
        let h: CGFloat = 2.6
        func off(_ r: CGFloat) -> CGFloat { asin(min(h / r, 1)) * 180 / .pi }
        let path = NSBezierPath()
        path.appendArc(withCenter: centerPoint, radius: outer, startAngle: theta - step / 2 + off(outer), endAngle: theta + step / 2 - off(outer), clockwise: false)
        path.appendArc(withCenter: centerPoint, radius: inner, startAngle: theta + step / 2 - off(inner), endAngle: theta - step / 2 + off(inner), clockwise: true)
        path.close()
        return path
    }

    override func draw(_ dirtyRect: NSRect) {
        let ease = 1 - pow(1 - appear, 3)
        let pal = WheelPalette.make(light: ThemeStore.wheelIsLight())
        NSColor.black.withAlphaComponent(pal.backdrop * ease).setFill()
        bounds.fill()
        guard !items.isEmpty else { return }

        let scale = 0.82 + 0.18 * ease
        let n = CGFloat(items.count)
        let step = 360.0 / n
        let big: CGFloat = (items.count > 10 ? 42 : 50) * k

        for (i, r) in items.enumerated() {
            let h = hoverAnim[i]
            let path = slicePath(i, outer: (outerR + 10 * h) * scale, inner: innerR * scale, gap: 1.6)

            NSGraphicsContext.saveGraphicsState()
            let shadow = NSShadow()
            shadow.shadowColor = NSColor.black.withAlphaComponent(0.4 * ease)
            shadow.shadowBlurRadius = 14
            shadow.shadowOffset = .zero
            shadow.set()
            pal.slice.withAlphaComponent(0.92 * ease).setFill()
            path.fill()
            NSGraphicsContext.restoreGraphicsState()

            if h > 0.01 { (accent ?? r.color).withAlphaComponent(0.92 * h * ease).setFill(); path.fill() }
            (h > 0.3 ? NSColor.white.withAlphaComponent(0.35 * ease) : pal.stroke.withAlphaComponent(pal.stroke.alphaComponent * ease)).setStroke()
            path.lineWidth = 1
            path.stroke()

            let theta = (90 - CGFloat(i) * step) * .pi / 180
            let mid = ((innerR + outerR) / 2 + 6 * h) * scale
            let cx = centerPoint.x + cos(theta) * mid, cy = centerPoint.y + sin(theta) * mid
            let isz = (big + 8 * h) * scale
            let rect = NSRect(x: cx - isz / 2, y: cy - isz / 2 + 7, width: isz, height: isz)

            let pic = (pal.isLight && h < 0.5) ? (r.alt ?? r.image) : r.image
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
                pic.draw(in: rect.insetBy(dx: isz * 0.08, dy: isz * 0.08), from: .zero, operation: .sourceOver, fraction: ease)
            }

            let s = NSAttributedString(string: r.item.name, attributes: [
                .font: NSFont.systemFont(ofSize: 11.5, weight: .semibold),
                .foregroundColor: (h > 0.5 ? NSColor.white : pal.label).withAlphaComponent((0.65 + 0.35 * h) * ease)])
            let sz = s.size()
            s.draw(at: NSPoint(x: cx - sz.width / 2, y: cy - isz / 2 - 11))
        }

        // hub
        let hubR = (innerR - 14) * scale
        let hub = NSBezierPath(ovalIn: NSRect(x: centerPoint.x - hubR, y: centerPoint.y - hubR, width: hubR * 2, height: hubR * 2))
        pal.hub.withAlphaComponent(0.94 * ease).setFill(); hub.fill()
        (accent ?? pal.hubStroke).withAlphaComponent(accent == nil ? pal.hubStroke.alphaComponent * ease : 0.9 * ease).setStroke(); hub.lineWidth = accent == nil ? 1 : 2.5; hub.stroke()

        let head: String, sub: String
        if let h = hover { head = items[h].item.name; sub = items[h].item.subtitle ?? items[h].item.kindLabel }
        else if let b = backTitle { head = "Back"; sub = "‹ " + b }
        else { head = title; sub = "CHOOSE" }
        let t = NSAttributedString(string: head, attributes: [.font: NSFont.systemFont(ofSize: 17, weight: .bold), .foregroundColor: pal.title.withAlphaComponent(ease)])
        let ts = t.size()
        t.draw(at: NSPoint(x: centerPoint.x - min(ts.width, hubR * 1.8) / 2, y: centerPoint.y - ts.height / 2 + 6))
        let u = NSAttributedString(string: sub.uppercased(), attributes: [.font: NSFont.systemFont(ofSize: 9, weight: .semibold), .kern: 1.2, .foregroundColor: pal.subtitle.withAlphaComponent(ease)])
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
