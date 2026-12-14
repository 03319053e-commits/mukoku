import Foundation

// MARK: - Mods (side-less modifier set)

struct Mods: OptionSet, Hashable, Codable {
    let rawValue: Int

    init(rawValue: Int) {
        self.rawValue = rawValue
    }

    static let control = Mods(rawValue: 1 << 0)
    static let option = Mods(rawValue: 1 << 1)
    static let shift = Mods(rawValue: 1 << 2)
    static let command = Mods(rawValue: 1 << 3)
    /// Apple fn / Globe. The HHKB never sends it (its Fn is handled inside the keyboard).
    static let fn = Mods(rawValue: 1 << 4)

    static let basic: Mods = [.control, .option, .shift, .command]

    /// macOS order: ⌃⌥⇧⌘
    var symbols: String {
        var text = ""
        if contains(.fn) { text += "fn" }
        if contains(.control) { text += "⌃" }
        if contains(.option) { text += "⌥" }
        if contains(.shift) { text += "⇧" }
        if contains(.command) { text += "⌘" }
        return text
    }

    var words: String {
        var parts: [String] = []
        if contains(.fn) { parts.append("fn") }
        if contains(.control) { parts.append("Control") }
        if contains(.option) { parts.append("Option") }
        if contains(.shift) { parts.append("Shift") }
        if contains(.command) { parts.append("Command") }
        return parts.joined(separator: " + ")
    }

    var modifierCount: Int {
        [Mods.control, .option, .shift, .command, .fn].filter { contains($0) }.count
    }

    /// Accessibility `AXMenuItemCmdModifiers`: ⌘ is implied unless bit 3 ("no command") is set.
    static func fromAX(_ value: Int) -> Mods {
        var mods = Mods()
        if value & 8 == 0 { mods.insert(.command) }
        if value & 1 != 0 { mods.insert(.shift) }
        if value & 2 != 0 { mods.insert(.option) }
        if value & 4 != 0 { mods.insert(.control) }
        return mods
    }

    /// `NSEvent.ModifierFlags` / symbolic-hotkey raw values.
    static func fromCocoa(_ raw: UInt) -> Mods {
        var mods = Mods()
        if raw & (1 << 17) != 0 { mods.insert(.shift) }
        if raw & (1 << 18) != 0 { mods.insert(.control) }
        if raw & (1 << 19) != 0 { mods.insert(.option) }
        if raw & (1 << 20) != 0 { mods.insert(.command) }
        if raw & (1 << 23) != 0 { mods.insert(.fn) }
        return mods
    }

    /// Layers in the order a Mac user expects to browse them.
    static let canonicalLayers: [Mods] = [
        [.command], [.shift, .command], [.option, .command], [.control, .command],
        [.option, .shift, .command], [.control, .shift, .command], [.control, .option, .command],
        [.control, .option, .shift, .command],
        [.control], [.control, .shift], [.control, .option], [.option], [.option, .shift], [.shift], [],
    ]

    var layerSortIndex: Int {
        Mods.canonicalLayers.firstIndex(of: subtracting(.fn)) ?? 99
    }

    /// Key ids that produce these modifiers (both sides).
    var keyIDs: [KeyID] {
        var ids: [KeyID] = []
        if contains(.control) { ids += ["left_control", "right_control"] }
        if contains(.option) { ids += ["left_option", "right_option"] }
        if contains(.shift) { ids += ["left_shift", "right_shift"] }
        if contains(.command) { ids += ["left_command", "right_command"] }
        if contains(.fn) { ids += ["fn"] }
        return ids
    }

    static func forModifierKey(_ key: KeyID) -> Mods {
        switch key.raw {
        case "left_control", "right_control": return .control
        case "left_option", "right_option": return .option
        case "left_shift", "right_shift": return .shift
        case "left_command", "right_command": return .command
        case "fn": return .fn
        default: return []
        }
    }
}

// MARK: - ModKey (Karabiner modifier names, optionally sided)

enum ModKey: String, Codable, CaseIterable, Hashable {
    case command
    case leftCommand = "left_command"
    case rightCommand = "right_command"
    case control
    case leftControl = "left_control"
    case rightControl = "right_control"
    case option
    case leftOption = "left_option"
    case rightOption = "right_option"
    case shift
    case leftShift = "left_shift"
    case rightShift = "right_shift"
    case fn
    case capsLock = "caps_lock"

    init?(karabinerName: String) {
        self.init(rawValue: KeyCatalog.canonicalName(karabinerName))
    }

    var generic: Mods {
        switch self {
        case .command, .leftCommand, .rightCommand: return .command
        case .control, .leftControl, .rightControl: return .control
        case .option, .leftOption, .rightOption: return .option
        case .shift, .leftShift, .rightShift: return .shift
        case .fn: return .fn
        case .capsLock: return []
        }
    }

    var isSided: Bool {
        switch self {
        case .leftCommand, .rightCommand, .leftControl, .rightControl,
             .leftOption, .rightOption, .leftShift, .rightShift:
            return true
        default:
            return false
        }
    }

    var symbol: String {
        let base = self == .capsLock ? "⇪" : generic.symbols
        switch self {
        case .leftCommand, .leftControl, .leftOption, .leftShift: return "左" + base
        case .rightCommand, .rightControl, .rightOption, .rightShift: return "右" + base
        default: return base
        }
    }

    static let simpleChoices: [ModKey] = [.control, .option, .shift, .command]
}

extension Array where Element == ModKey {
    var generic: Mods {
        reduce(Mods()) { $0.union($1.generic) }
    }

    var symbols: String {
        // Keep the macOS order for side-less keys, then any sided ones.
        let plain = filter { !$0.isSided && $0 != .capsLock }.generic.symbols
        let sided = filter { $0.isSided }.map { $0.symbol }.joined()
        let caps = contains(.capsLock) ? "⇪" : ""
        return caps + sided + plain
    }
}
