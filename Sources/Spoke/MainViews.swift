import SwiftUI
import ServiceManagement

// MARK: - Root

struct RootView: View {
    @StateObject private var model = EditorModel()

    var body: some View {
        NavigationSplitView {
            Sidebar(model: model)
                .navigationSplitViewColumnWidth(min: 220, ideal: 240, max: 300)
        } detail: {
            switch model.page {
            case .packs: PacksView(model: model)
            case .settings: SettingsView(model: model)
            case .wheel: EditorView(model: model)
            case nil: Text("Pick a wheel").foregroundColor(.secondary)
            }
        }
        .frame(minWidth: 960, minHeight: 640)
        .onReceive(NotificationCenter.default.publisher(for: .spokePacksChanged)) { _ in model.reload() }
        .onAppear {
            EditorBridge.go = { p in model.page = p }
            EditorBridge.newPack = { model.newPack() }
        }
    }
}

extension Notification.Name { static let spokePacksChanged = Notification.Name("spokePacksChanged") }

// MARK: - Sidebar

struct Sidebar: View {
    @ObservedObject var model: EditorModel

    var body: some View {
        List(selection: Binding(get: { model.page }, set: { model.page = $0; model.path = []; model.selected = nil })) {
            ForEach(model.packs) { p in
                Section {
                    ForEach(p.pack.wheels, id: \.id) { w in
                        HStack {
                            Label(w.name, systemImage: (w.apps?.isEmpty ?? true) ? "circle.hexagongrid.fill" : "app.badge.fill")
                            Spacer()
                            if let a = w.apps, let first = a.first { Image(nsImage: appIcon(first)).resizable().frame(width: 16, height: 16).help("Opens in " + a.map(appName).joined(separator: ", ")) }
                            if AppDelegate.shared?.activeWheel?.key == p.id + "/" + w.id { Image(systemName: "checkmark.circle.fill").foregroundColor(.accentColor).help("The wheel that opens when you use the trigger") }
                        }.tag(Page.wheel(p.id + "/" + w.id))
                    }
                } header: {
                    HStack(spacing: 6) {
                        Text(p.pack.name)
                        if p.bundled { Text("BUILT-IN").font(.system(size: 8, weight: .bold)).padding(.horizontal, 4).padding(.vertical, 1).background(Color.secondary.opacity(0.25)).cornerRadius(3) }
                    }
                }
            }
            Section("Spoke") {
                Label("Packs", systemImage: "square.grid.2x2.fill").tag(Page.packs)
                Label("Settings", systemImage: "gearshape.fill").tag(Page.settings)
            }
        }
        .listStyle(.sidebar)
        .safeAreaInset(edge: .bottom) {
            Button { model.newPack() } label: { Label("New wheel", systemImage: "plus.circle.fill").frame(maxWidth: .infinity) }
                .buttonStyle(.borderedProminent).controlSize(.large).padding(12)
        }
    }
}

// MARK: - Editor

struct EditorView: View {
    @ObservedObject var model: EditorModel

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
                        WheelPreview(items: items, pack: c.pack, title: c.wheel.name, backTitle: parent, selected: $model.selected, onCenter: { model.up() })
                        Spacer(minLength: 0)
                        buttonList(items)
                    }
                    .padding(20)
                    .frame(minWidth: 460)
                    .background(LinearGradient(colors: [Color(red: 0.12, green: 0.1, blue: 0.2), Color(red: 0.07, green: 0.06, blue: 0.12)], startPoint: .top, endPoint: .bottom))

                    Group {
                        if let s = model.selected, s < items.count { InspectorView(model: model, index: s).id(items[s].uid) }
                        else { wheelSettings(c) }
                    }
                    .frame(minWidth: 340, idealWidth: 380)
                }
            }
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
                Label(isActive ? "In use" : "Use this wheel", systemImage: isActive ? "checkmark.circle.fill" : "circle")
            }.disabled(isActive)
            Button { AppDelegate.shared?.preview(c.pack.id + "/" + c.wheel.id) } label: { Label("Try it", systemImage: "play.fill") }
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
            .padding(10).background(Color.white.opacity(0.07)).cornerRadius(10)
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
                Button { model.addItem() } label: { Label("Add button", systemImage: "plus") }.disabled(model.readOnly || items.count >= 12)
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
                            .background(model.selected == i ? Color.accentColor.opacity(0.35) : Color.white.opacity(0.08)).cornerRadius(8)
                        }.buttonStyle(.plain)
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
                    HStack(alignment: .top, spacing: 12) {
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
                        Button("Duplicate") { model.duplicate(p.id) }
                        Button { NSWorkspace.shared.activateFileViewerSelecting([p.dir]) } label: { Image(systemName: "folder") }.help("Show in Finder")
                        if !p.bundled { Button(role: .destructive) { model.delete(p.id) } label: { Image(systemName: "trash") }.help("Move to Trash") }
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
    @State private var trusted = AXIsProcessTrusted()
    @State private var trigger = AppDelegate.shared?.triggerIndex ?? 0
    @State private var login = SMAppService.mainApp.status == .enabled
    @State private var auto = Updater.shared.autoCheck
    @State private var openAtLaunch = UserDefaults.standard.object(forKey: "openWindowAtLaunch") as? Bool ?? true
    @State private var updateMessage = ""

    var body: some View {
        Form {
            Section("Open the wheel") {
                Picker("Trigger", selection: Binding(get: { trigger }, set: { trigger = $0; AppDelegate.shared?.triggerIndex = $0; AppDelegate.shared?.registerAll() })) {
                    ForEach(Array(triggerPresets.enumerated()), id: \.offset) { i, p in Text(p.title).tag(i) }
                }
                Text("Hold the key, point, let go. A quick tap leaves the wheel open so you can click. A middle or side mouse button works too.").font(.caption).foregroundColor(.secondary)
                Picker("Wheel in use", selection: Binding(get: { AppDelegate.shared?.activeWheel?.key ?? "" }, set: { AppDelegate.shared?.setActive($0); model.objectWillChange.send() })) {
                    ForEach(PackStore.shared.wheels, id: \.key) { w in Text("\(w.def.name) — \(w.pack.pack.name)").tag(w.key) }
                }
            }

            Section("Permissions") {
                HStack {
                    Image(systemName: trusted ? "checkmark.circle.fill" : "exclamationmark.triangle.fill").foregroundColor(trusted ? .green : .orange)
                    Text(trusted ? "Spoke can see the trigger key." : "Spoke can't see the trigger key yet. Until you allow it, ⌥ Space opens the wheel.")
                    Spacer()
                    Button("Check again") { trusted = AXIsProcessTrusted(); if trusted { AppDelegate.shared?.registerAll() } }
                }
                HStack {
                    Button("Open Accessibility") { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!) }
                    Button("Open Input Monitoring") { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent")!) }
                }
                Text("Switch Spoke on in both lists. If it is already there, remove it with − and add it again; macOS forgets it after an update.").font(.caption).foregroundColor(.secondary)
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
                Text("The only thing Spoke sends over the network is this check: an anonymous request to GitHub for the latest release.").font(.caption).foregroundColor(.secondary)
            }

            Section("About") {
                Text("Spoke is open source and community driven.")
                HStack {
                    Link("GitHub", destination: URL(string: "https://github.com/\(Updater.repo)")!)
                    Link("Report a bug", destination: URL(string: "https://github.com/\(Updater.repo)/issues")!)
                    Link("Make a pack", destination: URL(string: "https://github.com/\(Updater.repo)/blob/main/docs/PACKS.md")!)
                }
            }
        }
        .formStyle(.grouped)
        .onAppear { trusted = AXIsProcessTrusted() }
    }
}
