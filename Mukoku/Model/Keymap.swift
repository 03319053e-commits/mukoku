import Foundation

// MARK: - DIP switches

enum HHKBMode: String, Codable, CaseIterable, Identifiable {
    case hhk, win, mac, invalid

    var id: String { rawValue }

    var title: String {
        switch self {
        case .hhk: return "HHK 模式"
        case .win: return "Win / Lite Ext. 模式"
        case .mac: return "Mac 模式"
        case .invalid: return "禁止的组合（按 HHK 模式处理）"
        }
    }
}

/// The six switches on the back of an HHKB Professional (Classic / Hybrid / Type-S).
/// Mukoku cannot read the real switches; this just mirrors them so the drawing is right.
struct DIPSwitches: Codable, Equatable {
    var sw1 = false
    var sw2 = true   // default: Mac mode (SW1 OFF, SW2 ON)
    var sw3 = false  // Delete → BS (no effect in Mac mode)
    var sw4 = false  // left ◇ → Fn
    var sw5 = false  // swap Alt and ◇
    var sw6 = false  // power saving / wake-up (no effect on the keymap)

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        sw1 = c.value(.sw1, false)
        sw2 = c.value(.sw2, true)
        sw3 = c.value(.sw3, false)
        sw4 = c.value(.sw4, false)
        sw5 = c.value(.sw5, false)
        sw6 = c.value(.sw6, false)
    }

    var mode: HHKBMode {
        switch (sw1, sw2) {
        case (false, false): return .hhk
        case (true, false): return .win
        case (false, true): return .mac
        case (true, true): return .invalid
        }
    }

    subscript(index: Int) -> Bool {
        get {
            switch index {
            case 0: return sw1
            case 1: return sw2
            case 2: return sw3
            case 3: return sw4
            case 4: return sw5
            default: return sw6
            }
        }
        set {
            switch index {
            case 0: sw1 = newValue
            case 1: sw2 = newValue
            case 2: sw3 = newValue
            case 3: sw4 = newValue
            case 4: sw5 = newValue
            default: sw6 = newValue
            }
        }
    }

    static let descriptions: [String] = [
        "SW1 · 模式选择（与 SW2 组合）",
        "SW2 · 模式选择：OFF OFF = HHK，ON OFF = Win/Lite Ext，OFF ON = Mac",
        "SW3 · Delete 键改为 BS（Mac 模式下无效，Delete 本来就是退格）",
        "SW4 · 左 ◇ 改为 Fn",
        "SW5 · Alt 与 ◇ 互换",
        "SW6 · 省电 / 唤醒设置（不影响键位）",
    ]
}

// MARK: - Per-key overrides

struct KeyOverride: Codable, Equatable {
    var base: KeyID?
    var fn: KeyID?

    var isEmpty: Bool { base == nil && fn == nil }
}

// MARK: - Resolved keymap

struct KeyLocation: Hashable {
    let physical: String
    let viaFn: Bool
}

struct ResolvedKeymap: Equatable {
    /// Physical key id → what macOS receives (after DIP switches, user edits and simple remaps).
    var base: [String: KeyID]
    /// Same while the HHKB Fn key is held.
    var fn: [String: KeyID]

    func output(_ physical: String, fnLayer: Bool) -> KeyID? {
        fnLayer ? fn[physical] : base[physical]
    }

    /// Where to press `key` on this HHKB: base layer first, then the Fn layer.
    func locate(_ key: KeyID) -> KeyLocation? {
        for physical in HHKBLayout.keys {
            if let out = base[physical.id], out.isEquivalent(to: key) {
                return KeyLocation(physical: physical.id, viaFn: false)
            }
        }
        for physical in HHKBLayout.keys {
            if let out = fn[physical.id], out.isEquivalent(to: key) {
                return KeyLocation(physical: physical.id, viaFn: true)
            }
        }
        return nil
    }

    /// Physical keys that act as the HHKB Fn key.
    var fnKeys: [String] {
        HHKBLayout.keys.filter { base[$0.id] == .hhkbFn }.map { $0.id }
    }

    /// Physical keys that produce any of the given modifiers (base layer only).
    func modifierKeys(for mods: Mods) -> [String] {
        let targets = Set(mods.keyIDs)
        guard !targets.isEmpty else { return [] }
        return HHKBLayout.keys.filter { key in
            guard let out = base[key.id] else { return false }
            return targets.contains(out)
        }.map { $0.id }
    }

    /// Whether every modifier in `mods` can be pressed on this keyboard.
    func canPress(_ mods: Mods) -> Bool {
        for single in [Mods.control, .option, .shift, .command, .fn] where mods.contains(single) {
            if modifierKeys(for: single).isEmpty { return false }
        }
        return true
    }
}

// MARK: - Resolver

enum KeymapResolver {
    static func dipBase(_ key: PhysicalKey, _ dip: DIPSwitches) -> KeyID {
        let swap = dip.sw5
        switch key.id {
        case "delete":
            if dip.mode == .mac { return "delete_or_backspace" }
            return dip.sw3 ? "delete_or_backspace" : "delete_forward"
        case "lalt":
            return swap ? "left_command" : "left_option"
        case "lcmd":
            if dip.sw4 { return .hhkbFn }
            return swap ? "left_option" : "left_command"
        case "rcmd":
            return swap ? "right_option" : "right_command"
        case "ralt":
            return swap ? "right_command" : "right_option"
        default:
            return key.standard
        }
    }

    static func dipFn(_ key: PhysicalKey, _ dip: DIPSwitches) -> KeyID? {
        let mac = dip.mode == .mac
        switch key.id {
        case "esc": return mac ? "power" : nil
        case "1": return "f1"
        case "2": return "f2"
        case "3": return "f3"
        case "4": return "f4"
        case "5": return "f5"
        case "6": return "f6"
        case "7": return "f7"
        case "8": return "f8"
        case "9": return "f9"
        case "0": return "f10"
        case "minus": return "f11"
        case "equal": return "f12"
        case "backslash": return "insert"
        case "grave": return "delete_forward"
        case "tab": return "caps_lock"
        case "i": return "print_screen"
        case "o": return "scroll_lock"
        case "p": return "pause"
        case "lbracket": return "up_arrow"
        case "delete":
            if mac { return "keypad_num_lock" }
            return dip.sw3 ? "delete_forward" : "delete_or_backspace"
        case "a": return mac ? "volume_decrement" : nil
        case "s": return mac ? "volume_increment" : nil
        case "d": return mac ? "mute" : nil
        case "f": return mac ? "eject" : nil
        case "h": return "keypad_asterisk"
        case "j": return "keypad_slash"
        case "k": return "home"
        case "l": return "page_up"
        case "semicolon": return "left_arrow"
        case "quote": return "right_arrow"
        case "return": return "keypad_enter"
        case "n": return "keypad_plus"
        case "m": return "keypad_hyphen"
        case "comma": return "end"
        case "period": return "page_down"
        case "slash": return "down_arrow"
        default: return nil
        }
    }

    /// Hardware-level keymap (DIP + user overrides), before any software remapping.
    static func hardware(dip: DIPSwitches, overrides: [String: KeyOverride]) -> ResolvedKeymap {
        var base: [String: KeyID] = [:]
        var fn: [String: KeyID] = [:]
        for key in HHKBLayout.keys {
            let override = overrides[key.id]
            base[key.id] = override?.base ?? dipBase(key, dip)
            if let out = override?.fn ?? dipFn(key, dip), out != .vkNone {
                fn[key.id] = out
            }
        }
        return ResolvedKeymap(base: base, fn: fn)
    }

    /// Final keymap as macOS sees it, with simple (hidutil / Karabiner) remaps applied.
    static func resolve(dip: DIPSwitches, overrides: [String: KeyOverride], remaps: [SimpleRemap]) -> ResolvedKeymap {
        var map = hardware(dip: dip, overrides: overrides)
        var table: [KeyID: KeyID] = [:]
        for remap in remaps where remap.enabled {
            table[remap.from] = remap.to
        }
        guard !table.isEmpty else { return map }
        for (physical, out) in map.base {
            if let to = table[out] { map.base[physical] = to }
        }
        for (physical, out) in map.fn {
            if let to = table[out] { map.fn[physical] = to }
        }
        return map
    }
}

// MARK: - Decoding helper

extension KeyedDecodingContainer {
    /// Decode a value if present and valid, otherwise use the default (keeps old config files loadable).
    func value<T: Decodable>(_ key: Key, _ fallback: T) -> T {
        (try? decodeIfPresent(T.self, forKey: key)) ?? fallback
    }
}
