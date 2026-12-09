import Cocoa
import UniformTypeIdentifiers

/// Sharing wheels as `.spoke` files: a zip of the pack folder (pack.json plus its images).
enum Sharing {
    struct Failure: LocalizedError { let message: String; var errorDescription: String? { message } }

    // MARK: export

    /// Builds a .spoke file for a pack in a temporary folder and returns its URL.
    static func makeFile(for p: EditablePack) throws -> URL {
        let fm = FileManager.default
        let work = fm.temporaryDirectory.appendingPathComponent("spoke-share-\(UUID().uuidString)")
        let stage = work.appendingPathComponent(p.id)
        try fm.createDirectory(at: work, withIntermediateDirectories: true)
        try fm.copyItem(at: p.dir, to: stage)
        // never re-share images that ship inside the app (for example the Proton logos)
        if let orig = EditorModel.bundledDir(p.id) {
            let icons = orig.appendingPathComponent("icons")
            for f in (try? fm.contentsOfDirectory(atPath: icons.path)) ?? [] { try? fm.removeItem(at: stage.appendingPathComponent("icons/\(f)")) }
        }
        // write the current state, not whatever was last on disk
        let enc = JSONEncoder(); enc.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        try enc.encode(p.pack).write(to: stage.appendingPathComponent("pack.json"))
        let out = work.appendingPathComponent("\(EditorModel.slug(p.pack.name)).spoke")
        try run("/usr/bin/ditto", ["-c", "-k", stage.path, out.path])
        return out
    }

    static func exportInteractive(_ p: EditablePack) {
        do {
            let tmp = try makeFile(for: p)
            NSApp.activate(ignoringOtherApps: true)
            let panel = NSSavePanel()
            panel.nameFieldStringValue = tmp.lastPathComponent
            panel.allowedContentTypes = [UTType(filenameExtension: "spoke") ?? .zip]
            panel.message = "Share this file. Anyone can drag it into Spoke."
            guard panel.runModal() == .OK, let dest = panel.url else { return }
            try? FileManager.default.removeItem(at: dest)
            try FileManager.default.copyItem(at: tmp, to: dest)
            NSWorkspace.shared.activateFileViewerSelecting([dest])
        } catch { alert("Could not share", "\(error.localizedDescription)") }
    }

    // MARK: import

    static func importFiles(_ urls: [URL]) {
        for u in urls { importOne(u) }
    }

    private static func importOne(_ src: URL) {
        do {
            let (folder, cleanup) = try locate(src)
            defer { cleanup() }
            try verifyNoLinks(folder)
            let data = try Data(contentsOf: folder.appendingPathComponent("pack.json"))
            var pack = try JSONDecoder().decode(Pack.self, from: data)
            guard !pack.wheels.isEmpty else { throw Failure(message: "The file has no wheels") }
            for w in pack.wheels where w.items.count < 2 || w.items.count > 12 { throw Failure(message: "“\(w.name)” must have between 2 and 12 buttons") }

            // the id becomes a folder name: keep it plain
            let safe = EditorModel.slug(pack.id)
            var id = safe
            let existing = PackStore.shared.packs.first { $0.pack.id == id }
            if existing != nil {
                NSApp.activate(ignoringOtherApps: true)
                let a = NSAlert()
                a.messageText = "You already have “\(existing!.pack.name)”"
                a.informativeText = "Replace it with the file's version, or keep both?"
                a.addButton(withTitle: "Keep both"); a.addButton(withTitle: "Replace"); a.addButton(withTitle: "Cancel")
                switch a.runModal() {
                case .alertFirstButtonReturn:
                    var n = 2; while PackStore.shared.packs.contains(where: { $0.pack.id == "\(safe)-\(n)" }) { n += 1 }
                    id = "\(safe)-\(n)"; pack.name += " (\(n))"
                case .alertSecondButtonReturn: break
                default: return
                }
            }
            pack.id = id
            let dest = PackStore.userDir.appendingPathComponent(id)
            try FileManager.default.createDirectory(at: PackStore.userDir, withIntermediateDirectories: true)
            try? FileManager.default.removeItem(at: dest)
            try FileManager.default.copyItem(at: folder, to: dest)
            let enc = JSONEncoder(); enc.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
            try enc.encode(pack).write(to: dest.appendingPathComponent("pack.json"))

            PackStore.shared.reload()
            AppDelegate.shared?.packsChanged()
            AppDelegate.shared?.showWindow()
            if let w = pack.wheels.first { EditorBridge.go(.wheel("\(id)/\(w.id)")) }

            let code = pack.wheels.contains { $0.items.contains { itemRunsCode($0) } }
            if code {
                alert("Added “\(pack.name)”", "Some buttons in this wheel run commands. Spoke shows you the command and asks before it runs the first time. Only say yes to files from people you trust.")
            }
        } catch { alert("Could not add the wheel", "\(error.localizedDescription)") }
    }

    private static func itemRunsCode(_ i: Item) -> Bool { i.runsCode || (i.items?.contains { itemRunsCode($0) } ?? false) }

    /// Finds the folder with pack.json for a folder, pack.json file, or a zipped .spoke. `cleanup` removes anything extracted.
    private static func locate(_ src: URL) throws -> (URL, () -> Void) {
        let fm = FileManager.default
        var isDir: ObjCBool = false
        fm.fileExists(atPath: src.path, isDirectory: &isDir)
        if isDir.boolValue {
            guard fm.fileExists(atPath: src.appendingPathComponent("pack.json").path) else { throw Failure(message: "No pack.json in that folder") }
            return (src, {})
        }
        if src.lastPathComponent == "pack.json" {
            let tmp = fm.temporaryDirectory.appendingPathComponent("spoke-\(UUID().uuidString)")
            try fm.createDirectory(at: tmp, withIntermediateDirectories: true)
            try fm.copyItem(at: src, to: tmp.appendingPathComponent("pack.json"))
            return (tmp, { try? fm.removeItem(at: tmp) })
        }
        let tmp = fm.temporaryDirectory.appendingPathComponent("spoke-\(UUID().uuidString)")
        try fm.createDirectory(at: tmp, withIntermediateDirectories: true)
        let cleanup = { try? fm.removeItem(at: tmp) }
        do {
            try run("/usr/bin/ditto", ["-x", "-k", src.path, tmp.path])
            if fm.fileExists(atPath: tmp.appendingPathComponent("pack.json").path) { return (tmp, { cleanup() }) }
            let subs = (try? fm.contentsOfDirectory(at: tmp, includingPropertiesForKeys: nil)) ?? []
            if let s = subs.first(where: { fm.fileExists(atPath: $0.appendingPathComponent("pack.json").path) }) { return (s, { cleanup() }) }
            throw Failure(message: "That file does not contain a wheel (no pack.json)")
        } catch { cleanup(); throw error }
    }

    private static func verifyNoLinks(_ dir: URL) throws {
        let en = FileManager.default.enumerator(at: dir, includingPropertiesForKeys: [.isSymbolicLinkKey])
        while let u = en?.nextObject() as? URL {
            if (try? u.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) == true { throw Failure(message: "The file contains a link, which Spoke does not accept") }
        }
    }

    private static func run(_ exe: String, _ args: [String]) throws {
        let p = Process(); p.executableURL = URL(fileURLWithPath: exe); p.arguments = args
        let pipe = Pipe(); p.standardError = pipe
        try p.run(); p.waitUntilExit()
        if p.terminationStatus != 0 { throw Failure(message: "Could not open the file") }
    }

    private static func alert(_ title: String, _ text: String) {
        NSApp.activate(ignoringOtherApps: true)
        let a = NSAlert(); a.messageText = title; a.informativeText = text; a.runModal()
    }
}
