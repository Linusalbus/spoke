import Cocoa
import Carbon.HIToolbox

let holdDelay: TimeInterval = 0.25
let syntheticMarker: Int64 = 0x53504B

/// Hold-to-open key. Needs Accessibility. A quick tap is passed on as a normal key press, so the key still types.
final class HoldKey {
    private var tap: CFMachPort?
    private var keyCode: Int64 = 10
    private var isModifier = false
    private var pendingTimer: Timer?
    private var down = false
    private var shown = false
    var onShow: (() -> Void)?
    var onRelease: (() -> Void)?

    func start(keyCode: UInt32) -> Bool {
        stop()
        self.keyCode = Int64(keyCode)
        isModifier = keyCode == UInt32(kVK_RightOption) || keyCode == UInt32(kVK_RightCommand) || keyCode == UInt32(kVK_RightControl)
        let mask: CGEventMask = (1 << CGEventType.keyDown.rawValue) | (1 << CGEventType.keyUp.rawValue) | (1 << CGEventType.flagsChanged.rawValue)
        guard let t = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap, eventsOfInterest: mask,
            callback: { _, type, event, refcon in
                Unmanaged<HoldKey>.fromOpaque(refcon!).takeUnretainedValue().handle(type, event)
            }, userInfo: Unmanaged.passUnretained(self).toOpaque()) else { return false }
        tap = t
        CFRunLoopAddSource(CFRunLoopGetMain(), CFMachPortCreateRunLoopSource(nil, t, 0), .commonModes)
        CGEvent.tapEnable(tap: t, enable: true)
        return true
    }

    func stop() {
        if let t = tap { CGEvent.tapEnable(tap: t, enable: false); CFMachPortInvalidate(t) }
        tap = nil
        pendingTimer?.invalidate(); pendingTimer = nil
    }

    private var modifierFlag: CGEventFlags {
        switch Int(keyCode) {
        case kVK_RightCommand: return .maskCommand
        case kVK_RightControl: return .maskControl
        default: return .maskAlternate
        }
    }

    private func beginHold() {
        pendingTimer?.invalidate()
        pendingTimer = Timer.scheduledTimer(withTimeInterval: holdDelay, repeats: false) { [weak self] _ in
            guard let self = self, self.down else { return }
            self.shown = true
            dlog("hold shown")
            self.onShow?()
        }
    }

    private func endHold(passThrough: Bool) {
        pendingTimer?.invalidate(); pendingTimer = nil
        down = false
        if shown { shown = false; onRelease?() }
        else if passThrough {
            for isDown in [true, false] {
                if let e = CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(keyCode), keyDown: isDown) {
                    e.setIntegerValueField(.eventSourceUserData, value: syntheticMarker)
                    e.post(tap: .cgSessionEventTap)
                }
            }
        }
    }

    private func handle(_ type: CGEventType, _ event: CGEvent) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let t = tap { CGEvent.tapEnable(tap: t, enable: true) }
            return Unmanaged.passUnretained(event)
        }
        if event.getIntegerValueField(.eventSourceUserData) == syntheticMarker { return Unmanaged.passUnretained(event) }
        let code = event.getIntegerValueField(.keyboardEventKeycode)

        if isModifier {
            if type == .flagsChanged && code == keyCode {
                let pressed = event.flags.contains(modifierFlag)
                if pressed && !down { down = true; beginHold() }
                else if !pressed && down { endHold(passThrough: false) }
            } else if type == .keyDown && down && !shown {
                pendingTimer?.invalidate(); pendingTimer = nil   // another key: a shortcut, not a hold
            }
            return Unmanaged.passUnretained(event)
        }

        guard code == keyCode, type == .keyDown || type == .keyUp else { return Unmanaged.passUnretained(event) }
        let blockers: CGEventFlags = [.maskCommand, .maskControl, .maskAlternate]
        if !event.flags.intersection(blockers).isEmpty && !down { return Unmanaged.passUnretained(event) }
        if type == .keyDown { if !down { down = true; beginHold() }; return nil }
        if down { endHold(passThrough: true) }
        return nil
    }
}

struct TriggerPreset { let title: String; let key: UInt32; let mods: UInt32; let hold: Bool }
let triggerPresets = [
    TriggerPreset(title: "Hold § (ISO keyboards)", key: UInt32(kVK_ISO_Section), mods: 0, hold: true),
    TriggerPreset(title: "Hold right ⌥",           key: UInt32(kVK_RightOption),  mods: 0, hold: true),
    TriggerPreset(title: "Hold right ⌘",           key: UInt32(kVK_RightCommand), mods: 0, hold: true),
    TriggerPreset(title: "⌥ Space",                key: UInt32(kVK_Space), mods: UInt32(optionKey), hold: false),
    TriggerPreset(title: "⌃ Space",                key: UInt32(kVK_Space), mods: UInt32(controlKey), hold: false),
    TriggerPreset(title: "⌃⌥ P",                   key: UInt32(kVK_ANSI_P), mods: UInt32(controlKey | optionKey), hold: false),
]
