import SwiftUI

struct EditablePack: Identifiable {
    var id: String { pack.id }
    var dir: URL
    var pack: Pack
    var bundled: Bool

    var loaded: LoadedPack { LoadedPack(pack: pack, dir: dir, bundled: bundled, hash: "") }
}

enum Page: Hashable {
    case wheel(String)     // "packid/wheelid"
    case packs
    case settings
}

/// What the editor is looking at and how it changes packs on disk. User packs are saved on every change.
final class EditorModel: ObservableObject {
    @Published var packs: [EditablePack] = []
    @Published var page: Page? = nil
    @Published var path: [Int] = []          // submenu drill-down (indices)
    @Published var selected: Int? = nil

    init() { reload() }

    // MARK: loading

    func reload() {
        packs = PackStore.shared.packs.map { EditablePack(dir: $0.dir, pack: $0.pack, bundled: $0.bundled) }
        if page == nil, let w = AppDelegate.shared?.activeWheel { page = .wheel(w.key) }
        if case .wheel(let k)? = page, wheel(for: k) == nil { page = packs.first.flatMap { p in p.pack.wheels.first.map { .wheel(p.id + "/" + $0.id) } } }
    }

    func wheel(for key: String) -> (pack: EditablePack, wheel: WheelDef)? {
        let parts = key.split(separator: "/", maxSplits: 1).map(String.init)
        guard parts.count == 2, let p = packs.first(where: { $0.id == parts[0] }), let w = p.pack.wheels.first(where: { $0.id == parts[1] }) else { return nil }
        return (p, w)
    }

    var currentKey: String? { if case .wheel(let k)? = page { return k }; return nil }
    var current: (pack: EditablePack, wheel: WheelDef)? { currentKey.flatMap { wheel(for: $0) } }
    var readOnly: Bool { current == nil }

    // MARK: items at the current submenu depth

    private func get(_ items: [Item], _ path: ArraySlice<Int>) -> [Item] {
        guard let f = path.first else { return items }
        guard f < items.count, let sub = items[f].items else { return [] }
        return get(sub, path.dropFirst())
    }
    private func put(_ items: inout [Item], _ path: ArraySlice<Int>, _ new: [Item]) {
        guard let f = path.first else { items = new; return }
        guard f < items.count else { return }
        var sub = items[f].items ?? []
        put(&sub, path.dropFirst(), new)
        items[f].items = sub
    }

    var items: [Item] { current.map { get($0.wheel.items, path[...]) } ?? [] }

    func setItems(_ new: [Item]) {
        mutateWheel { w in put(&w.items, path[...], new) }
    }

    func updateItem(_ i: Int, _ f: (inout Item) -> Void) {
        var all = items
        guard i < all.count else { return }
        f(&all[i])
        setItems(all)
    }

    func addItem() {
        var all = items
        guard all.count < 12 else { return }
        var it = Item(name: "New button")
        it.icon = ["sf:star.fill"]
        it.color = "#6D4AFF"
        it.open = "https://example.com"
        all.append(it)
        setItems(all)
        selected = all.count - 1
    }

    func deleteItem(_ i: Int) {
        var all = items
        guard i < all.count, all.count > 2 else { NSSound.beep(); return }
        all.remove(at: i)
        setItems(all)
        selected = nil
    }

    func moveItem(_ i: Int, by d: Int) {
        var all = items
        let j = i + d
        guard i < all.count, j >= 0, j < all.count else { return }
        all.swapAt(i, j)
        setItems(all)
        selected = j
    }

    func enter(_ i: Int) {
        guard i < items.count else { return }
        if items[i].items == nil { updateItem(i) { $0.items = [Item.starter("Back-up 1"), Item.starter("Back-up 2")]; $0.open = nil; $0.app = nil; $0.keys = nil; $0.shell = nil; $0.applescript = nil } }
        path.append(i); selected = nil
    }
    func up() { if !path.isEmpty { path.removeLast(); selected = nil } }

    // MARK: wheel and pack changes

    static func bundledDir(_ id: String) -> URL? {
        guard let u = Bundle.main.resourceURL?.appendingPathComponent("packs/\(id)"), FileManager.default.fileExists(atPath: u.appendingPathComponent("pack.json").path) else { return nil }
        return u
    }

    /// Editing a built-in pack quietly saves your own copy under the same id. It takes the original's place until you reset it.
    func ensureEditable(_ id: String) {
        guard let i = packs.firstIndex(where: { $0.id == id }), packs[i].bundled else { return }
        let dest = PackStore.userDir.appendingPathComponent(id)
        try? FileManager.default.createDirectory(at: PackStore.userDir, withIntermediateDirectories: true)
        try? FileManager.default.removeItem(at: dest)
        try? FileManager.default.copyItem(at: packs[i].dir, to: dest)
        packs[i].dir = dest
        packs[i].bundled = false
    }

    func isModifiedBuiltIn(_ id: String) -> Bool {
        guard let p = packs.first(where: { $0.id == id }), !p.bundled else { return false }
        return Self.bundledDir(id) != nil
    }

    func resetToOriginal(_ id: String) {
        guard isModifiedBuiltIn(id), let p = packs.first(where: { $0.id == id }) else { return }
        try? FileManager.default.removeItem(at: p.dir)
        PackStore.shared.reload(); reload(); path = []; selected = nil
        AppDelegate.shared?.packsChanged()
    }

    func mutateWheel(_ f: (inout WheelDef) -> Void) {
        guard let key = currentKey else { return }
        let parts = key.split(separator: "/", maxSplits: 1).map(String.init)
        ensureEditable(parts[0])
        guard let pi = packs.firstIndex(where: { $0.id == parts[0] }), !packs[pi].bundled,
              let wi = packs[pi].pack.wheels.firstIndex(where: { $0.id == parts[1] }) else { return }
        f(&packs[pi].pack.wheels[wi])
        save(pi)
    }

    func mutatePack(_ id: String, _ f: (inout Pack) -> Void) {
        ensureEditable(id)
        guard let pi = packs.firstIndex(where: { $0.id == id }), !packs[pi].bundled else { return }
        f(&packs[pi].pack)
        save(pi)
    }

    private var saveWork: DispatchWorkItem?
    private func save(_ pi: Int) {
        let p = packs[pi]
        saveWork?.cancel()
        let w = DispatchWorkItem { [weak self] in
            Self.write(p)
            PackStore.shared.reload()
            AppDelegate.shared?.packsChanged()
            _ = self
        }
        saveWork = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: w)
    }

    static func write(_ p: EditablePack) {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        do {
            try FileManager.default.createDirectory(at: p.dir, withIntermediateDirectories: true)
            try enc.encode(p.pack).write(to: p.dir.appendingPathComponent("pack.json"))
        } catch { dlog("save failed: \(error)") }
    }

    static func slug(_ s: String) -> String {
        let t = s.lowercased().map { $0.isLetter || $0.isNumber ? String($0) : "-" }.joined()
        let c = t.split(separator: "-").joined(separator: "-")
        return c.isEmpty ? "pack" : c
    }

    func uniqueID(_ base: String) -> String {
        var id = base, n = 2
        while packs.contains(where: { $0.id == id }) { id = "\(base)-\(n)"; n += 1 }
        return id
    }

    @discardableResult
    func newPack(named name: String = "My wheel") -> String {
        let id = uniqueID(Self.slug(name))
        var items = [Item.starter("Notes", app: "Notes", sf: "note.text", color: "#F0642F"),
                     Item.starter("Safari", app: "Safari", sf: "safari", color: "#4C8DFF"),
                     Item.starter("Mail", app: "Mail", sf: "envelope.fill", color: "#6D4AFF"),
                     Item.starter("Calendar", app: "Calendar", sf: "calendar", color: "#E0568A")]
        items[0].uid = UUID()
        let pack = Pack(id: id, name: name, author: nil, version: "1.0.0", description: nil, homepage: nil,
                        wheels: [WheelDef(id: "main", name: name, hotkey: nil, apps: nil, items: items)])
        let dir = PackStore.userDir.appendingPathComponent(id)
        Self.write(EditablePack(dir: dir, pack: pack, bundled: false))
        PackStore.shared.reload(); reload(); AppDelegate.shared?.packsChanged()
        page = .wheel(id + "/main"); path = []; selected = nil
        return id
    }

    func duplicate(_ packID: String) {
        guard let p = packs.first(where: { $0.id == packID }) else { return }
        let id = uniqueID(packID + "-mine")
        var copy = p.pack
        copy.id = id; copy.name = p.pack.name + " (copy)"; copy.author = nil
        let dest = PackStore.userDir.appendingPathComponent(id)
        try? FileManager.default.removeItem(at: dest)
        try? FileManager.default.copyItem(at: p.dir, to: dest)
        Self.write(EditablePack(dir: dest, pack: copy, bundled: false))
        PackStore.shared.reload(); reload(); AppDelegate.shared?.packsChanged()
        if let w = copy.wheels.first { page = .wheel(id + "/" + w.id) }
    }

    func delete(_ packID: String) {
        guard let p = packs.first(where: { $0.id == packID }), !p.bundled else { return }
        try? FileManager.default.trashItem(at: p.dir, resultingItemURL: nil)
        PackStore.shared.reload(); reload(); AppDelegate.shared?.packsChanged()
    }

    func addWheel(to packID: String) {
        mutatePack(packID) { p in
            var id = "wheel", n = 2
            while p.wheels.contains(where: { $0.id == id }) { id = "wheel-\(n)"; n += 1 }
            p.wheels.append(WheelDef(id: id, name: "New wheel", hotkey: nil, apps: nil, items: [Item.starter("One"), Item.starter("Two")]))
        }
    }

    func deleteCurrentWheel() {
        guard let c = current else { return }
        if c.pack.pack.wheels.count <= 1 { delete(c.pack.id); return }
        mutatePack(c.pack.id) { p in p.wheels.removeAll { $0.id == c.wheel.id } }
        reload()
    }
}

extension Item {
    static func starter(_ name: String, app: String? = nil, sf: String = "star.fill", color: String = "#6D4AFF") -> Item {
        var i = Item(name: name)
        i.icon = ["sf:" + sf]; i.color = color
        if let a = app { i.app = [a] } else { i.open = "https://example.com" }
        return i
    }
}
