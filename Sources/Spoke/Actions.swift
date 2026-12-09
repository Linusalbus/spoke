import Cocoa
import Carbon.HIToolbox

enum Runner {
    static func run(_ item: Item, in pack: LoadedPack) {
        if item.runsCode && !ensureTrusted(item, pack) { return }

        if let apps = item.app, let url = apps.lazy.compactMap({ findApp($0) }).first {
            NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
            return
        }
        if let o = item.open {
            if o.hasPrefix("/") || o.hasPrefix("~") {
                NSWorkspace.shared.open(URL(fileURLWithPath: (o as NSString).expandingTildeInPath))
            } else if let u = URL(string: o) {
                NSWorkspace.shared.open(u)
            }
            return
        }
        if let k = item.keys {
            // let the wheel disappear and focus settle first
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                if !AXIsProcessTrusted() { AppDelegate.shared?.permissionAlert(reason: "Spoke can't press keys in other apps yet.") ; return }
                let ok = KeyCombo.post(k)
                dlog("keys \(k) posted=\(ok) trusted=\(AXIsProcessTrusted()) front=\(NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? "?")")
            }
            return
        }
        if let cmd = item.shell {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/bin/zsh")
            p.arguments = ["-lc", cmd]
            p.currentDirectoryURL = pack.dir
            do { try p.run() } catch { dlog("shell failed: \(error)") }
            return
        }
        if let src = item.applescript {
            var err: NSDictionary?
            NSAppleScript(source: src)?.executeAndReturnError(&err)
            if let err = err { dlog("applescript failed: \(err)") }
        }
    }

    /// Packs that ship with the app are reviewed in the repo. Anything else that runs code asks first.
    static func ensureTrusted(_ item: Item, _ pack: LoadedPack) -> Bool {
        if pack.bundled { return true }
        let key = "trust.\(pack.pack.id)"
        if UserDefaults.standard.string(forKey: key) == pack.hash { return true }
        NSApp.activate(ignoringOtherApps: true)
        let a = NSAlert()
        a.alertStyle = .warning
        a.messageText = "Allow “\(pack.pack.name)” to run commands?"
        let what = item.shell ?? item.applescript ?? "(a button in a submenu)"
        a.informativeText = "This pack is not part of Spoke. The button “\(item.name)” wants to run:\n\n\(what)\n\nOnly continue if you trust the author\(pack.pack.author.map { " (\($0))" } ?? ""). Look through \(pack.dir.lastPathComponent)/pack.json first if you are not sure."
        a.addButton(withTitle: "Cancel")
        a.addButton(withTitle: "Always allow this pack")
        if a.runModal() == .alertSecondButtonReturn {
            UserDefaults.standard.set(pack.hash, forKey: key)
            return true
        }
        return false
    }
}

/// "cmd+shift+4" → a real key press, sent to whatever app is in front. Needs Accessibility (same as the hold key).
enum KeyCombo {
    static let codes: [String: Int] = {
        var m: [String: Int] = [
            "a": kVK_ANSI_A, "b": kVK_ANSI_B, "c": kVK_ANSI_C, "d": kVK_ANSI_D, "e": kVK_ANSI_E, "f": kVK_ANSI_F, "g": kVK_ANSI_G,
            "h": kVK_ANSI_H, "i": kVK_ANSI_I, "j": kVK_ANSI_J, "k": kVK_ANSI_K, "l": kVK_ANSI_L, "m": kVK_ANSI_M, "n": kVK_ANSI_N,
            "o": kVK_ANSI_O, "p": kVK_ANSI_P, "q": kVK_ANSI_Q, "r": kVK_ANSI_R, "s": kVK_ANSI_S, "t": kVK_ANSI_T, "u": kVK_ANSI_U,
            "v": kVK_ANSI_V, "w": kVK_ANSI_W, "x": kVK_ANSI_X, "y": kVK_ANSI_Y, "z": kVK_ANSI_Z,
            "0": kVK_ANSI_0, "1": kVK_ANSI_1, "2": kVK_ANSI_2, "3": kVK_ANSI_3, "4": kVK_ANSI_4, "5": kVK_ANSI_5,
            "6": kVK_ANSI_6, "7": kVK_ANSI_7, "8": kVK_ANSI_8, "9": kVK_ANSI_9,
            "space": kVK_Space, "return": kVK_Return, "enter": kVK_Return, "tab": kVK_Tab, "esc": kVK_Escape, "escape": kVK_Escape,
            "delete": kVK_Delete, "left": kVK_LeftArrow, "right": kVK_RightArrow, "up": kVK_UpArrow, "down": kVK_DownArrow,
            "-": kVK_ANSI_Minus, "=": kVK_ANSI_Equal, "[": kVK_ANSI_LeftBracket, "]": kVK_ANSI_RightBracket,
            ",": kVK_ANSI_Comma, ".": kVK_ANSI_Period, "/": kVK_ANSI_Slash, ";": kVK_ANSI_Semicolon, "`": kVK_ANSI_Grave,
        ]
        let f = [kVK_F1, kVK_F2, kVK_F3, kVK_F4, kVK_F5, kVK_F6, kVK_F7, kVK_F8, kVK_F9, kVK_F10, kVK_F11, kVK_F12]
        for (i, c) in f.enumerated() { m["f\(i + 1)"] = c }
        return m
    }()

    /// Returns (keyCode, CGEventFlags, Carbon modifiers) or nil.
    static func parse(_ s: String) -> (code: Int, flags: CGEventFlags, carbon: UInt32)? {
        var flags: CGEventFlags = [], carbon: UInt32 = 0, code: Int?
        for part in s.lowercased().split(separator: "+").map({ $0.trimmingCharacters(in: .whitespaces) }) {
            switch part {
            case "cmd", "command": flags.insert(.maskCommand); carbon |= UInt32(cmdKey)
            case "shift": flags.insert(.maskShift); carbon |= UInt32(shiftKey)
            case "opt", "option", "alt": flags.insert(.maskAlternate); carbon |= UInt32(optionKey)
            case "ctrl", "control": flags.insert(.maskControl); carbon |= UInt32(controlKey)
            default: code = codes[part]
            }
        }
        guard let c = code else { return nil }
        return (c, flags, carbon)
    }

    @discardableResult
    static func post(_ s: String) -> Bool {
        guard let k = parse(s) else { dlog("bad key combo: \(s)"); return false }
        for down in [true, false] {
            guard let e = CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(k.code), keyDown: down) else { return false }
            e.flags = k.flags
            e.setIntegerValueField(.eventSourceUserData, value: syntheticMarker)
            e.post(tap: .cghidEventTap)
        }
        return true
    }
}

extension KeyCombo {
    /// The reverse of `parse`: a key code plus modifier flags back to "cmd+shift+4".
    static func name(code: Int, flags: NSEvent.ModifierFlags) -> String? {
        guard let key = codes.first(where: { $0.value == code })?.key else { return nil }
        var parts: [String] = []
        if flags.contains(.command) { parts.append("cmd") }
        if flags.contains(.shift) { parts.append("shift") }
        if flags.contains(.option) { parts.append("opt") }
        if flags.contains(.control) { parts.append("ctrl") }
        parts.append(key)
        return parts.joined(separator: "+")
    }
}
