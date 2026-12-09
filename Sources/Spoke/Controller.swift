import Cocoa

final class WheelPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

final class WheelController {
    private var panel: WheelPanel?
    private var view: WheelView?
    private var timer: Timer?
    private var pressedAt = Date()
    private var wheel: LoadedWheel?
    /// Stack of submenus we have entered: (items, title).
    private var stack: [(items: [Item], title: String)] = []

    var visible: Bool { panel?.isVisible ?? false }

    func show(_ w: LoadedWheel, keepOpen: Bool = false) {
        guard !visible else { return }
        wheel = w; stack = []
        pressedAt = keepOpen ? .distantPast : Date()
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main!
        let panel = WheelPanel(contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = NSWindow.Level(rawValue: Int(CGShieldingWindowLevel()))
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        let op = UserDefaults.standard.double(forKey: "wheelOpacity")
        panel.alphaValue = op == 0 ? 1 : CGFloat(min(max(op, 0.3), 1))
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        let v = WheelView(frame: NSRect(origin: .zero, size: screen.frame.size))
        v.title = w.def.name
        if let a = parseColor(w.def.accent ?? "") { v.accent = a }
        v.setItems(w.def.items.enumerated().map { resolve($1, index: $0, pack: w.pack) })
        let margin = v.outerR + 30
        v.centerPoint = CGPoint(x: min(max(mouse.x - screen.frame.minX, margin), screen.frame.width - margin),
                                y: min(max(mouse.y - screen.frame.minY, margin), screen.frame.height - margin))
        v.onClick = { [weak self] in self?.commit(click: true) }
        v.onCancel = { [weak self] in self?.hide() }
        v.onNumber = { [weak self] i in self?.choose(i) }
        panel.contentView = v
        panel.orderFrontRegardless()
        panel.makeKey()
        panel.makeFirstResponder(v)
        self.panel = panel; self.view = v

        timer = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(timer!, forMode: .common)
    }

    private func tick() {
        guard let v = view, let p = panel else { return }
        v.appear = min(1, v.appear + 1.0 / 9)
        let m = NSEvent.mouseLocation
        let h = v.sliceIndex(for: CGPoint(x: m.x - p.frame.minX, y: m.y - p.frame.minY))
        if h != v.hover { v.hover = h; NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now) }
        for i in 0..<v.items.count {
            v.hoverAnim[i] += ((h == i ? 1 : 0) - v.hoverAnim[i]) * 0.35
        }
        v.needsDisplay = true
    }

    /// Trigger released: after a real hold, pick what is under the cursor. A quick tap leaves the wheel open for clicking.
    func released() {
        guard visible else { return }
        if Date().timeIntervalSince(pressedAt) > 0.22 { commit(click: false) }
    }

    func commit(click: Bool) {
        guard let v = view else { return }
        if let h = v.hover { choose(h); return }
        // centre: back out of a submenu on click, otherwise close
        if click, !stack.isEmpty { goBack() } else { hide() }
    }

    private func choose(_ i: Int) {
        guard let v = view, let w = wheel, i < v.items.count else { return }
        let item = v.items[i].item
        if let sub = item.items {
            stack.append((sub, item.name))
            let parent = stack.count >= 2 ? stack[stack.count - 2].title : w.def.name
            v.title = item.name
            v.backTitle = parent
            v.setItems(sub.enumerated().map { resolve($1, index: $0, pack: w.pack) })
            pressedAt = .distantPast          // keep open after releasing the hold key
            return
        }
        hide()
        Runner.run(item, in: w.pack)
    }

    private func goBack() {
        guard let v = view, let w = wheel else { return }
        stack.removeLast()
        let items = stack.last?.items ?? w.def.items
        v.title = stack.last?.title ?? w.def.name
        v.backTitle = stack.count >= 2 ? stack[stack.count - 2].title : (stack.isEmpty ? nil : w.def.name)
        v.setItems(items.enumerated().map { resolve($1, index: $0, pack: w.pack) })
    }

    func hide() {
        timer?.invalidate(); timer = nil
        panel?.orderOut(nil)
        panel = nil; view = nil
    }
}
