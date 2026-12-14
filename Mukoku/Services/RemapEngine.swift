#if os(macOS)
import AppKit
import CoreGraphics

/// Combo remapping (modifier + key → keys / shell command) and "modifier tapped alone"
/// rules, implemented with a session-level CGEventTap. Needs the Accessibility permission.
/// Simple key → key remaps are handled by `HIDRemapper` before events ever reach this tap.
final class RemapEngine {
    /// Marks events posted by Mukoku so the tap lets them through untouched.
    static let marker: Int64 = 0x4D55_4B4F

    private(set) var isRunning = false
    var frontmostBundleID: String?
    var onShellCommand: ((String) -> Void)?

    private var tap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var combos: [CompiledCombo] = []
    private var alones: [Int: AloneRule] = [:]
    /// Keys whose key-down we replaced: key code → (rule, stroke still held down).
    private var active: [Int: (combo: CompiledCombo, held: KeyStroke?)] = [:]
    private var aloneCandidate: (vk: Int, time: TimeInterval)?
    private let eventSource = CGEventSource(stateID: .privateState)

    /// Device-dependent modifier bits (NX_DEVICE…KEYMASK) by virtual key code.
    private static let deviceBits: [Int: UInt64] = [
        0x3B: 0x0000_0001,   // left control
        0x3E: 0x0000_2000,   // right control
        0x38: 0x0000_0002,   // left shift
        0x3C: 0x0000_0004,   // right shift
        0x37: 0x0000_0008,   // left command
        0x36: 0x0000_0010,   // right command
        0x3A: 0x0000_0020,   // left option
        0x3D: 0x0000_0040,   // right option
        0x3F: 0x0080_0000,   // fn (secondary fn)
    ]

    func configure(combos: [ComboRule], alones: [AloneRule]) {
        self.combos = combos.compactMap { CompiledCombo($0) }
        var table: [Int: AloneRule] = [:]
        for rule in alones where rule.enabled {
            if let vk = rule.modifier.vk { table[vk] = rule }
        }
        self.alones = table
        active.removeAll()
        aloneCandidate = nil
    }

    @discardableResult
    func start() -> Bool {
        if isRunning { return true }
        let mask = RemapEngine.bit(.keyDown) | RemapEngine.bit(.keyUp) | RemapEngine.bit(.flagsChanged)
            | RemapEngine.bit(.leftMouseDown) | RemapEngine.bit(.rightMouseDown) | RemapEngine.bit(.otherMouseDown)
        guard let port = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: remapTapCallback,
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else {
            return false
        }
        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, port, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: port, enable: true)
        tap = port
        runLoopSource = source
        isRunning = true
        return true
    }

    func stop() {
        if let tap {
            CGEvent.tapEnable(tap: tap, enable: false)
            CFMachPortInvalidate(tap)
        }
        if let runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), runLoopSource, .commonModes)
        }
        tap = nil
        runLoopSource = nil
        isRunning = false
        active.removeAll()
        aloneCandidate = nil
    }

    private static func bit(_ type: CGEventType) -> CGEventMask {
        CGEventMask(1) << CGEventMask(type.rawValue)
    }

    // MARK: Event handling (main run loop)

    fileprivate func handle(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        let pass = Unmanaged.passUnretained(event)

        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return pass
        }
        if event.getIntegerValueField(.eventSourceUserData) == RemapEngine.marker {
            return pass
        }

        switch type {
        case .leftMouseDown, .rightMouseDown, .otherMouseDown:
            aloneCandidate = nil
            return pass

        case .flagsChanged:
            handleFlagsChanged(event)
            return pass

        case .keyDown:
            aloneCandidate = nil
            let vk = Int(event.getIntegerValueField(.keyboardEventKeycode))
            let state = RemapEngine.modifierState(event.flags)
            if let current = active[vk] {
                // Key repeat of a remapped key.
                if let held = current.held {
                    post(held, rule: current.combo.rule, state: state, down: true, autorepeat: true)
                }
                return nil
            }
            guard let combo = combos.first(where: { $0.matches(vk: vk, state: state, bundleID: frontmostBundleID) }) else {
                return pass
            }
            switch combo.rule.action {
            case .shell(let command):
                onShellCommand?(command)
                active[vk] = (combo: combo, held: nil)
            case .keys(let strokes):
                let real = strokes.filter { $0.key != .vkNone && $0.key.vk != nil }
                for (index, stroke) in real.enumerated() {
                    post(stroke, rule: combo.rule, state: state, down: true, autorepeat: false)
                    if index < real.count - 1 {
                        post(stroke, rule: combo.rule, state: state, down: false, autorepeat: false)
                    }
                }
                active[vk] = (combo: combo, held: real.last)
            }
            return nil

        case .keyUp:
            let vk = Int(event.getIntegerValueField(.keyboardEventKeycode))
            if let current = active.removeValue(forKey: vk) {
                if let held = current.held {
                    post(held, rule: current.combo.rule, state: RemapEngine.modifierState(event.flags),
                         down: false, autorepeat: false)
                }
                return nil
            }
            return pass

        default:
            return pass
        }
    }

    private func handleFlagsChanged(_ event: CGEvent) {
        let vk = Int(event.getIntegerValueField(.keyboardEventKeycode))
        guard let bit = RemapEngine.deviceBits[vk] else {
            aloneCandidate = nil
            return
        }
        let isDown = event.flags.rawValue & bit != 0
        let now = ProcessInfo.processInfo.systemUptime
        if isDown {
            aloneCandidate = alones[vk] != nil ? (vk: vk, time: now) : nil
            return
        }
        if let candidate = aloneCandidate, candidate.vk == vk, let rule = alones[vk],
           (now - candidate.time) * 1000 <= Double(rule.timeoutMs) {
            let strokes = rule.strokes
            // Let the modifier's release go through first, then tap the replacement keys.
            DispatchQueue.main.async { [weak self] in
                self?.tapKeys(strokes)
            }
        }
        aloneCandidate = nil
    }

    private func tapKeys(_ strokes: [KeyStroke]) {
        for stroke in strokes where stroke.key != .vkNone {
            guard let vk = stroke.key.vk else { continue }
            let flags = RemapEngine.flags(for: stroke.genericMods, key: stroke.key, capsLock: false)
            for down in [true, false] {
                guard let event = CGEvent(keyboardEventSource: eventSource, virtualKey: CGKeyCode(vk), keyDown: down) else { continue }
                event.flags = flags
                event.setIntegerValueField(.eventSourceUserData, value: RemapEngine.marker)
                event.post(tap: .cgSessionEventTap)
            }
        }
    }

    private func post(_ stroke: KeyStroke, rule: ComboRule, state: ModifierState, down: Bool, autorepeat: Bool) {
        guard let vk = stroke.key.vk else { return }
        guard let event = CGEvent(keyboardEventSource: eventSource, virtualKey: CGKeyCode(vk), keyDown: down) else { return }
        let mods = RuleMatcher.outputMods(state: state, rule: rule, stroke: stroke)
        event.flags = RemapEngine.flags(for: mods, key: stroke.key, capsLock: state.capsLock)
        event.setIntegerValueField(.eventSourceUserData, value: RemapEngine.marker)
        if autorepeat {
            event.setIntegerValueField(.keyboardEventAutorepeat, value: 1)
        }
        event.post(tap: .cgSessionEventTap)
    }

    // MARK: Flags

    static func modifierState(_ flags: CGEventFlags) -> ModifierState {
        var generic = Mods()
        if flags.contains(.maskCommand) { generic.insert(.command) }
        if flags.contains(.maskShift) { generic.insert(.shift) }
        if flags.contains(.maskAlternate) { generic.insert(.option) }
        if flags.contains(.maskControl) { generic.insert(.control) }
        if flags.contains(.maskSecondaryFn) { generic.insert(.fn) }

        let raw = flags.rawValue
        var sided = Set<ModKey>()
        if raw & 0x0000_0008 != 0 { sided.insert(.leftCommand) }
        if raw & 0x0000_0010 != 0 { sided.insert(.rightCommand) }
        if raw & 0x0000_0002 != 0 { sided.insert(.leftShift) }
        if raw & 0x0000_0004 != 0 { sided.insert(.rightShift) }
        if raw & 0x0000_0020 != 0 { sided.insert(.leftOption) }
        if raw & 0x0000_0040 != 0 { sided.insert(.rightOption) }
        if raw & 0x0000_0001 != 0 { sided.insert(.leftControl) }
        if raw & 0x0000_2000 != 0 { sided.insert(.rightControl) }
        return ModifierState(generic: generic, sided: sided, capsLock: flags.contains(.maskAlphaShift))
    }

    static func flags(for mods: Mods, key: KeyID, capsLock: Bool) -> CGEventFlags {
        var flags: CGEventFlags = [.maskNonCoalesced]
        if mods.contains(.command) {
            flags.insert(.maskCommand)
            flags.insert(CGEventFlags(rawValue: 0x0000_0008))
        }
        if mods.contains(.shift) {
            flags.insert(.maskShift)
            flags.insert(CGEventFlags(rawValue: 0x0000_0002))
        }
        if mods.contains(.option) {
            flags.insert(.maskAlternate)
            flags.insert(CGEventFlags(rawValue: 0x0000_0020))
        }
        if mods.contains(.control) {
            flags.insert(.maskControl)
            flags.insert(CGEventFlags(rawValue: 0x0000_0001))
        }
        if capsLock { flags.insert(.maskAlphaShift) }
        switch key.category {
        case .navigation:
            flags.insert(.maskSecondaryFn)
            if ["up_arrow", "down_arrow", "left_arrow", "right_arrow"].contains(key.raw) {
                flags.insert(.maskNumericPad)
            }
        case .function:
            flags.insert(.maskSecondaryFn)
        case .keypad:
            flags.insert(.maskNumericPad)
        default:
            if key.raw == "delete_forward" || key.raw == "help" || key.raw == "insert" {
                flags.insert(.maskSecondaryFn)
            }
        }
        return flags
    }
}

private func remapTapCallback(proxy: CGEventTapProxy, type: CGEventType, event: CGEvent,
                              refcon: UnsafeMutableRawPointer?) -> Unmanaged<CGEvent>? {
    guard let refcon else { return Unmanaged.passUnretained(event) }
    let engine = Unmanaged<RemapEngine>.fromOpaque(refcon).takeUnretainedValue()
    return engine.handle(type: type, event: event)
}
#endif
