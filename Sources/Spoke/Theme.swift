import Cocoa
import SwiftUI

/// Look of the app and the wheel. Stored in UserDefaults so SwiftUI (@AppStorage) and AppKit share it.
enum ThemeStore {
    static var appAppearance: String { UserDefaults.standard.string(forKey: "appAppearance") ?? "system" }   // system | light | dark
    static var wheelTheme: String { UserDefaults.standard.string(forKey: "wheelTheme") ?? "dark" }            // dark | light | auto
    static var accentHex: String { UserDefaults.standard.string(forKey: "accentHex") ?? "" }                  // "" = each button's own colour

    static var accent: NSColor? { parseColor(accentHex) }

    static func applyAppAppearance() {
        switch appAppearance {
        case "light": NSApp.appearance = NSAppearance(named: .aqua)
        case "dark": NSApp.appearance = NSAppearance(named: .darkAqua)
        default: NSApp.appearance = nil
        }
    }

    /// Is the wheel drawn light right now?
    static func wheelIsLight(systemDark: Bool? = nil) -> Bool {
        switch wheelTheme {
        case "light": return true
        case "auto":
            if let d = systemDark { return !d }
            return NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .aqua
        default: return false
        }
    }
}

struct WheelPalette {
    let isLight: Bool
    let slice: NSColor
    let stroke: NSColor
    let label: NSColor
    let hub: NSColor
    let hubStroke: NSColor
    let title: NSColor
    let subtitle: NSColor
    let backdrop: CGFloat

    static func make(light: Bool) -> WheelPalette {
        if light {
            return WheelPalette(isLight: true,
                slice: NSColor(srgbRed: 0.97, green: 0.97, blue: 0.99, alpha: 1),
                stroke: NSColor.black.withAlphaComponent(0.12),
                label: NSColor(srgbRed: 0.13, green: 0.12, blue: 0.20, alpha: 1),
                hub: NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 1),
                hubStroke: NSColor.black.withAlphaComponent(0.12),
                title: NSColor(srgbRed: 0.10, green: 0.09, blue: 0.17, alpha: 1),
                subtitle: NSColor(srgbRed: 0.10, green: 0.09, blue: 0.17, alpha: 0.5),
                backdrop: 0.16)
        }
        return WheelPalette(isLight: false,
            slice: NSColor(srgbRed: 0.10, green: 0.09, blue: 0.16, alpha: 1),
            stroke: NSColor.white.withAlphaComponent(0.12),
            label: NSColor.white.withAlphaComponent(0.75),
            hub: NSColor(srgbRed: 0.08, green: 0.07, blue: 0.13, alpha: 1),
            hubStroke: NSColor.white.withAlphaComponent(0.14),
            title: .white,
            subtitle: NSColor.white.withAlphaComponent(0.5),
            backdrop: 0.28)
    }
}

let accentChoices: [(name: String, hex: String)] = [
    ("Violet", "#6D4AFF"), ("Blue", "#4C8DFF"), ("Teal", "#20B2C8"), ("Green", "#1EA885"),
    ("Orange", "#F29F3D"), ("Red", "#F0503C"), ("Pink", "#E0568A"),
]


/// The Dock icon can be changed while Spoke runs: a colour variant, or any image you pick.
enum IconStore {
    struct Variant { let id: String; let name: String; let top: NSColor; let bottom: NSColor; let light: Bool }
    static func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat) -> NSColor { NSColor(srgbRed: r, green: g, blue: b, alpha: 1) }
    static let variants: [Variant] = [
        Variant(id: "violet", name: "Violet", top: rgb(0.50, 0.36, 1), bottom: rgb(0.20, 0.10, 0.55), light: false),
        Variant(id: "blue", name: "Blue", top: rgb(0.30, 0.62, 1), bottom: rgb(0.08, 0.22, 0.62), light: false),
        Variant(id: "teal", name: "Teal", top: rgb(0.20, 0.80, 0.80), bottom: rgb(0.04, 0.36, 0.42), light: false),
        Variant(id: "green", name: "Green", top: rgb(0.28, 0.80, 0.52), bottom: rgb(0.06, 0.38, 0.26), light: false),
        Variant(id: "orange", name: "Orange", top: rgb(1, 0.65, 0.25), bottom: rgb(0.78, 0.28, 0.10), light: false),
        Variant(id: "pink", name: "Pink", top: rgb(1, 0.40, 0.62), bottom: rgb(0.58, 0.10, 0.34), light: false),
        Variant(id: "graphite", name: "Graphite", top: rgb(0.40, 0.40, 0.46), bottom: rgb(0.10, 0.10, 0.14), light: false),
        Variant(id: "light", name: "Light", top: rgb(1, 1, 1), bottom: rgb(0.86, 0.85, 0.94), light: true),
    ]

    static var current: String { UserDefaults.standard.string(forKey: "appIcon") ?? "violet" }
    static var customURL: URL { PackStore.userDir.deletingLastPathComponent().appendingPathComponent("AppIcon.png") }

    static func draw(_ v: Variant, size: CGFloat = 512) -> NSImage {
        NSImage(size: NSSize(width: size, height: size), flipped: false) { _ in
            let s = size, inset = s * 0.06
            let tile = NSBezierPath(roundedRect: NSRect(x: inset, y: inset, width: s - 2 * inset, height: s - 2 * inset), xRadius: s * 0.225, yRadius: s * 0.225)
            NSGradient(colors: [v.top, v.bottom])!.draw(in: tile, angle: -70)
            let c = NSPoint(x: s / 2, y: s / 2)
            let n = 6, gapH = s * 0.012
            for i in 0..<n {
                let step = 360.0 / CGFloat(n), outer = s * 0.36, inner = s * 0.14
                func off(_ r: CGFloat) -> CGFloat { asin(gapH / r) * 180 / .pi }
                let mid = CGFloat(i) * step + 90
                let p = NSBezierPath()
                p.appendArc(withCenter: c, radius: outer, startAngle: mid - step / 2 + off(outer), endAngle: mid + step / 2 - off(outer))
                p.appendArc(withCenter: c, radius: inner, startAngle: mid + step / 2 - off(inner), endAngle: mid - step / 2 + off(inner), clockwise: true)
                p.close()
                let on = i == 1
                (v.light ? (on ? v.top.blended(withFraction: 0, of: v.top)! : NSColor.black).withAlphaComponent(on ? 1 : 0.12)
                         : (on ? NSColor.white : NSColor.white.withAlphaComponent(0.28))).setFill()
                if v.light && on { rgb(0.43, 0.29, 1).setFill() }
                p.fill()
            }
            return true
        }
    }

    static func customImage() -> NSImage? {
        guard let src = NSImage(contentsOf: customURL) else { return nil }
        let size: CGFloat = 512, inset = size * 0.06
        return NSImage(size: NSSize(width: size, height: size), flipped: false) { _ in
            let r = NSRect(x: inset, y: inset, width: size - 2 * inset, height: size - 2 * inset)
            NSGraphicsContext.saveGraphicsState()
            NSBezierPath(roundedRect: r, xRadius: size * 0.225, yRadius: size * 0.225).addClip()
            // fill the tile, keeping the picture's proportions
            let k = max(r.width / src.size.width, r.height / src.size.height)
            let w = src.size.width * k, h = src.size.height * k
            src.draw(in: NSRect(x: r.midX - w / 2, y: r.midY - h / 2, width: w, height: h))
            NSGraphicsContext.restoreGraphicsState()
            return true
        }
    }

    static func apply() {
        if current == "custom", let img = customImage() { NSApp.applicationIconImage = img; return }
        if current == "violet" { NSApp.applicationIconImage = nil; return }
        if let v = variants.first(where: { $0.id == current }) { NSApp.applicationIconImage = draw(v) }
    }

    static func choose(_ id: String) { UserDefaults.standard.set(id, forKey: "appIcon"); apply() }

    static func chooseCustom(_ src: URL) {
        try? FileManager.default.createDirectory(at: customURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? FileManager.default.removeItem(at: customURL)
        try? FileManager.default.copyItem(at: src, to: customURL)
        choose("custom")
    }
}
