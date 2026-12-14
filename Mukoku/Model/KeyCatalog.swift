import Foundation

// MARK: - KeyID

/// A logical key. The raw value uses Karabiner-Elements `key_code` names
/// ("a", "left_command", "up_arrow", ...) so imported rules map one-to-one.
struct KeyID: Hashable, Comparable, Codable, ExpressibleByStringLiteral, CustomStringConvertible {
    let raw: String

    init(_ raw: String) {
        self.raw = KeyCatalog.canonicalName(raw)
    }

    init(stringLiteral value: String) {
        self.init(value)
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        self.init(try container.decode(String.self))
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(raw)
    }

    static func < (lhs: KeyID, rhs: KeyID) -> Bool { lhs.raw < rhs.raw }

    var description: String { raw }

    /// Karabiner's "vk_none": the key does nothing.
    static let vkNone: KeyID = "vk_none"
    /// The HHKB's own Fn key. It never reaches macOS; it switches the keyboard to its Fn layer.
    static let hhkbFn: KeyID = "hhkb_fn"

    var info: KeyInfo? { KeyCatalog.byID[self] }
    var symbol: String { info?.symbol ?? raw }
    var name: String { info?.name ?? raw }
    var vk: Int? { info?.vk }
    var category: KeyCategory { info?.category ?? .special }
    var isModifier: Bool { category == .modifier }
    var isKnown: Bool { info != nil }

    /// Label used on a keycap: the symbol, plus the side for modifiers when asked.
    var capLabel: String { symbol }

    /// Same key for macOS purposes: identical id, or identical virtual key code
    /// (e.g. HHKB's PrtSc sends the same code as F13 on a Mac).
    func isEquivalent(to other: KeyID) -> Bool {
        if self == other { return true }
        if let a = vk, let b = other.vk { return a == b }
        return false
    }
}

// MARK: - KeyInfo

enum KeyCategory: String, CaseIterable, Codable, Hashable {
    case letter, number, symbol, editing, modifier, navigation, function, keypad, media, special

    var title: String {
        switch self {
        case .letter: return "字母"
        case .number: return "数字"
        case .symbol: return "符号"
        case .editing: return "编辑 / 控制"
        case .modifier: return "修饰键"
        case .navigation: return "方向 / 翻页"
        case .function: return "功能键"
        case .keypad: return "小键盘"
        case .media: return "媒体 / 系统"
        case .special: return "特殊"
        }
    }
}

struct KeyInfo: Hashable {
    let id: KeyID
    /// macOS virtual key code (kVK_*), nil when macOS has none.
    let vk: Int?
    /// HID usage page (0x07 keyboard, 0x0C consumer, 0xFF Apple top case).
    let page: UInt32
    /// HID usage on that page, nil for keys that only exist inside this app.
    let usage: UInt32?
    let symbol: String
    let name: String
    let category: KeyCategory

    /// Value used by `hidutil` (`HIDKeyboardModifierMappingSrc/Dst`).
    var hidValue: UInt64? {
        guard let usage else { return nil }
        return (UInt64(page) << 32) | UInt64(usage)
    }
}

// MARK: - Catalog

enum KeyCatalog {
    /// Alternative spellings accepted on import (Karabiner aliases and a few friendly ones).
    static let aliases: [String: String] = [
        "japanese_kana": "lang1",
        "japanese_eisuu": "lang2",
        "left_alt": "left_option",
        "right_alt": "right_option",
        "left_gui": "left_command",
        "right_gui": "right_command",
        "return": "return_or_enter",
        "enter": "return_or_enter",
        "space": "spacebar",
        "backspace": "delete_or_backspace",
        "esc": "escape",
        "grave_accent": "grave_accent_and_tilde",
        "keypad_clear": "keypad_num_lock",
        "globe": "fn",
        "apple_fn": "fn",
        "fastforward": "fast_forward",
    ]

    static func canonicalName(_ name: String) -> String {
        let lower = name.lowercased()
        return aliases[lower] ?? lower
    }

    static let all: [KeyInfo] = buildAll()

    static let byID: [KeyID: KeyInfo] = {
        var result: [KeyID: KeyInfo] = [:]
        for info in all where result[info.id] == nil {
            result[info.id] = info
        }
        return result
    }()

    /// First entry wins, so preferred names are listed first in `buildAll`.
    static let byVK: [Int: KeyInfo] = {
        var result: [Int: KeyInfo] = [:]
        for info in all {
            if let vk = info.vk, result[vk] == nil {
                result[vk] = info
            }
        }
        return result
    }()

    static func keys(in category: KeyCategory) -> [KeyInfo] {
        all.filter { $0.category == category }
    }

    static let pickerCategories: [KeyCategory] = [
        .letter, .number, .symbol, .editing, .modifier, .navigation, .function, .keypad, .media, .special,
    ]

    private static func buildAll() -> [KeyInfo] {
        var list: [KeyInfo] = []

        func add(_ id: String, _ vk: Int?, _ usage: UInt32?, _ symbol: String, _ name: String,
                 _ category: KeyCategory, page: UInt32 = 0x07) {
            list.append(KeyInfo(id: KeyID(id), vk: vk, page: page, usage: usage,
                                symbol: symbol, name: name, category: category))
        }

        // Letters a–z (HID 0x04…0x1D)
        let letterVK: [Character: Int] = [
            "a": 0x00, "s": 0x01, "d": 0x02, "f": 0x03, "h": 0x04, "g": 0x05, "z": 0x06, "x": 0x07,
            "c": 0x08, "v": 0x09, "b": 0x0B, "q": 0x0C, "w": 0x0D, "e": 0x0E, "r": 0x0F, "y": 0x10,
            "t": 0x11, "o": 0x1F, "u": 0x20, "i": 0x22, "p": 0x23, "l": 0x25, "j": 0x26, "k": 0x28,
            "n": 0x2D, "m": 0x2E,
        ]
        var usage: UInt32 = 0x04
        for ch in "abcdefghijklmnopqrstuvwxyz" {
            let s = String(ch)
            add(s, letterVK[ch], usage, s.uppercased(), s.uppercased(), .letter)
            usage += 1
        }

        // Digits 1…0 (HID 0x1E…0x27)
        let digits: [(String, Int)] = [
            ("1", 0x12), ("2", 0x13), ("3", 0x14), ("4", 0x15), ("5", 0x17),
            ("6", 0x16), ("7", 0x1A), ("8", 0x1C), ("9", 0x19), ("0", 0x1D),
        ]
        usage = 0x1E
        for (digit, vk) in digits {
            add(digit, vk, usage, digit, digit, .number)
            usage += 1
        }

        // Editing / control
        add("return_or_enter", 0x24, 0x28, "↩", "Return", .editing)
        add("escape", 0x35, 0x29, "esc", "Escape", .editing)
        add("delete_or_backspace", 0x33, 0x2A, "⌫", "Delete（退格）", .editing)
        add("tab", 0x30, 0x2B, "⇥", "Tab", .editing)
        add("spacebar", 0x31, 0x2C, "␣", "Space 空格", .editing)
        add("delete_forward", 0x75, 0x4C, "⌦", "向前删除 Del", .editing)

        // Symbols
        add("hyphen", 0x1B, 0x2D, "-", "- 减号", .symbol)
        add("equal_sign", 0x18, 0x2E, "=", "= 等号", .symbol)
        add("open_bracket", 0x21, 0x2F, "[", "[ 左方括号", .symbol)
        add("close_bracket", 0x1E, 0x30, "]", "] 右方括号", .symbol)
        add("backslash", 0x2A, 0x31, "\\", "\\ 反斜杠", .symbol)
        add("semicolon", 0x29, 0x33, ";", "; 分号", .symbol)
        add("quote", 0x27, 0x34, "'", "' 引号", .symbol)
        add("grave_accent_and_tilde", 0x32, 0x35, "`", "` 反引号", .symbol)
        add("comma", 0x2B, 0x36, ",", ", 逗号", .symbol)
        add("period", 0x2F, 0x37, ".", ". 句号", .symbol)
        add("slash", 0x2C, 0x38, "/", "/ 斜杠", .symbol)
        add("non_us_pound", 0x2A, 0x32, "#", "ISO #", .symbol)
        add("non_us_backslash", 0x0A, 0x64, "§", "ISO §", .symbol)
        add("international1", 0x5E, 0x87, "_", "JIS _（ろ）", .symbol)
        add("international3", 0x5D, 0x89, "¥", "JIS ¥", .symbol)

        // Modifiers
        add("left_control", 0x3B, 0xE0, "⌃", "Control（左）", .modifier)
        add("left_shift", 0x38, 0xE1, "⇧", "Shift（左）", .modifier)
        add("left_option", 0x3A, 0xE2, "⌥", "Option（左）", .modifier)
        add("left_command", 0x37, 0xE3, "⌘", "Command（左）", .modifier)
        add("right_control", 0x3E, 0xE4, "⌃", "Control（右）", .modifier)
        add("right_shift", 0x3C, 0xE5, "⇧", "Shift（右）", .modifier)
        add("right_option", 0x3D, 0xE6, "⌥", "Option（右）", .modifier)
        add("right_command", 0x36, 0xE7, "⌘", "Command（右）", .modifier)
        add("caps_lock", 0x39, 0x39, "⇪", "Caps Lock", .modifier)
        add("fn", 0x3F, 0x03, "fn", "fn / 地球键（Apple）", .modifier, page: 0xFF)

        // Navigation
        add("up_arrow", 0x7E, 0x52, "↑", "↑ 上", .navigation)
        add("down_arrow", 0x7D, 0x51, "↓", "↓ 下", .navigation)
        add("left_arrow", 0x7B, 0x50, "←", "← 左", .navigation)
        add("right_arrow", 0x7C, 0x4F, "→", "→ 右", .navigation)
        add("home", 0x73, 0x4A, "↖", "Home", .navigation)
        add("end", 0x77, 0x4D, "↘", "End", .navigation)
        add("page_up", 0x74, 0x4B, "⇞", "Page Up", .navigation)
        add("page_down", 0x79, 0x4E, "⇟", "Page Down", .navigation)

        // Function keys (F-keys first so their names win for shared key codes)
        let functionVK: [Int] = [
            0x7A, 0x78, 0x63, 0x76, 0x60, 0x61, 0x62, 0x64, 0x65, 0x6D, 0x67, 0x6F,
            0x69, 0x6B, 0x71, 0x6A, 0x40, 0x4F, 0x50, 0x5A,
        ]
        for n in 1...24 {
            let hid: UInt32 = n <= 12 ? UInt32(0x3A + n - 1) : UInt32(0x68 + n - 13)
            let vk: Int? = n <= 20 ? functionVK[n - 1] : nil
            add("f\(n)", vk, hid, "F\(n)", "F\(n)", .function)
        }
        add("print_screen", 0x69, 0x46, "PrtSc", "Print Screen（Mac 上 = F13）", .function)
        add("scroll_lock", 0x6B, 0x47, "ScrLk", "Scroll Lock（Mac 上 = F14）", .function)
        add("pause", 0x71, 0x48, "Pause", "Pause（Mac 上 = F15）", .function)
        add("help", 0x72, 0x75, "Help", "Help", .editing)
        add("insert", 0x72, 0x49, "Ins", "Insert（Mac 上 = Help）", .editing)
        add("application", 0x6E, 0x65, "☰", "Application 菜单键", .editing)

        // Keypad
        add("keypad_num_lock", 0x47, 0x53, "⌧", "Clear / Num Lock", .keypad)
        add("keypad_slash", 0x4B, 0x54, "/", "小键盘 /", .keypad)
        add("keypad_asterisk", 0x43, 0x55, "*", "小键盘 *", .keypad)
        add("keypad_hyphen", 0x4E, 0x56, "−", "小键盘 −", .keypad)
        add("keypad_plus", 0x45, 0x57, "+", "小键盘 +", .keypad)
        add("keypad_enter", 0x4C, 0x58, "⌤", "Enter（小键盘）", .keypad)
        let keypadVK: [Int] = [0x53, 0x54, 0x55, 0x56, 0x57, 0x58, 0x59, 0x5B, 0x5C]
        for n in 1...9 {
            add("keypad_\(n)", keypadVK[n - 1], UInt32(0x59 + n - 1), "\(n)", "小键盘 \(n)", .keypad)
        }
        add("keypad_0", 0x52, 0x62, "0", "小键盘 0", .keypad)
        add("keypad_period", 0x41, 0x63, ".", "小键盘 .", .keypad)
        add("keypad_equal_sign", 0x51, 0x67, "=", "小键盘 =", .keypad)

        // Media / system
        add("mute", 0x4A, 0x7F, "🔇", "静音", .media)
        add("volume_increment", 0x48, 0x80, "🔊", "音量 +", .media)
        add("volume_decrement", 0x49, 0x81, "🔉", "音量 −", .media)
        add("power", nil, 0x66, "⏻", "电源", .media)
        add("eject", nil, 0xB8, "⏏", "推出", .media, page: 0x0C)
        add("play_or_pause", nil, 0xCD, "⏯", "播放 / 暂停", .media, page: 0x0C)
        add("fast_forward", nil, 0xB3, "⏩", "快进", .media, page: 0x0C)
        add("rewind", nil, 0xB4, "⏪", "倒回", .media, page: 0x0C)
        add("scan_next_track", nil, 0xB5, "⏭", "下一曲", .media, page: 0x0C)
        add("scan_previous_track", nil, 0xB6, "⏮", "上一曲", .media, page: 0x0C)
        add("display_brightness_increment", nil, 0x6F, "🔆", "亮度 +", .media, page: 0x0C)
        add("display_brightness_decrement", nil, 0x70, "🔅", "亮度 −", .media, page: 0x0C)

        // Input-method keys and app-internal keys
        add("lang1", 0x68, 0x90, "かな", "かな / 한/영", .special)
        add("lang2", 0x66, 0x91, "英数", "英数", .special)
        add("hhkb_fn", nil, nil, "Fn", "HHKB Fn（切到 Fn 层）", .special)
        add("vk_none", nil, 0x00, "∅", "无（禁用此键）", .special)

        return list
    }
}
