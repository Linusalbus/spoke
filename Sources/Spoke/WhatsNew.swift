import SwiftUI
import AppKit

/// Release notes shown once after Spoke is updated (and from the app menu).
/// Keep each entry short and in plain language: what you can do now, not what changed in the code.
struct ReleaseNote { let icon: String; let title: String; let text: String }

enum ReleaseNotes {
    static let current: [ReleaseNote] = [
        ReleaseNote(icon: "paintpalette.fill", title: "A colour for each wheel", text: "Pick an accent colour per wheel. It colours the hovered slice and the centre ring of that wheel only."),
        ReleaseNote(icon: "contextmenu.and.cursorarrow", title: "Right-click a wheel", text: "Use as default, Rename, Duplicate, Share or Delete straight from the list. The buttons at the top of the editor are fewer and tidier."),
        ReleaseNote(icon: "arrow.uturn.backward", title: "Undo with ⌘Z", text: "Changed something by mistake? ⌘Z takes it back and ⇧⌘Z does it again. The wheel preview in the list now waits a moment before it shows, so it stops flashing."),
        ReleaseNote(icon: "gearshape", title: "Cleaner Settings and Packs", text: "Settings now opens full width with a Back button, and the Packs list lines up properly."),
        ReleaseNote(icon: "slider.horizontal.3", title: "Wheel size and opacity", text: "Make the wheel bigger, smaller or see-through. Settings → Appearance."),
        ReleaseNote(icon: "sidebar.left", title: "A simpler wheel list", text: "One list instead of groups. The default wheel is marked DEFAULT, app wheels show their app, and hovering a wheel shows a preview."),
        ReleaseNote(icon: "square.grid.2x2", title: "Library, swap and slots", text: "Pick any shortcut, app or website from the library, drag slices to swap them and choose 2–12 slots."),
        ReleaseNote(icon: "paintpalette", title: "Make it yours", text: "Light or dark, an accent colour, your own icons and your own Dock icon."),
        ReleaseNote(icon: "square.and.arrow.up", title: "Share a wheel", text: "Save a wheel as a .spoke file and drag it into Spoke on another Mac."),
    ]
    static let seenKey = "lastSeenVersion"
    static func shouldShow() -> Bool { UserDefaults.standard.string(forKey: seenKey) != Updater.currentVersion }
    static func markSeen() { UserDefaults.standard.set(Updater.currentVersion, forKey: seenKey) }
}

struct WhatsNewView: View {
    var onClose: () -> Void
    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 6) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 72, height: 72)
                Text("What's new in Spoke \(Updater.currentVersion)").font(.system(size: 26, weight: .bold))
                Text("Here is what you can do now.").foregroundColor(.secondary)
            }.padding(.top, 28).padding(.bottom, 18)

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    ForEach(ReleaseNotes.current, id: \.title) { n in
                        HStack(alignment: .top, spacing: 14) {
                            Image(systemName: n.icon).font(.system(size: 22)).foregroundColor(.accentColor).frame(width: 34)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(n.title).font(.headline)
                                Text(n.text).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                }.padding(.horizontal, 36).frame(maxWidth: .infinity, alignment: .leading)
            }

            VStack(spacing: 10) {
                Text("Spoke is free and open source. If it saves you time, you can support it.").font(.callout).foregroundColor(.secondary).multilineTextAlignment(.center)
                HStack(spacing: 10) {
                    Link(destination: URL(string: coffeeURL)!) {
                        Label("Support Spoke", systemImage: "cup.and.saucer.fill").frame(maxWidth: .infinity)
                    }.buttonStyle(.bordered).controlSize(.large)
                    Button { onClose() } label: { Text("Continue").frame(maxWidth: .infinity) }
                        .buttonStyle(.borderedProminent).controlSize(.large).keyboardShortcut(.defaultAction)
                }
                Link("Full release notes on GitHub", destination: URL(string: "https://github.com/Linusalbus/spoke/releases/latest")!).font(.caption)
            }.padding(24)
        }
        .frame(width: 520, height: 600)
    }
}

extension AppDelegate {
    func showWhatsNew() {
        let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 520, height: 600), styleMask: [.titled, .closable], backing: .buffered, defer: false)
        w.title = "What's New"
        w.isReleasedWhenClosed = false
        w.contentView = NSHostingView(rootView: WhatsNewView(onClose: { [weak w] in w?.close() }))
        w.center()
        whatsNewWindow = w
        NSApp.activate(ignoringOtherApps: true)
        w.makeKeyAndOrderFront(nil)
        ReleaseNotes.markSeen()
    }
    @objc func openWhatsNew() { showWhatsNew() }
}
