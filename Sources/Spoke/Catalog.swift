import Cocoa

/// Ready-made buttons grouped by category: system shortcuts, websites, folders, media, and every app on this Mac.
enum Catalog {
    struct Group: Identifiable { var id: String { name }; let name: String; let symbol: String; var items: [Item] }

    private static func keys(_ n: String, _ k: String, _ sf: String, _ c: String) -> Item { var i = Item(name: n); i.icon = ["sf:" + sf]; i.color = c; i.keys = k; return i }
    private static func web(_ n: String, _ u: String, _ sf: String, _ c: String) -> Item { var i = Item(name: n); i.icon = ["sf:" + sf]; i.color = c; i.open = u; return i }
    private static func folder(_ n: String, _ p: String, _ sf: String, _ c: String) -> Item { var i = Item(name: n); i.icon = ["sf:" + sf]; i.color = c; i.open = p; return i }
    private static func script(_ n: String, _ s: String, _ sf: String, _ c: String) -> Item { var i = Item(name: n); i.icon = ["sf:" + sf]; i.color = c; i.applescript = s; return i }
    private static func shell(_ n: String, _ s: String, _ sf: String, _ c: String) -> Item { var i = Item(name: n); i.icon = ["sf:" + sf]; i.color = c; i.shell = s; return i }

    static let builtIn: [Group] = [
        Group(name: "System shortcuts", symbol: "command", items: [
            keys("Screenshot", "cmd+shift+5", "camera.viewfinder", "#4C8DFF"),
            keys("Lock screen", "ctrl+cmd+q", "lock.fill", "#E0568A"),
            keys("Emoji", "ctrl+cmd+space", "face.smiling", "#F29F3D"),
            keys("Spotlight", "cmd+space", "magnifyingglass", "#6D4AFF"),
            keys("Mission Control", "ctrl+up", "rectangle.3.group", "#8B7DFF"),
            keys("Force quit", "cmd+opt+esc", "xmark.octagon.fill", "#F0503C"),
            keys("New window", "cmd+n", "macwindow.badge.plus", "#20B2C8"),
            keys("Close window", "cmd+w", "xmark.square.fill", "#8B7DFF"),
            keys("Copy", "cmd+c", "doc.on.doc.fill", "#4C8DFF"),
            keys("Paste", "cmd+v", "doc.on.clipboard.fill", "#1EA885"),
            keys("Undo", "cmd+z", "arrow.uturn.backward", "#8B7DFF"),
            keys("Save", "cmd+s", "square.and.arrow.down.fill", "#F0642F"),
            keys("Find", "cmd+f", "text.magnifyingglass", "#6D4AFF"),
        ]),
        Group(name: "Mac controls", symbol: "slider.horizontal.3", items: [
            script("Toggle dark mode", "tell application \"System Events\" to tell appearance preferences to set dark mode to not dark mode", "circle.lefthalf.filled", "#6D4AFF"),
            script("Mute / unmute", "set volume output muted not (output muted of (get volume settings))", "speaker.slash.fill", "#E0568A"),
            shell("Sleep display", "pmset displaysleepnow", "display", "#4C8DFF"),
            shell("Screen saver", "open -a ScreenSaverEngine", "sparkles.tv.fill", "#8B7DFF"),
            shell("Stay awake 1 h", "caffeinate -d -t 3600 &", "cup.and.saucer.fill", "#F29F3D"),
        ]),
        Group(name: "Music", symbol: "music.note", items: [
            script("Spotify play/pause", "tell application \"Spotify\" to playpause", "play.circle.fill", "#1EA885"),
            script("Spotify next", "tell application \"Spotify\" to next track", "forward.fill", "#1EA885"),
            script("Spotify previous", "tell application \"Spotify\" to previous track", "backward.fill", "#1EA885"),
            script("Music play/pause", "tell application \"Music\" to playpause", "play.circle.fill", "#E0568A"),
            script("Music next", "tell application \"Music\" to next track", "forward.fill", "#E0568A"),
        ]),
        Group(name: "Websites", symbol: "globe", items: [
            web("Google", "https://google.com", "magnifyingglass", "#4C8DFF"),
            web("Gmail", "https://mail.google.com", "envelope.fill", "#F0503C"),
            web("Google Calendar", "https://calendar.google.com", "calendar", "#4C8DFF"),
            web("Google Drive", "https://drive.google.com", "externaldrive.fill", "#1EA885"),
            web("Maps", "https://maps.google.com", "map.fill", "#2FBF71"),
            web("YouTube", "https://youtube.com", "play.rectangle.fill", "#F0503C"),
            web("GitHub", "https://github.com", "chevron.left.forwardslash.chevron.right", "#6D4AFF"),
            web("Wikipedia", "https://wikipedia.org", "book.fill", "#8B7DFF"),
            web("Translate", "https://translate.google.com", "character.bubble.fill", "#4C8DFF"),
        ]),
        Group(name: "Folders", symbol: "folder.fill", items: [
            folder("Downloads", "~/Downloads", "arrow.down.circle.fill", "#4C8DFF"),
            folder("Documents", "~/Documents", "doc.fill", "#F29F3D"),
            folder("Desktop", "~/Desktop", "menubar.dock.rectangle", "#8B7DFF"),
            folder("Applications", "/Applications", "square.grid.2x2.fill", "#6D4AFF"),
            folder("Home", "~", "house.fill", "#1EA885"),
        ]),
    ]

    private static let categoryNames: [String: (String, String)] = [
        "productivity": ("Productivity", "checkmark.circle.fill"), "developer-tools": ("Developer tools", "hammer.fill"),
        "graphics-design": ("Graphics & design", "paintbrush.fill"), "photography": ("Photo & video", "camera.fill"),
        "video": ("Photo & video", "camera.fill"), "music": ("Music", "music.note"), "social-networking": ("Social", "bubble.left.and.bubble.right.fill"),
        "utilities": ("Utilities", "wrench.and.screwdriver.fill"), "business": ("Business", "briefcase.fill"), "finance": ("Business", "briefcase.fill"),
        "entertainment": ("Entertainment", "tv.fill"), "lifestyle": ("Lifestyle", "heart.fill"), "education": ("Education", "graduationcap.fill"),
        "reference": ("Reference", "book.fill"), "news": ("News", "newspaper.fill"), "healthcare-fitness": ("Health", "heart.text.square.fill"),
        "weather": ("Lifestyle", "heart.fill"), "travel": ("Lifestyle", "heart.fill"), "sports": ("Entertainment", "tv.fill"),
    ]

    /// Every app on this Mac, grouped by the category its developer declared.
    static func installedApps() -> [Group] {
        let fm = FileManager.default
        var dirs = ["/Applications", "/Applications/Utilities", "/System/Applications", "/System/Applications/Utilities", (NSHomeDirectory() as NSString).appendingPathComponent("Applications")]
        dirs = dirs.filter { fm.fileExists(atPath: $0) }
        var byGroup: [String: (symbol: String, items: [Item])] = [:]
        var seen = Set<String>()
        for d in dirs {
            for f in (try? fm.contentsOfDirectory(atPath: d)) ?? [] where f.hasSuffix(".app") {
                let path = "\(d)/\(f)"
                let name = String(f.dropLast(4))
                guard seen.insert(name).inserted else { continue }
                let plist = NSDictionary(contentsOfFile: path + "/Contents/Info.plist")
                if plist?["LSUIElement"] as? Bool == true || plist?["LSBackgroundOnly"] as? Bool == true { continue }
                var cat = (plist?["LSApplicationCategoryType"] as? String ?? "").replacingOccurrences(of: "public.app-category.", with: "")
                if cat.contains("games") { cat = "games" }
                let (g, sym) = cat == "games" ? ("Games", "gamecontroller.fill") : (categoryNames[cat] ?? ("Other apps", "app.fill"))
                var it = Item(name: name)
                it.icon = ["app:" + path]
                it.color = "#6D4AFF"
                it.app = [path.hasPrefix("/Applications/") && !path.dropFirst(14).contains("/") ? name : path]
                byGroup[g, default: (sym, [])].items.append(it)
            }
        }
        return byGroup.map { Group(name: "Apps · " + $0.key, symbol: $0.value.symbol, items: $0.value.items.sorted { $0.name.lowercased() < $1.name.lowercased() }) }
            .sorted { $0.name < $1.name }
    }
}
