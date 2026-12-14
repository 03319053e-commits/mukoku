import Foundation

// MARK: - Rule models

/// One key pressed together with modifiers (Karabiner's `to` event).
struct KeyStroke: Codable, Hashable {
    var key: KeyID
    var mods: [ModKey] = []

    var genericMods: Mods { mods.generic }
    var display: String { mods.symbols + key.symbol }
}

/// Key → key, applied at the HID level with `hidutil` (Karabiner's simple_modifications).
struct SimpleRemap: Codable, Hashable, Identifiable {
    var id = UUID()
    var from: KeyID
    var to: KeyID
    var enabled = true
    var source: String? = nil

    var display: String { "\(from.symbol) → \(to.symbol)" }
    var longDisplay: String { "\(from.name) → \(to.name)" }
}

enum ComboAction: Codable, Hashable {
    case keys([KeyStroke])
    case shell(String)

    var display: String {
        switch self {
        case .keys(let strokes):
            let real = strokes.filter { $0.key != .vkNone }
            return real.isEmpty ? "（无）" : real.map { $0.display }.joined(separator: " ")
        case .shell(let command):
            return "$ " + command
        }
    }
}

/// Modifiers + key → keys or a shell command (Karabiner's complex "basic" manipulator).
struct ComboRule: Codable, Hashable, Identifiable {
    var id = UUID()
    var title: String
    var fromKey: KeyID
    var mandatory: [ModKey] = []
    var optional: [ModKey] = []
    var optionalAny = false
    var action: ComboAction
    var appIf: [String] = []
    var appUnless: [String] = []
    var enabled = true
    var source: String? = nil
    var note: String? = nil

    var fromDisplay: String { mandatory.symbols + fromKey.symbol }
    var display: String { "\(fromDisplay) → \(action.display)" }
}

/// A modifier tapped on its own sends other keys (Karabiner's `to_if_alone`).
struct AloneRule: Codable, Hashable, Identifiable {
    var id = UUID()
    var modifier: KeyID
    var strokes: [KeyStroke]
    var timeoutMs = 1000
    var enabled = true
    var source: String? = nil

    var display: String {
        "单按 \(modifier.name) → " + strokes.map { $0.display }.joined(separator: " ")
    }
}

enum DeviceScope: Codable, Hashable {
    case allKeyboards
    case device(vendorID: Int, productID: Int, name: String)

    var title: String {
        switch self {
        case .allKeyboards:
            return "所有键盘"
        case .device(let vendorID, let productID, let name):
            return "\(name)（\(String(format: "0x%04X", vendorID)):\(String(format: "0x%04X", productID))）"
        }
    }
}

// MARK: - Matching (pure, shared by the event-tap engine and the self-test)

struct ModifierState: Equatable {
    var generic: Mods
    var sided: Set<ModKey>
    var capsLock: Bool

    init(generic: Mods, sided: Set<ModKey> = [], capsLock: Bool = false) {
        self.generic = generic
        self.sided = sided
        self.capsLock = capsLock
    }

    func satisfies(_ key: ModKey) -> Bool {
        switch key {
        case .command, .control, .option, .shift, .fn:
            return generic.contains(key.generic)
        case .capsLock:
            return capsLock
        default:
            return sided.contains(key)
        }
    }
}

struct CompiledCombo {
    let rule: ComboRule
    let fromVK: Int
    private let appIf: [NSRegularExpression]
    private let appUnless: [NSRegularExpression]

    init?(_ rule: ComboRule) {
        guard rule.enabled, let vk = rule.fromKey.vk else { return nil }
        self.rule = rule
        self.fromVK = vk
        self.appIf = rule.appIf.compactMap { try? NSRegularExpression(pattern: $0) }
        self.appUnless = rule.appUnless.compactMap { try? NSRegularExpression(pattern: $0) }
    }

    func matches(vk: Int, state: ModifierState, bundleID: String?) -> Bool {
        guard vk == fromVK else { return false }
        for key in rule.mandatory where !state.satisfies(key) {
            return false
        }
        if !rule.optionalAny {
            let allowed = rule.mandatory.generic.union(rule.optional.generic)
            // Apple fn is ignored: macOS sets it on every arrow / F-key event.
            let pressed = state.generic.intersection(.basic)
            if !pressed.subtracting(allowed).isEmpty { return false }
        }
        if !appIf.isEmpty || !appUnless.isEmpty {
            let id = bundleID ?? ""
            let range = NSRange(id.startIndex..., in: id)
            if !appIf.isEmpty && !appIf.contains(where: { $0.firstMatch(in: id, range: range) != nil }) {
                return false
            }
            if appUnless.contains(where: { $0.firstMatch(in: id, range: range) != nil }) {
                return false
            }
        }
        return true
    }
}

enum RuleMatcher {
    /// Karabiner semantics: mandatory modifiers are consumed, the rest stay pressed,
    /// and the stroke's own modifiers are added.
    static func outputMods(state: ModifierState, rule: ComboRule, stroke: KeyStroke) -> Mods {
        state.generic.intersection(.basic)
            .subtracting(rule.mandatory.generic)
            .union(stroke.genericMods.intersection(.basic))
    }
}
