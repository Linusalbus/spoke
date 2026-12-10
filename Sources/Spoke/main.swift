import Cocoa
import Carbon.HIToolbox
import ServiceManagement
import SwiftUI

let repoURL = "https://github.com/Linusalbus/spoke"
let coffeeURL = "https://buymeacoffee.com/linux3d"
let defaultWheelKey = "essentials/main"

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    static weak var shared: AppDelegate?
    var window: NSWindow?
    let controller = WheelController()
    let holdKey = HoldKey()
    var statusItem: NSStatusItem!
    var carbonRefs: [EventHotKeyRef] = []
    var carbonWheels: [UInt32: LoadedWheel] = [:]
    var retry: Timer?
    var warned = false

    var triggerIndex: Int {
        get {
            if UserDefaults.standard.object(forKey: "trigger") == nil { return Int(KBGetLayoutType(Int16(LMGetKbdType()))) == kKeyboardISO ? 0 : 1 }
            return UserDefaults.standard.integer(forKey: "trigger")
        }
        set { UserDefaults.standard.set(newValue, forKey: "trigger") }
    }

    var activeWheel: LoadedWheel? {
        let all = PackStore.shared.wheels
        let want = UserDefaults.standard.string(forKey: "activeWheel") ?? defaultWheelKey
        return all.first { $0.key == want } ?? all.first
    }

    /// The wheel to open now: one tied to the app in front, otherwise the chosen default.
    var wheelForNow: LoadedWheel? {
        let id = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        if let id = id, id != Bundle.main.bundleIdentifier,
           let w = PackStore.shared.wheels.first(where: { $0.def.apps?.contains(id) == true }) { dlog("front \(id) -> \(w.key)"); return w }
        dlog("front \(id ?? "?") -> default \(activeWheel?.key ?? "none")")
        return activeWheel
    }

    func applicationDidFinishLaunching(_ n: Notification) {
        AppDelegate.shared = self
        ThemeStore.applyAppAppearance()
        IconStore.apply()
        buildMainMenu()
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = NSImage(systemSymbolName: "circle.hexagongrid.fill", accessibilityDescription: "Spoke")
        PackStore.shared.reload()
        if UserDefaults.standard.object(forKey: "openWindowAtLaunch") as? Bool ?? true { showWindow() } else { NSApp.setActivationPolicy(.accessory) }
        installCarbonHandler()
        registerAll()
        rebuildMenu()
        holdKey.onShow = { [weak self] in self?.triggerDown() }
        holdKey.onRelease = { [weak self] in self?.triggerUp() }
        scheduleUpdateChecks()
        IconFetch.ensureProton()
        if ReleaseNotes.shouldShow() { DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { self.showWhatsNew() } }
        if CommandLine.arguments.contains("--update-now") { checkForUpdates(manual: false, install: true) }
        NSEvent.addGlobalMonitorForEvents(matching: [.otherMouseDown, .otherMouseUp]) { [weak self] e in self?.otherMouse(e) }
        NSEvent.addLocalMonitorForEvents(matching: [.otherMouseDown, .otherMouseUp]) { [weak self] e in self?.otherMouse(e); return e }
    }

    // MARK: trigger behaviour

    /// "hold": the wheel is there while you hold the key, letting go picks. "release": it appears when you let go, then click.
    var openMode: String {
        get { UserDefaults.standard.string(forKey: "openMode") ?? "hold" }
        set { UserDefaults.standard.set(newValue, forKey: "openMode") }
    }
    var pendingWheel: LoadedWheel?
    var swallowUp = false

    func triggerDown() {
        if openMode == "hold", !controller.visible, let w = pendingWheel ?? wheelForNow { controller.show(w) }
    }

    func triggerUp() {
        if openMode == "release" {
            if !controller.visible, let w = pendingWheel ?? wheelForNow { controller.show(w, keepOpen: true) }
        } else { controller.released() }
        pendingWheel = nil
    }

    // MARK: window

    var whatsNewWindow: NSWindow?
    func windowWillReturnUndoManager(_ window: NSWindow) -> UndoManager? { EditorBridge.undoManager }

    func showWindow() {
        if window == nil {
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1060, height: 700),
                             styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
            w.title = "Spoke"
            w.titlebarAppearsTransparent = false
            w.contentView = NSHostingView(rootView: RootView())
            w.setFrameAutosaveName("SpokeMain")
            w.isReleasedWhenClosed = false
            w.delegate = self
            w.center()
            window = w
        }
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    /// Closing the window leaves Spoke running in the menu bar, with no Dock icon.
    func windowWillClose(_ notification: Notification) {
        guard (notification.object as? NSWindow) === window else { return }
        DispatchQueue.main.async { NSApp.setActivationPolicy(.accessory) }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool { showWindow(); return true }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func buildMainMenu() {
        let main = NSMenu()
        func add(_ menu: NSMenu, _ title: String, _ sel: Selector?, _ key: String = "", target: AnyObject? = nil, mods: NSEvent.ModifierFlags = .command) {
            let it = NSMenuItem(title: title, action: sel, keyEquivalent: key)
            it.keyEquivalentModifierMask = mods
            if let t = target { it.target = t }
            menu.addItem(it)
        }
        let appItem = NSMenuItem(); main.addItem(appItem)
        let app = NSMenu(); appItem.submenu = app
        add(app, "About Spoke", #selector(openRepo), target: self)
        add(app, "Check for Updates…", #selector(manualCheck), target: self)
        add(app, "What's New…", #selector(openWhatsNew), target: self)
        add(app, "Buy Me a Coffee", #selector(openCoffee), target: self)
        app.addItem(.separator())
        add(app, "Settings…", #selector(openSettings), ",", target: self)
        app.addItem(.separator())
        add(app, "Hide Spoke", #selector(NSApplication.hide(_:)), "h")
        add(app, "Quit Spoke", #selector(NSApplication.terminate(_:)), "q")

        let fileItem = NSMenuItem(); main.addItem(fileItem)
        let file = NSMenu(title: "File"); fileItem.submenu = file
        add(file, "New Wheel", #selector(newWheel), "n", target: self)
        add(file, "Install Pack…", #selector(installPack), "o", target: self)
        add(file, "Show Packs Folder", #selector(openPacksFolder), target: self)
        file.addItem(.separator())
        add(file, "Close Window", #selector(NSWindow.performClose(_:)), "w")

        let editItem = NSMenuItem(); main.addItem(editItem)
        let edit = NSMenu(title: "Edit"); editItem.submenu = edit
        add(edit, "Undo", Selector(("undo:")), "z"); add(edit, "Redo", Selector(("redo:")), "z", mods: [.command, .shift])
        edit.addItem(.separator())
        add(edit, "Cut", #selector(NSText.cut(_:)), "x"); add(edit, "Copy", #selector(NSText.copy(_:)), "c"); add(edit, "Paste", #selector(NSText.paste(_:)), "v"); add(edit, "Select All", #selector(NSText.selectAll(_:)), "a")

        let viewItem = NSMenuItem(); main.addItem(viewItem)
        let view = NSMenu(title: "Wheel"); viewItem.submenu = view
        add(view, "Show Wheel", #selector(showWheel), target: self)

        let winItem = NSMenuItem(); main.addItem(winItem)
        let win = NSMenu(title: "Window"); winItem.submenu = win
        add(win, "Spoke", #selector(openMain), "0", target: self)
        add(win, "Minimize", #selector(NSWindow.performMiniaturize(_:)), "m")
        NSApp.windowsMenu = win
        NSApp.mainMenu = main
    }

    @objc func openMain() { showWindow() }
    @objc func openSettings() { showWindow(); EditorBridge.go(.settings) }
    @objc func newWheel() { showWindow(); EditorBridge.newPack() }

    // called by the editor
    func packsChanged() {
        registerAll(); rebuildMenu()
        NotificationCenter.default.post(name: .spokePacksChanged, object: nil)
    }
    func setActive(_ key: String) { UserDefaults.standard.set(key, forKey: "activeWheel"); rebuildMenu() }
    func preview(_ key: String) {
        guard let w = PackStore.shared.wheels.first(where: { $0.key == key }) else { return }
        window?.miniaturize(nil)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { self.controller.show(w) }
    }
    func updateBadge() {
        statusItem.button?.title = Updater.shared.available != nil ? " ↑" : ""
        rebuildMenu()
    }

    func otherMouse(_ e: NSEvent) {
        if e.type == .otherMouseDown { triggerDown() } else { triggerUp() }
    }

    // MARK: hotkeys

    func installCarbonHandler() {
        var spec = [
            EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed)),
            EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyReleased)),
        ]
        InstallEventHandler(GetApplicationEventTarget(), { _, event, userData in
            guard let userData = userData, let event = event else { return noErr }
            let d = Unmanaged<AppDelegate>.fromOpaque(userData).takeUnretainedValue()
            var hk = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil, MemoryLayout<EventHotKeyID>.size, nil, &hk)
            let kind = GetEventKind(event)
            DispatchQueue.main.async {
                if kind == UInt32(kEventHotKeyPressed) {
                    if d.controller.visible { d.controller.hide(); d.swallowUp = true }
                    else { d.pendingWheel = d.carbonWheels[hk.id]; d.triggerDown() }
                } else if d.swallowUp { d.swallowUp = false }
                else { d.triggerUp() }
            }
            return noErr
        }, 2, &spec, Unmanaged.passUnretained(self).toOpaque(), nil)
    }

    func registerCarbon(key: UInt32, mods: UInt32, id: UInt32, wheel: LoadedWheel?) {
        var ref: EventHotKeyRef?
        let hkID = EventHotKeyID(signature: OSType(0x53504B31), id: id)
        if RegisterEventHotKey(key, mods, hkID, GetApplicationEventTarget(), 0, &ref) == noErr, let r = ref {
            carbonRefs.append(r)
            if let w = wheel { carbonWheels[id] = w }
        }
    }

    func registerAll() {
        carbonRefs.forEach { UnregisterEventHotKey($0) }
        carbonRefs = []; carbonWheels = [:]
        holdKey.stop(); retry?.invalidate(); retry = nil

        // each wheel may bring its own shortcut
        for (i, w) in PackStore.shared.wheels.enumerated() {
            if let hk = w.def.hotkey, let k = KeyCombo.parse(hk) { registerCarbon(key: UInt32(k.code), mods: k.carbon, id: UInt32(100 + i), wheel: w) }
        }

        let p = triggerPresets[min(max(triggerIndex, 0), triggerPresets.count - 1)]
        guard p.hold else { registerCarbon(key: p.key, mods: p.mods, id: 1, wheel: nil); return }

        let trusted = AXIsProcessTrusted()
        let listen = CGPreflightListenEventAccess()
        let started = trusted && listen && holdKey.start(keyCode: p.key)
        dlog("trigger \(p.title) key=\(p.key) trusted=\(trusted) tap=\(started) listen=\(listen)")
        if started { return }
        // not allowed yet: ask, and keep ⌥ Space working meanwhile so the wheel is never dead
        registerCarbon(key: UInt32(kVK_Space), mods: UInt32(optionKey), id: 1, wheel: nil)
        if !warned {
            warned = true
            if !trusted { _ = AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary) }
            else if !listen { _ = CGRequestListenEventAccess() }
        }
        retry = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] t in
            guard let self = self, AXIsProcessTrusted(), CGPreflightListenEventAccess(), self.holdKey.start(keyCode: p.key) else { return }
            t.invalidate()
        }
    }

    /// Which permissions are missing right now, by name.
    static func missingPermissions() -> [String] {
        var m: [String] = []
        if !AXIsProcessTrusted() { m.append("Accessibility") }
        if !CGPreflightListenEventAccess() { m.append("Input Monitoring") }
        return m
    }

    private var lastAlert = Date.distantPast

    /// Says only what is missing, and never more than once every ten minutes.
    func permissionAlert(reason: String? = nil) {
        let missing = Self.missingPermissions()
        guard !missing.isEmpty, Date().timeIntervalSince(lastAlert) > 600 else { return }
        lastAlert = Date()
        NSApp.activate(ignoringOtherApps: true)
        let a = NSAlert()
        let what = missing.joined(separator: " and ")
        a.messageText = "Spoke needs \(what)"
        a.informativeText = (reason.map { $0 + "\n\n" } ?? "") +
            "Switch Spoke on under \(what) in System Settings → Privacy & Security. If it is already listed, remove it with the − button and add it again."
            + (reason == nil ? "\n\nUntil then the wheel opens with ⌥ Space." : "")
        for m in missing { a.addButton(withTitle: "Open \(m)") }
        a.addButton(withTitle: "Later")
        let r = a.runModal()
        let idx = r.rawValue - NSApplication.ModalResponse.alertFirstButtonReturn.rawValue
        if idx >= 0, idx < missing.count {
            let pane = missing[idx] == "Accessibility" ? "Privacy_Accessibility" : "Privacy_ListenEvent"
            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)")!)
        }
    }

    // MARK: menu

    func rebuildMenu() {
        let m = NSMenu()
        if let r = Updater.shared.available {
            let up = NSMenuItem(title: "⬆︎ Update to Spoke \(r.version)…", action: #selector(promptUpdate), keyEquivalent: ""); up.target = self; m.addItem(up)
            m.addItem(.separator())
        }
        let openW = NSMenuItem(title: "Open Spoke…", action: #selector(openMain), keyEquivalent: ""); openW.target = self; m.addItem(openW)
        let show = NSMenuItem(title: "Show wheel", action: #selector(showWheel), keyEquivalent: ""); show.target = self; m.addItem(show)
        m.addItem(.separator())

        let wheels = PackStore.shared.wheels
        let wTitle = NSMenuItem(title: "Wheel", action: nil, keyEquivalent: ""); let wSub = NSMenu()
        for (i, w) in wheels.enumerated() {
            let it = NSMenuItem(title: "\(w.def.name) — \(w.pack.pack.name)", action: #selector(pickWheel(_:)), keyEquivalent: "")
            it.target = self; it.tag = i; it.state = w.key == activeWheel?.key ? .on : .off
            wSub.addItem(it)
        }
        wTitle.submenu = wSub; m.addItem(wTitle)

        let packs = NSMenuItem(title: "Packs", action: nil, keyEquivalent: ""); let pSub = NSMenu()
        for (title, sel) in [("Install pack…", #selector(installPack)), ("Reload packs", #selector(reloadPacks)), ("Open packs folder", #selector(openPacksFolder))] {
            let it = NSMenuItem(title: title, action: sel, keyEquivalent: ""); it.target = self; pSub.addItem(it)
        }
        if !PackStore.shared.errors.isEmpty {
            pSub.addItem(.separator())
            let e = NSMenuItem(title: "⚠︎ \(PackStore.shared.errors.count) pack(s) failed to load", action: #selector(showErrors), keyEquivalent: ""); e.target = self; pSub.addItem(e)
        }
        packs.submenu = pSub; m.addItem(packs)

        let hk = NSMenuItem(title: "Trigger", action: nil, keyEquivalent: ""); let hSub = NSMenu()
        for (i, p) in triggerPresets.enumerated() {
            let it = NSMenuItem(title: p.title, action: #selector(pickTrigger(_:)), keyEquivalent: "")
            it.target = self; it.tag = i; it.state = i == triggerIndex ? .on : .off; hSub.addItem(it)
        }
        hk.submenu = hSub; m.addItem(hk)

        let login = NSMenuItem(title: "Launch at login", action: #selector(toggleLogin), keyEquivalent: "")
        login.target = self; login.state = SMAppService.mainApp.status == .enabled ? .on : .off; m.addItem(login)
        m.addItem(.separator())
        let chk = NSMenuItem(title: "Check for updates…", action: #selector(manualCheck), keyEquivalent: ""); chk.target = self; m.addItem(chk)
        let auto = NSMenuItem(title: "Check for updates automatically", action: #selector(toggleAutoUpdate), keyEquivalent: "")
        auto.target = self; auto.state = Updater.shared.autoCheck ? .on : .off; m.addItem(auto)
        m.addItem(.separator())
        let ver = NSMenuItem(title: "Spoke \(Updater.currentVersion)", action: nil, keyEquivalent: ""); ver.isEnabled = false; m.addItem(ver)
        let coffee = NSMenuItem(title: "☕ Buy me a coffee", action: #selector(openCoffee), keyEquivalent: ""); coffee.target = self; m.addItem(coffee)
        let about = NSMenuItem(title: "Spoke on GitHub", action: #selector(openRepo), keyEquivalent: ""); about.target = self; m.addItem(about)
        m.addItem(NSMenuItem(title: "Quit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        statusItem.menu = m
    }

    // MARK: updates

    func scheduleUpdateChecks() {
        // look once shortly after launch, then about once a day while running
        DispatchQueue.main.asyncAfter(deadline: .now() + 8) { [weak self] in self?.autoCheckIfDue() }
        Timer.scheduledTimer(withTimeInterval: 3600, repeats: true) { [weak self] _ in self?.autoCheckIfDue() }
    }

    func autoCheckIfDue() {
        guard Updater.shared.autoCheck else { return }
        let last = UserDefaults.standard.object(forKey: "lastUpdateCheck") as? Date ?? .distantPast
        if Date().timeIntervalSince(last) > 22 * 3600 { checkForUpdates(manual: false, install: false) }
    }

    func checkForUpdates(manual: Bool, install: Bool) {
        Updater.shared.check { [weak self] rel, err in
            guard let self = self else { return }
            self.statusItem.button?.title = Updater.shared.available != nil ? " ↑" : ""
            self.rebuildMenu()
            if install, let r = Updater.shared.available { self.startInstall(r); return }
            guard manual else { return }
            if let r = Updater.shared.available { self.promptUpdate(); _ = r }
            else {
                NSApp.activate(ignoringOtherApps: true)
                let a = NSAlert()
                a.messageText = err == nil ? "Spoke is up to date" : "Could not check for updates"
                a.informativeText = err ?? "You have version \(Updater.currentVersion)."
                a.runModal()
            }
        }
    }

    @objc func manualCheck() { checkForUpdates(manual: true, install: false) }
    @objc func toggleAutoUpdate() { Updater.shared.autoCheck.toggle(); rebuildMenu() }

    @objc func promptUpdate() {
        guard let r = Updater.shared.available else { return }
        NSApp.activate(ignoringOtherApps: true)
        let a = NSAlert()
        a.messageText = "Spoke \(r.version) is available"
        let notes = r.notes.trimmingCharacters(in: .whitespacesAndNewlines)
        a.informativeText = "You have \(Updater.currentVersion).\n\n" + String(notes.prefix(600)) +
            "\n\nSpoke will restart. Because the app is not signed with a paid Apple Developer ID, macOS may ask you to allow Accessibility and Input Monitoring again after an update."
        a.addButton(withTitle: "Update now")
        a.addButton(withTitle: "Release notes")
        a.addButton(withTitle: "Later")
        switch a.runModal() {
        case .alertFirstButtonReturn: startInstall(r)
        case .alertSecondButtonReturn: NSWorkspace.shared.open(r.page)
        default: break
        }
    }

    func startInstall(_ r: Updater.Release) {
        statusItem.button?.title = " …"
        Updater.shared.install(r) { [weak self] msg in
            self?.statusItem.button?.title = " ↑"
            NSApp.activate(ignoringOtherApps: true)
            let a = NSAlert(); a.alertStyle = .warning; a.messageText = "Update failed"; a.informativeText = msg
            a.addButton(withTitle: "Open release page"); a.addButton(withTitle: "OK")
            if a.runModal() == .alertFirstButtonReturn { NSWorkspace.shared.open(r.page) }
        }
    }

    @objc func showWheel() { DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { if let w = self.activeWheel { self.controller.show(w) } } }
    @objc func pickWheel(_ s: NSMenuItem) {
        let all = PackStore.shared.wheels
        if s.tag < all.count { UserDefaults.standard.set(all[s.tag].key, forKey: "activeWheel") }
        rebuildMenu()
    }
    @objc func pickTrigger(_ s: NSMenuItem) { triggerIndex = s.tag; registerAll(); rebuildMenu() }
    @objc func reloadPacks() { PackStore.shared.reload(); packsChanged() }
    @objc func openPacksFolder() { try? FileManager.default.createDirectory(at: PackStore.userDir, withIntermediateDirectories: true); NSWorkspace.shared.open(PackStore.userDir) }
    @objc func openCoffee() { NSWorkspace.shared.open(URL(string: coffeeURL)!) }
    @objc func openRepo() { NSWorkspace.shared.open(URL(string: repoURL)!) }
    @objc func showErrors() {
        NSApp.activate(ignoringOtherApps: true)
        let a = NSAlert(); a.messageText = "Packs that failed to load"
        a.informativeText = PackStore.shared.errors.joined(separator: "\n\n"); a.runModal()
    }
    @objc func toggleLogin() {
        do { if SMAppService.mainApp.status == .enabled { try SMAppService.mainApp.unregister() } else { try SMAppService.mainApp.register() } } catch { NSSound.beep() }
        rebuildMenu()
    }

    @objc func installPack() {
        NSApp.activate(ignoringOtherApps: true)
        let panel = NSOpenPanel()
        panel.message = "Choose a .spoke file, a pack folder or a .zip"
        panel.canChooseFiles = true; panel.canChooseDirectories = true; panel.allowsMultipleSelection = true
        guard panel.runModal() == .OK else { return }
        Sharing.importFiles(panel.urls)
    }

    func application(_ application: NSApplication, open urls: [URL]) { Sharing.importFiles(urls) }
}

// Headless helpers:  Spoke --check-update   |   Spoke --update-now
if CommandLine.arguments.contains("--check-update") {
    let sem = DispatchSemaphore(value: 0)
    Updater.shared.check { rel, err in
        print("current \(Updater.currentVersion) latest \(rel?.version ?? "?") newer \(Updater.shared.available != nil) \(err ?? "")")
        sem.signal()
    }
    while sem.wait(timeout: .now() + 0.05) == .timedOut { RunLoop.main.run(until: Date().addingTimeInterval(0.05)) }
    exit(0)
}

/// Lets menu commands reach the editor's model without owning it.
enum EditorBridge {
    static var undoManager: UndoManager?
    static var go: (Page) -> Void = { _ in }
    static var newPack: () -> Void = {}
}

let app = NSApplication.shared
app.setActivationPolicy(.regular)
let delegate = AppDelegate()
app.delegate = delegate
app.run()
