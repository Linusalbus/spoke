import SwiftUI
import ServiceManagement
import UniformTypeIdentifiers

// MARK: - Root

struct RootView: View {
    @StateObject private var model = EditorModel()
    @State private var dropping = false
    @State private var lastWheelPage: Page?
    @AppStorage("accentHex") private var accentHex = ""
    @AppStorage("appAppearance") private var appAppearance = "system"

    var body: some View {
        Group {
            if model.page == .settings {
                VStack(spacing: 0) {
                    HStack {
                        Button { model.page = lastWheelPage ?? AppDelegate.shared?.activeWheel.map { Page.wheel($0.key) } } label: { Label("Back to wheels", systemImage: "chevron.left") }
                            .buttonStyle(.borderless)
                        Spacer()
                    }.padding(.horizontal, 16).padding(.vertical, 10)
                    Divider()
                    SettingsView(model: model)
                }
            } else {
                NavigationSplitView {
                    Sidebar(model: model)
                        .navigationSplitViewColumnWidth(min: 220, ideal: 240, max: 300)
                } detail: {
                    switch model.page {
                    case .packs: PacksView(model: model)
                    case .wheel: EditorView(model: model)
                    default: Text("Pick a wheel").foregroundColor(.secondary)
                    }
                }
            }
        }
        .onChange(of: model.page) { p in if case .wheel = p { lastWheelPage = p } }
        .frame(minWidth: 960, minHeight: 640)
        .tint(parseColor(accentHex).map { Color(nsColor: $0) } ?? .accentColor)
        .onChange(of: appAppearance) { _ in ThemeStore.applyAppAppearance() }
        .onReceive(NotificationCenter.default.publisher(for: .spokePacksChanged)) { _ in model.reload() }
        .onDrop(of: [UTType.fileURL], isTargeted: $dropping) { providers in
            for p in providers {
                _ = p.loadObject(ofClass: URL.self) { url, _ in
                    if let url = url, !["png", "jpg", "jpeg", "gif", "tiff", "heic", "webp", "icns"].contains(url.pathExtension.lowercased()) {
                        DispatchQueue.main.async { Sharing.importFiles([url]) }
                    }
                }
            }
            return true
        }
        .overlay {
            if dropping {
                ZStack {
                    Color.black.opacity(0.55)
                    VStack(spacing: 10) {
                        Image(systemName: "square.and.arrow.down.on.square.fill").font(.system(size: 54))
                        Text("Drop to add this wheel").font(.title2.bold())
                    }.foregroundColor(.white)
                }
                .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Color.accentColor, style: StrokeStyle(lineWidth: 4, dash: [10])).padding(10))
                .allowsHitTesting(false)
            }
        }
        .onAppear {
            EditorBridge.undoManager = model.undoManager
            EditorBridge.go = { p in model.page = p }
            EditorBridge.newPack = { model.newPack() }
        }
    }
}

extension Notification.Name { static let spokePacksChanged = Notification.Name("spokePacksChanged") }

// MARK: - Sidebar

struct Sidebar: View {
    @ObservedObject var model: EditorModel
    @State private var hovered: String?
    @State private var hoverWork: DispatchWorkItem?
    private struct Row { let key: String; let pack: EditablePack; let wheel: WheelDef }
    private func rename(_ key: String, current: String) {
        let a = NSAlert()
        a.messageText = "Rename wheel"
        let f = NSTextField(frame: NSRect(x: 0, y: 0, width: 260, height: 24)); f.stringValue = current
        a.accessoryView = f
        a.addButton(withTitle: "Rename"); a.addButton(withTitle: "Cancel")
        a.window.initialFirstResponder = f
        if a.runModal() == .alertFirstButtonReturn { model.renameWheel(key, to: f.stringValue) }
    }

    private func confirmDelete(_ key: String, name: String) {
        let a = NSAlert()
        a.messageText = "Delete \"\(name)\"?"
        a.informativeText = "If it is the only wheel in its pack, the pack is moved to the Trash. Otherwise the wheel is removed from its pack."
        a.alertStyle = .warning
        a.addButton(withTitle: "Delete"); a.addButton(withTitle: "Cancel")
        if a.runModal() == .alertFirstButtonReturn { model.deleteWheel(key) }
    }

    private var rows: [Row] { model.packs.flatMap { p in p.pack.wheels.map { Row(key: p.id + "/" + $0.id, pack: p, wheel: $0) } } }

    var body: some View {
        List(selection: Binding(get: { model.page }, set: { model.page = $0; model.path = []; model.selected = nil })) {
            Section {
                Label {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Settings").fontWeight(.semibold)
                        Text("Trigger key, permissions, updates").font(.caption2).foregroundColor(.secondary)
                    }
                } icon: { Image(systemName: "gearshape.fill").foregroundColor(.accentColor) }
                .padding(.vertical, 3).tag(Page.settings)
                Label("Packs", systemImage: "square.grid.2x2.fill").tag(Page.packs)
            }
            Section {
                ForEach(rows, id: \.key) { r in
                    let active = AppDelegate.shared?.activeWheel?.key == r.key
                    HStack(spacing: 6) {
                        Label(r.wheel.name, systemImage: (r.wheel.apps?.isEmpty ?? true) ? "circle.hexagongrid.fill" : "app.badge.fill")
                        Spacer()
                        if let a = r.wheel.apps, let first = a.first { Image(nsImage: appIcon(first)).resizable().frame(width: 16, height: 16).help("Equipped in " + a.map(appName).joined(separator: ", ")) }
                        if active {
                            Text("DEFAULT").font(.system(size: 8, weight: .bold)).padding(.horizontal, 5).padding(.vertical, 2)
                                .background(Color.accentColor.opacity(0.9)).foregroundColor(.white).cornerRadius(4)
                                .help("The wheel that opens when you use the trigger")
                        }
                    }
                    .contentShape(Rectangle())
                    .tag(Page.wheel(r.key))
                    .onHover { inside in
                        hoverWork?.cancel()
                        if inside {
                            // only show the preview once the pointer has rested on the row, so sweeping past does not flash it
                            let w = DispatchWorkItem { hovered = r.key }
                            hoverWork = w
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.7, execute: w)
                        } else if hovered == r.key { hovered = nil }
                    }
                    .popover(isPresented: Binding(get: { hovered == r.key }, set: { if !$0, hovered == r.key { hovered = nil } }), arrowEdge: .trailing) {
                        WheelPreview(items: r.wheel.items, pack: r.pack, title: r.wheel.name, backTitle: nil, selected: .constant(nil), size: 280, wheelAccent: r.wheel.accent)
                            .allowsHitTesting(false).padding(16)
                    }
                    .contextMenu {
                        Button("Use as default") { AppDelegate.shared?.setActive(r.key); model.objectWillChange.send() }
                        Button("Rename…") { rename(r.key, current: r.wheel.name) }
                        Button("Duplicate") { model.duplicateWheel(r.key) }
                        Button("Share…") { Sharing.exportInteractive(r.pack) }
                        Divider()
                        Button("Delete…", role: .destructive) { confirmDelete(r.key, name: r.wheel.name) }.disabled(r.pack.bundled)
                    }
                }
            } header: { Text("Wheels") }
        }
        .listStyle(.sidebar)
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 8) {
                Button { model.newPack() } label: { Label("New wheel", systemImage: "plus.circle.fill").frame(maxWidth: .infinity) }
                    .buttonStyle(.borderedProminent).controlSize(.large)
                Link(destination: URL(string: coffeeURL)!) { Label("Buy me a coffee", systemImage: "cup.and.saucer.fill").frame(maxWidth: .infinity) }
                    .buttonStyle(.bordered).controlSize(.regular)
            }.padding(12)
        }
    }
}

func triggerShortTitle() -> String {
    let t = triggerPresets[min(max(AppDelegate.shared?.triggerIndex ?? 0, 0), triggerPresets.count - 1)].title
    return String(t.split(separator: "(")[0]).trimmingCharacters(in: .whitespaces)
}

// MARK: - Editor

struct EditorView: View {
    @ObservedObject var model: EditorModel
    @State private var library: LibraryTarget?
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        if let c = model.current {
            let items = model.items
            let parent: String? = model.path.isEmpty ? nil : (model.path.count >= 2 ? "Submenu" : c.wheel.name)
            VStack(spacing: 0) {
                header(c)
                HSplitView {
                    VStack(spacing: 14) {
                        banner(c)
                        if !model.path.isEmpty {
                            HStack { Button { model.up() } label: { Label("Back to \(parent ?? c.wheel.name)", systemImage: "chevron.left") }.buttonStyle(.borderless); Spacer() }
                        }
                        Spacer(minLength: 0)
                        WheelPreview(items: items, pack: c.pack, title: c.wheel.name, backTitle: parent, selected: $model.selected,
                                     onCenter: { model.up() }, onSwap: { model.swapItems($0, $1) }, onDropImage: { model.setImage($0, url: $1) }, wheelAccent: c.wheel.accent)
                        Text("Click a slice to edit it. Drag one onto another to swap them. Drop an image on a slice to use it as its icon.")
                            .font(.caption).foregroundColor(.secondary).multilineTextAlignment(.center)
                        Spacer(minLength: 0)
                        buttonList(items)
                    }
                    .padding(20)
                    .frame(minWidth: 460)
                    .background(LinearGradient(colors: scheme == .dark
                        ? [Color(red: 0.12, green: 0.1, blue: 0.2), Color(red: 0.07, green: 0.06, blue: 0.12)]
                        : [Color(red: 0.95, green: 0.94, blue: 0.99), Color(red: 0.88, green: 0.87, blue: 0.96)], startPoint: .top, endPoint: .bottom))

                    Group {
                        if let s = model.selected, s < items.count { InspectorView(model: model, index: s, onChange: { library = .replace(s) }).id(items[s].uid) }
                        else { wheelSettings(c) }
                    }
                    .frame(minWidth: 340, idealWidth: 380)
                }
            }
            .sheet(item: $library) { t in LibraryView(model: model, target: t, onClose: { library = nil }) }
        }
    }

    private func header(_ c: (pack: EditablePack, wheel: WheelDef)) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 1) {
                Text(c.wheel.name).font(.title2.bold())
                Text(c.pack.pack.name + (c.pack.bundled ? " · built-in" : "")).font(.caption).foregroundColor(.secondary)
            }
            Spacer()
            let isActive = AppDelegate.shared?.activeWheel?.key == c.pack.id + "/" + c.wheel.id
            Button { AppDelegate.shared?.setActive(c.pack.id + "/" + c.wheel.id); model.objectWillChange.send() } label: {
                Label(isActive ? "Default" : "Use as default", systemImage: isActive ? "checkmark.circle.fill" : "circle")
            }.disabled(isActive).help("The wheel that opens when you use the trigger")
            Button { library = .add } label: { Label("Library", systemImage: "square.grid.2x2.fill") }
                .help("Browse every shortcut, app and website by category")
            Button { AppDelegate.shared?.preview(c.pack.id + "/" + c.wheel.id) } label: { Label("Try it", systemImage: "play.fill") }
            Menu {
                Button { model.duplicateWheel() } label: { Label("Duplicate wheel", systemImage: "plus.square.on.square") }
                Button { Sharing.exportInteractive(c.pack) } label: { Label("Share as .spoke file…", systemImage: "square.and.arrow.up") }
                Divider()
                Button { model.page = .settings } label: { Label("Trigger: " + triggerShortTitle() + "…", systemImage: "keyboard") }
            } label: { Image(systemName: "ellipsis.circle") }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().help("More: duplicate, share, trigger")
        }
        .padding(.horizontal, 20).padding(.vertical, 12)
        .background(.bar)
    }

    @ViewBuilder
    private func banner(_ c: (pack: EditablePack, wheel: WheelDef)) -> some View {
        if c.pack.bundled {
            HStack {
                Image(systemName: "shippingbox.fill")
                Text("Built-in wheel. Change anything and Spoke saves it as your own copy.").font(.callout)
                Spacer()
            }
            .padding(10).background(Color.primary.opacity(0.07)).cornerRadius(10)
        } else if model.isModifiedBuiltIn(c.pack.id) {
            HStack {
                Image(systemName: "pencil.circle.fill")
                Text("You have changed this built-in wheel.").font(.callout)
                Spacer()
                Button("Reset to original") { model.resetToOriginal(c.pack.id) }
            }
            .padding(10).background(Color.accentColor.opacity(0.18)).cornerRadius(10)
        }
    }

    private func addApp(_ id: String) {
        model.mutateWheel { w in var a = w.apps ?? []; if !a.contains(id) { a.append(id) }; w.apps = a }
    }

    private func chooseApp() {
        let p = NSOpenPanel()
        p.allowedContentTypes = [.application]; p.directoryURL = URL(fileURLWithPath: "/Applications"); p.allowsMultipleSelection = false
        if p.runModal() == .OK, let u = p.url, let id = Bundle(url: u)?.bundleIdentifier { addApp(id) }
    }

    private func buttonList(_ items: [Item]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Buttons").font(.headline); Text("\(items.count) of 12").font(.caption).foregroundColor(.secondary)
                Spacer()
                Stepper("Slots", value: Binding(get: { items.count }, set: { model.setSlotCount($0) }), in: 2...12).fixedSize()
                Button { library = .add } label: { Label("Add button", systemImage: "plus") }.disabled(items.count >= 12)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(Array(items.enumerated()), id: \.element.uid) { i, it in
                        Button { model.selected = i } label: {
                            HStack(spacing: 6) {
                                Circle().fill(Color(nsColor: parseColor(it.color) ?? .systemPurple)).frame(width: 9, height: 9)
                                Text(it.name).lineLimit(1)
                                if it.items != nil { Image(systemName: "chevron.right").font(.caption2) }
                            }
                            .padding(.horizontal, 10).padding(.vertical, 6)
                            .background(model.selected == i ? Color.accentColor.opacity(0.35) : Color.primary.opacity(0.08)).cornerRadius(8)
                        }.buttonStyle(.plain)
                        .onDrag { NSItemProvider(object: "\(i)" as NSString) }
                        .onDrop(of: [UTType.text], isTargeted: nil) { providers in
                            providers.first?.loadObject(ofClass: NSString.self) { obj, _ in
                                if let t = obj as? String, let from = Int(t) { DispatchQueue.main.async { model.swapItems(from, i) } }
                            }
                            return true
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func wheelSettings(_ c: (pack: EditablePack, wheel: WheelDef)) -> some View {
        Form {
            Section("This wheel") {
                TextField("Name", text: Binding(get: { c.wheel.name }, set: { v in model.mutateWheel { $0.name = v } }))
                ShortcutRow(value: Binding(get: { c.wheel.hotkey ?? "" }, set: { v in model.mutateWheel { $0.hotkey = v.isEmpty ? nil : v } }), title: "Own shortcut", disabled: false)
                Text("Give a wheel its own shortcut, for example opt+space, to open it directly. Without one it opens from your trigger when it is the chosen wheel.").font(.caption).foregroundColor(.secondary)
                VStack(alignment: .leading, spacing: 8) {
                    Text("Accent colour of this wheel")
                    HStack(spacing: 8) {
                        Button { model.mutateWheel { $0.accent = nil } } label: {
                            Text("Default").font(.caption).padding(.horizontal, 8).padding(.vertical, 5)
                                .background(c.wheel.accent == nil ? Color.accentColor.opacity(0.3) : Color.primary.opacity(0.08)).cornerRadius(6)
                        }.buttonStyle(.plain).help("Use the accent from Settings")
                        ForEach(accentChoices, id: \.hex) { a in
                            Button { model.mutateWheel { $0.accent = a.hex } } label: {
                                Circle().fill(Color(nsColor: parseColor(a.hex)!)).frame(width: 22, height: 22)
                                    .overlay(Circle().stroke(Color.primary, lineWidth: (c.wheel.accent ?? "").lowercased() == a.hex.lowercased() ? 2 : 0).padding(-3))
                            }.buttonStyle(.plain).help(a.name)
                        }
                        ColorPicker("", selection: Binding(get: { Color(nsColor: parseColor(c.wheel.accent ?? "") ?? .systemPurple) }, set: { v in model.mutateWheel { $0.accent = hexString(v) } })).labelsHidden()
                    }
                    Text("Colours the hovered slice and the centre ring of this wheel only.").font(.caption).foregroundColor(.secondary)
                }
            }
            Section("Only in certain apps") {
                let apps = c.wheel.apps ?? []
                if apps.isEmpty {
                    Text("This wheel opens everywhere. Add an app and it opens only while that app is in front, taking the place of your usual wheel.").font(.caption).foregroundColor(.secondary)
                }
                ForEach(apps, id: \.self) { id in
                    HStack {
                        Image(nsImage: appIcon(id)).resizable().frame(width: 22, height: 22)
                        Text(appName(id))
                        Spacer()
                        Button { model.mutateWheel { $0.apps = ($0.apps ?? []).filter { $0 != id }; if $0.apps?.isEmpty == true { $0.apps = nil } } } label: { Image(systemName: "minus.circle") }
                            .buttonStyle(.borderless)
                    }
                }
                HStack {
                    Menu("Add a running app") {
                        ForEach(runningApps(), id: \.id) { a in Button(a.name) { addApp(a.id) } }
                    }
                    Button("Choose app…") { chooseApp() }
                }
            }
            do {
                Section("Pack") {
                    TextField("Pack name", text: Binding(get: { c.pack.pack.name }, set: { v in model.mutatePack(c.pack.id) { $0.name = v } }))
                    TextField("Author", text: Binding(get: { c.pack.pack.author ?? "" }, set: { v in model.mutatePack(c.pack.id) { $0.author = v.isEmpty ? nil : v } }))
                    TextField("Description", text: Binding(get: { c.pack.pack.description ?? "" }, set: { v in model.mutatePack(c.pack.id) { $0.description = v.isEmpty ? nil : v } }), axis: .vertical)
                    HStack {
                        Button("Add another wheel") { model.addWheel(to: c.pack.id) }
                        Spacer()
                        Button("Delete this wheel", role: .destructive) { model.deleteCurrentWheel() }
                    }
                }
            }
            Section { Text("Click a slice, or a button below the wheel, to edit it.").foregroundColor(.secondary) }
        }.formStyle(.grouped)
    }
}

struct ShortcutRow: View {
    @Binding var value: String
    var title: String
    var disabled = false
    @State private var recording = false
    @State private var monitor: Any?

    var body: some View {
        HStack {
            TextField(title, text: $value, prompt: Text("opt+space"))
            Button(recording ? "Press keys…" : "Record") {
                if recording { stop(); return }
                recording = true
                monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { e in
                    if e.keyCode != 53, let n = KeyCombo.name(code: Int(e.keyCode), flags: e.modifierFlags) { value = n }
                    stop(); return nil
                }
            }
        }
        .disabled(disabled)
        .onDisappear { stop() }
    }
    private func stop() { recording = false; if let m = monitor { NSEvent.removeMonitor(m); monitor = nil } }
}

func appName(_ bundleID: String) -> String {
    guard let u = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return bundleID }
    return FileManager.default.displayName(atPath: u.path).replacingOccurrences(of: ".app", with: "")
}

func appIcon(_ bundleID: String) -> NSImage {
    guard let u = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return NSImage(systemSymbolName: "app", accessibilityDescription: nil) ?? NSImage() }
    return NSWorkspace.shared.icon(forFile: u.path)
}

func runningApps() -> [(id: String, name: String)] {
    NSWorkspace.shared.runningApplications
        .filter { $0.activationPolicy == .regular && $0.bundleIdentifier != nil && $0.bundleIdentifier != Bundle.main.bundleIdentifier }
        .map { (id: $0.bundleIdentifier!, name: $0.localizedName ?? $0.bundleIdentifier!) }
        .sorted { $0.name.lowercased() < $1.name.lowercased() }
}

// MARK: - Packs

struct PacksView: View {
    @ObservedObject var model: EditorModel

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Packs").font(.title2.bold())
                Spacer()
                Button("Install pack…") { AppDelegate.shared?.installPack() }
                Button("Open folder") { AppDelegate.shared?.openPacksFolder() }
                Button("Reload") { AppDelegate.shared?.reloadPacks() }
            }.padding(.horizontal, 20).padding(.vertical, 12).background(.bar)

            List {
                ForEach(model.packs) { p in
                    HStack(alignment: .center, spacing: 14) {
                        Image(systemName: p.bundled ? "shippingbox.fill" : "person.crop.square.fill").font(.title2).foregroundColor(.accentColor).frame(width: 30)
                        VStack(alignment: .leading, spacing: 3) {
                            HStack {
                                Text(p.pack.name).font(.headline)
                                if let v = p.pack.version { Text("v" + v).font(.caption).foregroundColor(.secondary) }
                                if p.loaded.runsCode { Label("runs commands", systemImage: "terminal").font(.caption2).foregroundColor(.orange) }
                            }
                            if let d = p.pack.description { Text(d).font(.callout).foregroundColor(.secondary) }
                            Text("\(p.pack.wheels.count) wheel\(p.pack.wheels.count == 1 ? "" : "s")" + (p.pack.author.map { " · by \($0)" } ?? "") + (p.bundled ? " · built-in" : " · yours"))
                                .font(.caption).foregroundColor(.secondary)
                        }
                        Spacer()
                        HStack(spacing: 8) {
                            Button { Sharing.exportInteractive(p) } label: { Image(systemName: "square.and.arrow.up").frame(width: 22) }.help("Share as a .spoke file")
                            Button { model.duplicate(p.id) } label: { Text("Duplicate").frame(width: 70) }
                            Button { NSWorkspace.shared.activateFileViewerSelecting([p.dir]) } label: { Image(systemName: "folder").frame(width: 22) }.help("Show in Finder")
                            Button(role: .destructive) { model.delete(p.id) } label: { Image(systemName: "trash").frame(width: 22) }
                                .help("Move to Trash").opacity(p.bundled ? 0 : 1).disabled(p.bundled)
                        }.controlSize(.regular).fixedSize()
                    }.padding(.vertical, 6)
                }
            }
            HStack {
                Text("Want more? Packs are shared by the community.").foregroundColor(.secondary)
                Link("Browse packs on GitHub", destination: URL(string: "https://github.com/\(Updater.repo)/tree/main/packs")!)
                Spacer()
                Link("How to make one", destination: URL(string: "https://github.com/\(Updater.repo)/blob/main/docs/PACKS.md")!)
            }.padding(14).background(.bar)
        }
    }
}

// MARK: - Settings

struct SettingsView: View {
    @ObservedObject var model: EditorModel
    @State private var missing = AppDelegate.missingPermissions()
    @State private var trigger = AppDelegate.shared?.triggerIndex ?? 0
    @State private var login = SMAppService.mainApp.status == .enabled
    @State private var auto = Updater.shared.autoCheck
    @State private var openAtLaunch = UserDefaults.standard.object(forKey: "openWindowAtLaunch") as? Bool ?? true
    @State private var updateMessage = ""
    @AppStorage("appIcon") private var appIcon = "violet"
    @AppStorage("appAppearance") private var appAppearance = "system"
    @AppStorage("wheelSize") private var wheelSize = 1.0
    @AppStorage("wheelOpacity") private var wheelOpacity = 1.0
    @AppStorage("wheelTheme") private var wheelTheme = "dark"
    @AppStorage("accentHex") private var accentHex = ""
    @State private var openMode = AppDelegate.shared?.openMode ?? "hold"

    private func chooseIconImage() {
        let p = NSOpenPanel()
        p.allowedContentTypes = [.png, .jpeg, .image]; p.allowsMultipleSelection = false
        p.message = "Choose a square picture for the Dock icon"
        if p.runModal() == .OK, let u = p.url { IconStore.chooseCustom(u); appIcon = "custom" }
    }

    var body: some View {
        Form {
            Section("Open the wheel") {
                Picker("Trigger", selection: Binding(get: { trigger }, set: { trigger = $0; AppDelegate.shared?.triggerIndex = $0; AppDelegate.shared?.registerAll() })) {
                    ForEach(Array(triggerPresets.enumerated()), id: \.offset) { i, p in Text(p.title).tag(i) }
                }
                Picker("The wheel appears", selection: Binding(get: { openMode }, set: { openMode = $0; AppDelegate.shared?.openMode = $0 })) {
                    Text("While you hold the key").tag("hold")
                    Text("After you let go of the key").tag("release")
                }.pickerStyle(.radioGroup)
                Text(openMode == "hold"
                     ? "Hold the key, point, let go to pick. A quick tap leaves the wheel open so you can click instead."
                     : "Press and hold the key a moment, then let go. The wheel appears under the cursor and you click a button. Click outside or press Esc to close.")
                    .font(.caption).foregroundColor(.secondary)
                Text("A middle or side mouse button works too.").font(.caption).foregroundColor(.secondary)
                Picker("Wheel in use", selection: Binding(get: { AppDelegate.shared?.activeWheel?.key ?? "" }, set: { AppDelegate.shared?.setActive($0); model.objectWillChange.send() })) {
                    ForEach(PackStore.shared.wheels, id: \.key) { w in Text("\(w.def.name) — \(w.pack.pack.name)").tag(w.key) }
                }
            }

            Section("Appearance") {
                Picker("App", selection: $appAppearance) {
                    Text("System").tag("system"); Text("Light").tag("light"); Text("Dark").tag("dark")
                }.pickerStyle(.segmented)
                Picker("Wheel", selection: $wheelTheme) {
                    Text("Dark").tag("dark"); Text("Light").tag("light"); Text("Match the app").tag("auto")
                }.pickerStyle(.segmented)
                LabeledContent("Wheel size") { HStack { Slider(value: $wheelSize, in: 0.6...1.5).frame(width: 260); Text("\(Int(wheelSize * 100))%").monospacedDigit().foregroundColor(.secondary).frame(width: 48, alignment: .trailing) } }
                LabeledContent("Wheel opacity") { HStack { Slider(value: $wheelOpacity, in: 0.3...1).frame(width: 260); Text("\(Int(wheelOpacity * 100))%").monospacedDigit().foregroundColor(.secondary).frame(width: 48, alignment: .trailing) } }
                VStack(alignment: .leading, spacing: 8) {
                    Text("Accent colour")
                    HStack(spacing: 8) {
                        Button { accentHex = "" } label: {
                            Text("Each button's own").font(.caption).padding(.horizontal, 8).padding(.vertical, 5)
                                .background(accentHex.isEmpty ? Color.accentColor.opacity(0.3) : Color.primary.opacity(0.08)).cornerRadius(6)
                        }.buttonStyle(.plain)
                        ForEach(accentChoices, id: \.hex) { a in
                            Button { accentHex = a.hex } label: {
                                Circle().fill(Color(nsColor: parseColor(a.hex)!)).frame(width: 22, height: 22)
                                    .overlay(Circle().stroke(Color.primary, lineWidth: accentHex.lowercased() == a.hex.lowercased() ? 2 : 0).padding(-3))
                            }.buttonStyle(.plain).help(a.name)
                        }
                        ColorPicker("", selection: Binding(get: { Color(nsColor: parseColor(accentHex) ?? .systemPurple) }, set: { accentHex = hexString($0) })).labelsHidden()
                    }
                    Text("The accent colours the hovered slice, the centre ring and the app's buttons.").font(.caption).foregroundColor(.secondary)
                }
            }

            Section("Dock icon") {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(IconStore.variants, id: \.id) { v in
                            Button { appIcon = v.id; IconStore.choose(v.id) } label: {
                                VStack(spacing: 4) {
                                    Image(nsImage: v.id == "violet" ? (NSImage(named: "AppIcon") ?? IconStore.draw(v, size: 128)) : IconStore.draw(v, size: 128)).resizable().frame(width: 58, height: 58)
                                        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.accentColor, lineWidth: appIcon == v.id ? 3 : 0))
                                    Text(v.name).font(.caption2)
                                }
                            }.buttonStyle(.plain)
                        }
                        Button { chooseIconImage() } label: {
                            VStack(spacing: 4) {
                                ZStack {
                                    if appIcon == "custom", let i = IconStore.customImage() { Image(nsImage: i).resizable() }
                                    else { RoundedRectangle(cornerRadius: 14).fill(Color.primary.opacity(0.08)); Image(systemName: "photo.badge.plus").font(.title2) }
                                }.frame(width: 58, height: 58)
                                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.accentColor, lineWidth: appIcon == "custom" ? 3 : 0))
                                Text("Your image").font(.caption2)
                            }
                        }.buttonStyle(.plain)
                    }.padding(.vertical, 4)
                }
                Text("Changes the icon shown in the Dock while Spoke is running. In Finder the icon stays the original.").font(.caption).foregroundColor(.secondary)
            }

            Section("Permissions") {
                ForEach(["Accessibility", "Input Monitoring"], id: \.self) { name in
                    let ok = !missing.contains(name)
                    HStack {
                        Image(systemName: ok ? "checkmark.circle.fill" : "xmark.circle.fill").foregroundColor(ok ? .green : .orange)
                        Text(name)
                        Spacer()
                        if !ok { Button("Open") { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?" + (name == "Accessibility" ? "Privacy_Accessibility" : "Privacy_ListenEvent"))!) } }
                    }
                }
                HStack {
                    Text(missing.isEmpty ? "Spoke can see the trigger key." : "Until \(missing.joined(separator: " and ")) is on, ⌥ Space opens the wheel.").font(.caption).foregroundColor(.secondary)
                    Spacer()
                    Button("Check again") { missing = AppDelegate.missingPermissions(); if missing.isEmpty { AppDelegate.shared?.registerAll() } }
                }
                if !missing.isEmpty { Text("If Spoke is already in the list, remove it with − and add it again; macOS forgets it after an update.").font(.caption).foregroundColor(.secondary) }
            }

            Section("App") {
                Toggle("Launch at login", isOn: Binding(get: { login }, set: { v in
                    do { if v { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() } } catch { NSSound.beep() }
                    login = SMAppService.mainApp.status == .enabled
                }))
                Toggle("Open this window when Spoke starts", isOn: Binding(get: { openAtLaunch }, set: { openAtLaunch = $0; UserDefaults.standard.set($0, forKey: "openWindowAtLaunch") }))
            }

            Section("Updates") {
                HStack {
                    Text("Spoke \(Updater.currentVersion)")
                    Spacer()
                    if let r = Updater.shared.available {
                        Button("Update to \(r.version)…") { AppDelegate.shared?.promptUpdate() }.buttonStyle(.borderedProminent)
                    } else {
                        Button("Check for updates") {
                            updateMessage = "Checking…"
                            Updater.shared.check { rel, err in
                                AppDelegate.shared?.updateBadge()
                                updateMessage = err ?? (Updater.shared.available != nil ? "Version \(rel?.version ?? "") is available." : "You have the latest version.")
                            }
                        }
                    }
                }
                if !updateMessage.isEmpty { Text(updateMessage).font(.caption).foregroundColor(.secondary) }
                Toggle("Check automatically", isOn: Binding(get: { auto }, set: { auto = $0; Updater.shared.autoCheck = $0 }))
                Text("Spoke sends nothing about you. It only asks GitHub for the latest release, and fetches the Proton logos once.").font(.caption).foregroundColor(.secondary)
            }

            Section("About") {
                Text("Spoke is free, open source and community driven. If it saves you time, a coffee keeps it going.")
                Link(destination: URL(string: coffeeURL)!) { Label("Buy me a coffee", systemImage: "cup.and.saucer.fill") }.buttonStyle(.borderedProminent)
                HStack {
                    Link("GitHub", destination: URL(string: "https://github.com/\(Updater.repo)")!)
                    Link("Report a bug", destination: URL(string: "https://github.com/\(Updater.repo)/issues")!)
                    Link("Make a pack", destination: URL(string: "https://github.com/\(Updater.repo)/blob/main/docs/PACKS.md")!)
                }
            }
        }
        .formStyle(.grouped)
        .onAppear { missing = AppDelegate.missingPermissions() }
    }
}
