import Foundation
import CryptoKit

/// A pack is a folder with a `pack.json`. It holds one or more wheels.
struct Pack: Codable, Equatable {
    var id: String
    var name: String
    var author: String?
    var version: String?
    var description: String?
    var homepage: String?
    var wheels: [WheelDef]
}

struct WheelDef: Codable, Equatable {
    var id: String
    var name: String
    /// Optional own shortcut, e.g. "opt+space" or "cmd+shift+p".
    var hotkey: String?
    /// Bundle identifiers of apps this wheel belongs to. While one of them is in front, the trigger opens this wheel instead of the default.
    var apps: [String]?
    /// Optional accent colour for this wheel ("#RRGGBB"): colours the hovered slice and the centre ring. Without it the app-wide accent is used.
    var accent: String?
    var items: [Item]
}

/// One button. Exactly one of `items` (submenu), `app`/`open`, `keys`, `shell` or `applescript` decides what it does.
struct Item: Codable, Equatable {
    /// Not saved. Gives list rows a stable identity while editing.
    var uid = UUID()
    var name: String
    var subtitle: String?
    /// Candidates tried in order: "img:file.png" (relative to the pack), "sf:symbol.name", "emoji:📧", "app:/Applications/X.app".
    var icon: [String]
    var color: String?
    /// "light" (icon on a light tile), "full" (icon fills the tile) or "none" (bare icon).
    var tile: String?
    /// Apps to prefer: an absolute path, an app name in /Applications, or a bundle id. First installed one wins.
    var app: [String]?
    /// URL (https://…, mailto:…) or file path. Used when none of `app` is installed.
    var open: String?
    var keys: String?
    var shell: String?
    var applescript: String?
    var items: [Item]?

    enum CodingKeys: String, CodingKey { case name, subtitle, icon, color, tile, app, open, keys, shell, applescript, items }

    init(name: String) { self.name = name; icon = [] }

    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        name = try c.decode(String.self, forKey: .name)
        subtitle = try c.decodeIfPresent(String.self, forKey: .subtitle)
        if let a = try? c.decode([String].self, forKey: .icon) { icon = a }
        else if let s = try? c.decode(String.self, forKey: .icon) { icon = [s] }
        else { icon = [] }
        color = try c.decodeIfPresent(String.self, forKey: .color)
        tile = try c.decodeIfPresent(String.self, forKey: .tile)
        if let a = try? c.decode([String].self, forKey: .app) { app = a }
        else if let s = try? c.decode(String.self, forKey: .app) { app = [s] }
        open = try c.decodeIfPresent(String.self, forKey: .open)
        keys = try c.decodeIfPresent(String.self, forKey: .keys)
        shell = try c.decodeIfPresent(String.self, forKey: .shell)
        applescript = try c.decodeIfPresent(String.self, forKey: .applescript)
        items = try c.decodeIfPresent([Item].self, forKey: .items)
    }

    /// True when this button (or any nested one) runs code, which needs the user's trust.
    var runsCode: Bool {
        shell != nil || applescript != nil || (items?.contains { $0.runsCode } ?? false)
    }

    var kindLabel: String {
        if items != nil { return "SUBMENU" }
        if app != nil || open != nil { return "OPEN" }
        if keys != nil { return "SHORTCUT" }
        if shell != nil { return "RUNS COMMAND" }
        if applescript != nil { return "RUNS SCRIPT" }
        return ""
    }
}

struct LoadedPack {
    let pack: Pack
    let dir: URL
    let bundled: Bool
    /// Hash of pack.json: if a pack changes, the trust the user gave it is gone.
    let hash: String

    var runsCode: Bool { pack.wheels.contains { $0.items.contains { $0.runsCode } } }
}

struct LoadedWheel {
    let def: WheelDef
    let pack: LoadedPack
    var key: String { pack.pack.id + "/" + def.id }
}

final class PackStore {
    static let shared = PackStore()
    private(set) var packs: [LoadedPack] = []
    private(set) var errors: [String] = []

    var wheels: [LoadedWheel] {
        packs.flatMap { p in p.pack.wheels.map { LoadedWheel(def: $0, pack: p) } }
    }

    static var userDir: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Spoke/Packs", isDirectory: true)
    }

    static var bundledDir: URL? { Bundle.main.resourceURL?.appendingPathComponent("packs", isDirectory: true) }

    func reload() {
        packs = []; errors = []
        try? FileManager.default.createDirectory(at: Self.userDir, withIntermediateDirectories: true)
        var seen = Set<String>()
        // user packs first, so a user can override a bundled pack by using the same id
        for (dir, bundled) in [(Self.userDir, false), (Self.bundledDir, true)] {
            guard let dir = dir,
                  let subs = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) else { continue }
            for sub in subs.sorted(by: { a, b in let ka = (a.lastPathComponent == "essentials" ? "0" : "1") + a.lastPathComponent, kb = (b.lastPathComponent == "essentials" ? "0" : "1") + b.lastPathComponent; return ka < kb }) {
                let file = sub.appendingPathComponent("pack.json")
                guard let data = try? Data(contentsOf: file) else { continue }
                do {
                    let pack = try JSONDecoder().decode(Pack.self, from: data)
                    if seen.contains(pack.id) { continue }
                    seen.insert(pack.id)
                    let hash = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
                    packs.append(LoadedPack(pack: pack, dir: sub, bundled: bundled, hash: hash))
                } catch {
                    errors.append("\(sub.lastPathComponent): \(error)")
                    dlog("pack error \(sub.lastPathComponent): \(error)")
                }
            }
        }
    }
}

func dlog(_ m: String) {
    let url = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/Spoke.log")
    let line = "\(Date()) \(m)\n"
    if let h = try? FileHandle(forWritingTo: url) { h.seekToEndOfFile(); h.write(line.data(using: .utf8)!); try? h.close() }
    else { try? line.write(to: url, atomically: true, encoding: .utf8) }
}
