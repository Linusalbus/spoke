import SwiftUI
import UniformTypeIdentifiers

enum ActionKind: String, CaseIterable, Identifiable {
    case app = "Open an app", url = "Open a link or file", keys = "Press a shortcut", submenu = "Open a submenu", shell = "Run a command", script = "Run AppleScript"
    var id: String { rawValue }
    static func of(_ i: Item) -> ActionKind {
        if i.items != nil { return .submenu }
        if i.app != nil { return .app }
        if i.keys != nil { return .keys }
        if i.shell != nil { return .shell }
        if i.applescript != nil { return .script }
        return .url
    }
}

func hexString(_ c: Color) -> String {
    let n = NSColor(c).usingColorSpace(.sRGB) ?? .purple
    return String(format: "#%02X%02X%02X", Int(round(n.redComponent * 255)), Int(round(n.greenComponent * 255)), Int(round(n.blueComponent * 255)))
}

let symbolChoices = ["star.fill", "envelope.fill", "calendar", "key.fill", "externaldrive.fill", "lock.shield.fill", "doc.text.fill", "creditcard.fill",
    "person.crop.circle.fill", "camera.viewfinder", "lock.fill", "face.smiling", "magnifyingglass", "gearshape.fill", "waveform.path.ecg", "note.text",
    "terminal.fill", "safari", "music.note", "play.fill", "photo.fill", "folder.fill", "globe", "network", "book.fill", "cup.and.saucer.fill", "bolt.fill",
    "heart.fill", "flag.fill", "bell.fill", "cart.fill", "house.fill", "paperplane.fill", "message.fill", "phone.fill", "video.fill", "mic.fill",
    "chevron.left.forwardslash.chevron.right", "cpu", "printer.fill", "gamecontroller.fill", "paintbrush.fill", "wand.and.stars", "lightbulb.fill"]

/// Edits the selected button.
struct InspectorView: View {
    @ObservedObject var model: EditorModel
    let index: Int
    @State private var recording = false
    @State private var monitor: Any?
    @State private var showSymbols = false

    private var item: Item { index < model.items.count ? model.items[index] : Item(name: "") }
    private func set(_ f: @escaping (inout Item) -> Void) { model.updateItem(index, f) }

    private var iconKind: String { item.icon.first.map { $0.split(separator: ":").first.map(String.init) ?? "sf" } ?? "sf" }
    private var iconValue: String {
        guard let f = item.icon.first, let c = f.firstIndex(of: ":") else { return "" }
        return String(f[f.index(after: c)...])
    }

    private func text(_ title: String, _ get: @escaping () -> String, _ put: @escaping (String) -> Void, prompt: String = "") -> some View {
        TextField(title, text: Binding(get: get, set: put), prompt: Text(prompt))
    }

    var body: some View {
        Form {
            Section("Button") {
                text("Name", { item.name }, { v in set { $0.name = v } })
                text("Subtitle", { item.subtitle ?? "" }, { v in set { $0.subtitle = v.isEmpty ? nil : v } }, prompt: "Optional, shown in the middle")
                ColorPicker("Colour", selection: Binding(get: { Color(nsColor: parseColor(item.color) ?? .systemPurple) }, set: { c in set { $0.color = hexString(c) } }))
            }

            Section("Icon") {
                Picker("Kind", selection: Binding(get: { iconKind }, set: { k in setIconKind(k) })) {
                    Text("Symbol").tag("sf"); Text("Emoji").tag("emoji"); Text("Image").tag("img"); Text("App icon").tag("app")
                }.pickerStyle(.segmented)
                switch iconKind {
                case "sf":
                    HStack {
                        text("Symbol name", { iconValue }, { v in set { $0.icon = ["sf:" + v] } })
                        Button { showSymbols.toggle() } label: { Image(systemName: "square.grid.3x3") }
                            .popover(isPresented: $showSymbols) {
                                ScrollView {
                                    LazyVGrid(columns: Array(repeating: GridItem(.fixed(38)), count: 6), spacing: 6) {
                                        ForEach(symbolChoices, id: \.self) { s in
                                            Button { set { $0.icon = ["sf:" + s] }; showSymbols = false } label: { Image(systemName: s).frame(width: 34, height: 30) }.buttonStyle(.bordered)
                                        }
                                    }.padding(10)
                                }.frame(width: 270, height: 260)
                            }
                    }
                case "emoji":
                    text("Emoji", { iconValue }, { v in set { $0.icon = ["emoji:" + String(v.prefix(2))] } })
                case "img":
                    HStack {
                        Text(iconValue.isEmpty ? "No image chosen" : iconValue).foregroundColor(.secondary).lineLimit(1)
                        Spacer()
                        Button("Choose…") { chooseImage() }
                    }
                    Picker("Tile", selection: Binding(get: { item.tile ?? "light" }, set: { v in set { $0.tile = v } })) {
                        Text("On a light tile").tag("light"); Text("Fill the tile").tag("full"); Text("Bare").tag("none")
                    }
                default:
                    Text("Uses the icon of the app this button opens.").font(.callout).foregroundColor(.secondary)
                }
            }

            Section("When you pick it") {
                Picker("Action", selection: Binding(get: { ActionKind.of(item) }, set: { k in changeKind(k) })) {
                    ForEach(ActionKind.allCases) { Text($0.rawValue).tag($0) }
                }
                switch ActionKind.of(item) {
                case .app:
                    HStack {
                        Text(item.app?.first ?? "").foregroundColor(.secondary).lineLimit(1)
                        Spacer()
                        Button("Choose app…") { chooseApp() }
                    }
                    text("If not installed, open", { item.open ?? "" }, { v in set { $0.open = v.isEmpty ? nil : v } }, prompt: "https://… (optional)")
                case .url:
                    text("Link or file", { item.open ?? "" }, { v in set { $0.open = v } }, prompt: "https://… or ~/Documents")
                case .keys:
                    HStack {
                        text("Shortcut", { item.keys ?? "" }, { v in set { $0.keys = v } }, prompt: "cmd+shift+5")
                        Button(recording ? "Press keys…" : "Record") { recording ? stopRecording() : startRecording() }
                    }
                    Text("Sent to the app in front. Needs Accessibility.").font(.caption).foregroundColor(.secondary)
                case .submenu:
                    Button("Edit the submenu →") { model.enter(index) }
                case .shell:
                    TextEditor(text: Binding(get: { item.shell ?? "" }, set: { v in set { $0.shell = v } })).font(.system(.body, design: .monospaced)).frame(height: 80)
                    Text("Runs with zsh. Spoke asks before running commands from packs you install.").font(.caption).foregroundColor(.secondary)
                case .script:
                    TextEditor(text: Binding(get: { item.applescript ?? "" }, set: { v in set { $0.applescript = v } })).font(.system(.body, design: .monospaced)).frame(height: 80)
                }
            }

            Section {
                HStack {
                    Button { model.moveItem(index, by: -1) } label: { Label("Move back", systemImage: "arrow.counterclockwise") }
                    Button { model.moveItem(index, by: 1) } label: { Label("Move forward", systemImage: "arrow.clockwise") }
                    Spacer()
                    Button(role: .destructive) { model.deleteItem(index) } label: { Label("Delete", systemImage: "trash") }
                }
            }
        }
        .formStyle(.grouped)
        .onDisappear { stopRecording() }
    }

    private func setIconKind(_ k: String) {
        set { i in
            switch k {
            case "sf": i.icon = ["sf:star.fill"]
            case "emoji": i.icon = ["emoji:⭐️"]
            case "app": i.icon = i.app?.first.map { ["app:" + $0] } ?? []
            default: i.icon = []
            }
        }
    }

    private func changeKind(_ k: ActionKind) {
        set { i in
            let keepName = i.name
            i.open = nil; i.app = nil; i.keys = nil; i.shell = nil; i.applescript = nil; i.items = nil
            switch k {
            case .app: i.app = ["Safari"]
            case .url: i.open = "https://example.com"
            case .keys: i.keys = "cmd+shift+5"
            case .submenu: i.items = [Item.starter("One"), Item.starter("Two")]
            case .shell: i.shell = "say hello"
            case .script: i.applescript = "display notification \"Hello\" with title \"Spoke\""
            }
            i.name = keepName
        }
    }

    private func chooseApp() {
        let p = NSOpenPanel()
        p.allowedContentTypes = [.application]; p.directoryURL = URL(fileURLWithPath: "/Applications")
        p.canChooseFiles = true; p.allowsMultipleSelection = false
        if p.runModal() == .OK, let u = p.url {
            let name = u.deletingPathExtension().lastPathComponent
            set { i in
                i.app = [u.path.hasPrefix("/Applications/") ? name : u.path]
                if i.icon.first?.hasPrefix("app:") == true || i.icon.isEmpty { i.icon = ["app:" + (u.path.hasPrefix("/Applications/") ? name : u.path)] }
            }
        }
    }

    private func chooseImage() {
        let p = NSOpenPanel()
        p.allowedContentTypes = [.png, .jpeg, .image]; p.allowsMultipleSelection = false
        guard p.runModal() == .OK, let src = p.url, let packID = model.current?.pack.id else { return }
        model.ensureEditable(packID)
        guard let c = model.current else { return }
        let dir = c.pack.dir.appendingPathComponent("icons", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let dest = dir.appendingPathComponent(src.lastPathComponent)
        try? FileManager.default.removeItem(at: dest)
        try? FileManager.default.copyItem(at: src, to: dest)
        set { $0.icon = ["img:icons/" + src.lastPathComponent]; if $0.tile == nil { $0.tile = "light" } }
    }

    private func startRecording() {
        recording = true
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { e in
            if e.keyCode == 53 { stopRecording(); return nil }
            if let name = KeyCombo.name(code: Int(e.keyCode), flags: e.modifierFlags) { set { $0.keys = name } }
            stopRecording()
            return nil
        }
    }
    private func stopRecording() {
        recording = false
        if let m = monitor { NSEvent.removeMonitor(m); monitor = nil }
    }
}
