import Cocoa

/// Checks GitHub Releases for a newer Spoke and can replace the running app in place.
/// The only network request Spoke makes: GET api.github.com/repos/<owner>/spoke/releases/latest (no identifiers), and, when you accept, the release zip.
final class Updater {
    struct Release {
        let version: String
        let notes: String
        let zip: URL
        let page: URL
    }

    static let shared = Updater()
    static let repo = "Linusalbus/spoke"

    private(set) var available: Release?
    private var busy = false

    static var currentVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.0.0"
    }

    var autoCheck: Bool {
        get { UserDefaults.standard.object(forKey: "autoUpdate") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "autoUpdate") }
    }

    /// "0.10.2" > "0.9.9"; ignores a leading v and any -suffix.
    static func isNewer(_ a: String, than b: String) -> Bool {
        func parts(_ s: String) -> [Int] { s.trimmingCharacters(in: CharacterSet(charactersIn: "vV")).split(separator: "-")[0].split(separator: ".").map { Int($0) ?? 0 } }
        let x = parts(a), y = parts(b)
        for i in 0..<max(x.count, y.count) {
            let p = i < x.count ? x[i] : 0, q = i < y.count ? y[i] : 0
            if p != q { return p > q }
        }
        return false
    }

    func check(_ done: @escaping (Release?, String?) -> Void) {
        guard !busy else { return }
        busy = true
        var req = URLRequest(url: URL(string: "https://api.github.com/repos/\(Self.repo)/releases/latest")!)
        req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        req.setValue("Spoke/\(Self.currentVersion)", forHTTPHeaderField: "User-Agent")
        req.timeoutInterval = 15
        URLSession.shared.dataTask(with: req) { data, _, error in
            var rel: Release?
            var err: String?
            if let data = data, let j = try? JSONSerialization.jsonObject(with: data) as? [String: Any], let tag = j["tag_name"] as? String {
                let assets = (j["assets"] as? [[String: Any]]) ?? []
                let zip = assets.compactMap { $0["browser_download_url"] as? String }.first { $0.hasSuffix(".zip") }
                if let zip = zip, let zu = URL(string: zip), let page = URL(string: (j["html_url"] as? String) ?? "https://github.com/\(Self.repo)/releases") {
                    rel = Release(version: tag.trimmingCharacters(in: CharacterSet(charactersIn: "vV")), notes: (j["body"] as? String) ?? "", zip: zu, page: page)
                } else { err = "The latest release has no download" }
            } else { err = error?.localizedDescription ?? "Could not read the release info" }
            DispatchQueue.main.async {
                self.busy = false
                if let r = rel, Self.isNewer(r.version, than: Self.currentVersion) { self.available = r } else { self.available = nil }
                UserDefaults.standard.set(Date(), forKey: "lastUpdateCheck")
                done(rel, err)
            }
        }.resume()
    }

    /// Download → unzip → verify → swap the app → relaunch.
    func install(_ r: Release, failed: @escaping (String) -> Void) {
        let target = Bundle.main.bundleURL
        guard FileManager.default.isWritableFile(atPath: target.deletingLastPathComponent().path) else {
            failed("Spoke can't replace itself in \(target.deletingLastPathComponent().path). Download it from the release page instead.")
            return
        }
        URLSession.shared.downloadTask(with: r.zip) { tmp, _, error in
            guard let tmp = tmp else { DispatchQueue.main.async { failed(error?.localizedDescription ?? "Download failed") }; return }
            let work = FileManager.default.temporaryDirectory.appendingPathComponent("spoke-update-\(UUID().uuidString)")
            do {
                try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
                let zip = work.appendingPathComponent("Spoke.zip")
                try FileManager.default.moveItem(at: tmp, to: zip)
                try Self.run("/usr/bin/ditto", ["-x", "-k", zip.path, work.appendingPathComponent("x").path])
                let newApp = work.appendingPathComponent("x/Spoke.app")
                guard FileManager.default.fileExists(atPath: newApp.path) else { throw NSError(domain: "Spoke", code: 2, userInfo: [NSLocalizedDescriptionKey: "The download did not contain Spoke.app"]) }
                // sanity: same app, intact signature, the version we were told about
                let info = NSDictionary(contentsOf: newApp.appendingPathComponent("Contents/Info.plist"))
                guard info?["CFBundleIdentifier"] as? String == Bundle.main.bundleIdentifier else { throw NSError(domain: "Spoke", code: 3, userInfo: [NSLocalizedDescriptionKey: "The download is not Spoke"]) }
                try Self.run("/usr/bin/codesign", ["--verify", "--deep", newApp.path])
                // a detached script waits for us to quit, swaps the app and opens the new one
                let script = """
                while kill -0 \(ProcessInfo.processInfo.processIdentifier) 2>/dev/null; do sleep 0.2; done
                rm -rf "\(target.path)"
                mv "\(newApp.path)" "\(target.path)"
                xattr -dr com.apple.quarantine "\(target.path)" 2>/dev/null
                open "\(target.path)"
                rm -rf "\(work.path)"
                """
                let p = Process()
                p.executableURL = URL(fileURLWithPath: "/bin/bash")
                p.arguments = ["-c", script]
                try p.run()
                DispatchQueue.main.async { NSApp.terminate(nil) }
            } catch {
                DispatchQueue.main.async { failed("\(error.localizedDescription)") }
            }
        }.resume()
    }

    private static func run(_ exe: String, _ args: [String]) throws {
        let p = Process(); p.executableURL = URL(fileURLWithPath: exe); p.arguments = args
        let pipe = Pipe(); p.standardError = pipe
        try p.run(); p.waitUntilExit()
        if p.terminationStatus != 0 {
            let msg = String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? "\(exe) failed"
            throw NSError(domain: "Spoke", code: Int(p.terminationStatus), userInfo: [NSLocalizedDescriptionKey: msg])
        }
    }
}
