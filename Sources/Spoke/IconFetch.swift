import Foundation

/// The Proton logos belong to Proton AG, so neither the repository nor the release zip contains them.
/// Spoke downloads them once onto this Mac (one request per logo, straight from Proton's own sites) and keeps them
/// outside the app, so updating Spoke never removes them.
enum IconFetch {
    static func dir(for packID: String) -> URL {
        PackStore.userDir.deletingLastPathComponent().appendingPathComponent("Downloads/\(packID)", isDirectory: true)
    }

    private static let protonSources: [(file: String, url: String)] = [
        ("mail", "https://mail.proton.me/assets/apple-touch-icon-180x180.png"),
        ("calendar", "https://calendar.proton.me/assets/apple-touch-icon-180x180.png"),
        ("pass", "https://pass.proton.me/assets/apple-touch-icon-180x180.png"),
        ("drive", "https://drive.proton.me/assets/apple-touch-icon-180x180.png"),
        ("docs", "https://docs.proton.me/assets/apple-touch-icon-180x180.png"),
        ("wallet", "https://wallet.proton.me/assets/apple-touch-icon-180x180.png"),
        ("account", "https://account.proton.me/assets/apple-touch-icon-180x180.png"),
        ("vpn", "https://protonvpn.com/favicons/apple-touch-icon.png"),
    ]

    /// Fetches the Proton logos that are missing. Runs in the background; reloads the wheels when something arrived.
    static func ensureProton() {
        let icons = dir(for: "proton").appendingPathComponent("icons", isDirectory: true)
        let missing = protonSources.filter { !FileManager.default.fileExists(atPath: icons.appendingPathComponent($0.file + ".png").path) }
        guard !missing.isEmpty else { return }
        try? FileManager.default.createDirectory(at: icons, withIntermediateDirectories: true)
        let group = DispatchGroup()
        var got = 0
        let lock = NSLock()
        for m in missing {
            guard let u = URL(string: m.url) else { continue }
            group.enter()
            var req = URLRequest(url: u); req.timeoutInterval = 15
            URLSession.shared.dataTask(with: req) { data, resp, _ in
                defer { group.leave() }
                guard let d = data, (resp as? HTTPURLResponse)?.statusCode == 200, d.count > 200 else { return }
                try? d.write(to: icons.appendingPathComponent(m.file + ".png"))
                lock.lock(); got += 1; lock.unlock()
            }.resume()
        }
        group.notify(queue: .main) { if got > 0 { PackStore.shared.reload(); AppDelegate.shared?.packsChanged() } }
    }
}
