import Foundation

/// Turns what a menu item reports (character, glyph, virtual key) into a `KeyID`.
enum KeyResolver {
    struct LayoutEntry {
        let key: KeyID
        let shift: Bool
    }

    struct Resolution: Equatable {
        let key: KeyID
        let text: String
        /// The character needs ⇧ on a US layout ("+", "?", "{" …).
        let impliedShift: Bool
    }

    static let usUnshifted: [Character: KeyID] = [
        "-": "hyphen", "=": "equal_sign", "[": "open_bracket", "]": "close_bracket", "\\": "backslash",
        ";": "semicolon", "'": "quote", "`": "grave_accent_and_tilde", ",": "comma", ".": "period",
        "/": "slash",
        "1": "1", "2": "2", "3": "3", "4": "4", "5": "5", "6": "6", "7": "7", "8": "8", "9": "9", "0": "0",
    ]

    static let usShifted: [Character: KeyID] = [
        "!": "1", "@": "2", "#": "3", "$": "4", "%": "5", "^": "6", "&": "7", "*": "8", "(": "9", ")": "0",
        "_": "hyphen", "+": "equal_sign", "{": "open_bracket", "}": "close_bracket", "|": "backslash",
        ":": "semicolon", "\"": "quote", "~": "grave_accent_and_tilde", "<": "comma", ">": "period",
        "?": "slash",
    ]

    /// Control characters and AppKit's NSFunctionKey private-use characters.
    static func specialKey(for scalar: Unicode.Scalar) -> KeyID? {
        switch scalar.value {
        case 0x03: return "keypad_enter"
        case 0x08, 0x7F: return "delete_or_backspace"
        case 0x09, 0x19: return "tab"
        case 0x0A, 0x0D: return "return_or_enter"
        case 0x1B: return "escape"
        case 0x20: return "spacebar"
        case 0xF700: return "up_arrow"
        case 0xF701: return "down_arrow"
        case 0xF702: return "left_arrow"
        case 0xF703: return "right_arrow"
        case 0xF704...0xF71B:
            return KeyID("f\(Int(scalar.value) - 0xF704 + 1)")
        case 0xF727: return "insert"
        case 0xF728: return "delete_forward"
        case 0xF729: return "home"
        case 0xF72B: return "end"
        case 0xF72C: return "page_up"
        case 0xF72D: return "page_down"
        case 0xF739: return "keypad_num_lock"
        case 0xF746: return "help"
        // Some apps report the printed glyph instead of the key character.
        case 0x232B: return "delete_or_backspace"   // ⌫
        case 0x2326: return "delete_forward"        // ⌦
        case 0x21A9, 0x23CE: return "return_or_enter" // ↩ ⏎
        case 0x2324: return "keypad_enter"          // ⌤
        case 0x21E5: return "tab"                   // ⇥
        case 0x238B: return "escape"                // ⎋
        case 0x2423: return "spacebar"              // ␣
        case 0x2190: return "left_arrow"            // ←
        case 0x2191: return "up_arrow"              // ↑
        case 0x2192: return "right_arrow"           // →
        case 0x2193: return "down_arrow"            // ↓
        case 0x2196: return "home"                  // ↖
        case 0x2198: return "end"                   // ↘
        case 0x21DE: return "page_up"               // ⇞
        case 0x21DF: return "page_down"             // ⇟
        default: return nil
        }
    }

    /// Carbon menu glyph codes (kMenu…Glyph) reported in `AXMenuItemCmdGlyph`.
    static func glyphKey(_ glyph: Int) -> KeyID? {
        switch glyph {
        case 0x02, 0x03: return "tab"
        case 0x04: return "keypad_enter"
        case 0x09: return "spacebar"
        case 0x0A: return "delete_forward"
        case 0x0B, 0x0C, 0x0D: return "return_or_enter"
        case 0x17: return "delete_or_backspace"
        case 0x1B: return "escape"
        case 0x1C: return "keypad_num_lock"
        case 0x62: return "page_up"
        case 0x63: return "caps_lock"
        case 0x64: return "left_arrow"
        case 0x65: return "right_arrow"
        case 0x66: return "home"
        case 0x67: return "help"
        case 0x68: return "up_arrow"
        case 0x69: return "end"
        case 0x6A: return "down_arrow"
        case 0x6B: return "page_down"
        case 0x6F...0x7A: return KeyID("f\(glyph - 0x6F + 1)")
        case 0x87...0x89: return KeyID("f\(glyph - 0x87 + 13)")
        case 0x8C: return "eject"
        case 0x8D: return "lang2"
        case 0x8E: return "lang1"
        case 0x8F...0x92: return KeyID("f\(glyph - 0x8F + 16)")
        default: return nil
        }
    }

    static func resolve(char: String?, glyph: Int?, vk: Int?, layoutMap: [String: LayoutEntry]) -> Resolution? {
        if let char, let scalar = char.unicodeScalars.first {
            if let key = specialKey(for: scalar) {
                return Resolution(key: key, text: key.symbol, impliedShift: false)
            }
            let single = String(char.prefix(1))
            if let first = single.first, first.isASCII, first.isLetter {
                // Menus report letters upper-case; ⇧ is listed separately in the modifiers.
                return Resolution(key: KeyID(single.lowercased()), text: single.uppercased(), impliedShift: false)
            }
            if let entry = layoutMap[single] {
                return Resolution(key: entry.key, text: single, impliedShift: entry.shift)
            }
            if let first = single.first {
                if let key = usUnshifted[first] {
                    return Resolution(key: key, text: single, impliedShift: false)
                }
                if let key = usShifted[first] {
                    return Resolution(key: key, text: single, impliedShift: true)
                }
            }
        }
        if let glyph, glyph != 0, let key = glyphKey(glyph) {
            return Resolution(key: key, text: key.symbol, impliedShift: false)
        }
        // Virtual keys are only trusted for non-character keys (some apps report vk 0 = "A" by default).
        if let vk, vk != 0, let info = KeyCatalog.byVK[vk] {
            switch info.category {
            case .navigation, .function, .editing, .keypad:
                return Resolution(key: info.id, text: info.symbol, impliedShift: false)
            default:
                return nil
            }
        }
        return nil
    }
}
