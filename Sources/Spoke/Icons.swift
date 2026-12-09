import Cocoa

struct ResolvedItem {
    let item: Item
    let image: NSImage
    let tile: String      // light | full | none
    let color: NSColor
    /// Dark version of a symbol, used on light wheels.
    var alt: NSImage? = nil
}

func parseColor(_ s: String?) -> NSColor? {
    guard var h = s?.trimmingCharacters(in: .whitespaces), !h.isEmpty else { return nil }
    if h.hasPrefix("#") { h.removeFirst() }
    guard h.count == 6, let v = UInt32(h, radix: 16) else { return nil }
    return NSColor(srgbRed: CGFloat((v >> 16) & 255) / 255, green: CGFloat((v >> 8) & 255) / 255, blue: CGFloat(v & 255) / 255, alpha: 1)
}

private let fallbackColors: [UInt32] = [0x6D4AFF, 0x4C8DFF, 0x1EA885, 0xE0568A, 0x2FBF71, 0xF29F3D, 0xF0642F, 0x8B7DFF, 0x20B2C8, 0xC85AD6]

/// Finds an installed app from a path, a name in /Applications, or a bundle id.
func findApp(_ spec: String) -> URL? {
    let fm = FileManager.default
    if spec.hasPrefix("/") || spec.hasPrefix("~") {
        let p = (spec as NSString).expandingTildeInPath
        return fm.fileExists(atPath: p) ? URL(fileURLWithPath: p) : nil
    }
    if let u = NSWorkspace.shared.urlForApplication(withBundleIdentifier: spec) { return u }
    for dir in ["/Applications", "/System/Applications", "/System/Applications/Utilities", (NSHomeDirectory() as NSString).appendingPathComponent("Applications")] {
        let p = "\(dir)/\(spec)\(spec.hasSuffix(".app") ? "" : ".app")"
        if fm.fileExists(atPath: p) { return URL(fileURLWithPath: p) }
    }
    return nil
}

private func symbolImage(_ name: String, color: NSColor = .white) -> NSImage? {
    let cfg = NSImage.SymbolConfiguration(pointSize: 34, weight: .semibold).applying(NSImage.SymbolConfiguration(paletteColors: [color]))
    return NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(cfg)
}

private func emojiImage(_ s: String, color: NSColor = .white) -> NSImage {
    let size = NSSize(width: 64, height: 64)
    return NSImage(size: size, flipped: false) { rect in
        let str = NSAttributedString(string: s, attributes: [.font: NSFont.systemFont(ofSize: 48), .foregroundColor: color])
        let sz = str.size()
        str.draw(at: NSPoint(x: (rect.width - sz.width) / 2, y: (rect.height - sz.height) / 2))
        return true
    }
}

func resolve(_ item: Item, index: Int, pack: LoadedPack) -> ResolvedItem {
    var image: NSImage?
    var alt: NSImage?
    var defaultTile = "none"
    for cand in item.icon where image == nil {
        if cand.hasPrefix("sf:") { let n = String(cand.dropFirst(3)); image = symbolImage(n); alt = symbolImage(n, color: NSColor(srgbRed: 0.15, green: 0.14, blue: 0.24, alpha: 1)) }
        else if cand.hasPrefix("emoji:") { image = emojiImage(String(cand.dropFirst(6))) }
        else if cand.hasPrefix("img:") {
            let rel = String(cand.dropFirst(4))
            // stay inside the pack folder
            let url = pack.dir.appendingPathComponent(rel).standardizedFileURL
            if url.path.hasPrefix(pack.dir.standardizedFileURL.path), let i = NSImage(contentsOf: url) { image = i; defaultTile = "light" }
            else {
                // trademark logos are not shipped in the app: they are downloaded onto this Mac (see IconFetch) and found here
                let alt = IconFetch.dir(for: pack.pack.id).appendingPathComponent(rel).standardizedFileURL
                if alt.path.hasPrefix(IconFetch.dir(for: pack.pack.id).standardizedFileURL.path), let i = NSImage(contentsOf: alt) { image = i; defaultTile = "light" }
            }
        } else if cand.hasPrefix("app:") {
            if let app = findApp(String(cand.dropFirst(4))) { image = NSWorkspace.shared.icon(forFile: app.path); defaultTile = "full" }
        }
    }
    if image == nil {
        // nothing usable: first letter on the slice
        let letter = String(item.name.prefix(1)).uppercased()
        image = emojiImage(letter)
        alt = emojiImage(letter, color: NSColor(srgbRed: 0.15, green: 0.14, blue: 0.24, alpha: 1))
    }
    let color = parseColor(item.color) ?? NSColor(srgbRed: 0.43, green: 0.29, blue: 1, alpha: 1)
    _ = fallbackColors
    return ResolvedItem(item: item, image: image!, tile: item.tile ?? defaultTile, color: color, alt: alt)
}
