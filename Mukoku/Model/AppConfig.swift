import Foundation

enum KeyboardThemeID: String, Codable, CaseIterable, Identifiable {
    case white, charcoal, snow, glass

    var id: String { rawValue }

    var title: String {
        switch self {
        case .white: return "白"
        case .charcoal: return "墨"
        case .snow: return "雪"
        case .glass: return "液态玻璃"
        }
    }
}

enum LegendMode: String, Codable, CaseIterable, Identifiable {
    /// 無刻印: only the shortcuts are written on the caps.
    case blank
    /// Faint printed legends where no shortcut is shown.
    case printed

    var id: String { rawValue }

    var title: String {
        switch self {
        case .blank: return "无刻（只显示快捷键）"
        case .printed: return "空白处显示印字"
        }
    }
}

enum TriggerKey: String, Codable, CaseIterable, Identifiable {
    case command, option, control

    var id: String { rawValue }

    var mods: Mods {
        switch self {
        case .command: return .command
        case .option: return .option
        case .control: return .control
        }
    }

    var title: String {
        switch self {
        case .command: return "⌘ Command（HHKB 的 ◇）"
        case .option: return "⌥ Option（HHKB 的 Alt）"
        case .control: return "⌃ Control"
        }
    }

    var symbol: String { mods.symbols }
}

struct TriggerConfig: Codable, Equatable {
    var holdEnabled = true
    var holdDelay = 0.7
    var key: TriggerKey = .command
    var doubleTapEnabled = true

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        holdEnabled = c.value(.holdEnabled, true)
        holdDelay = c.value(.holdDelay, 0.7)
        key = c.value(.key, .command)
        doubleTapEnabled = c.value(.doubleTapEnabled, true)
    }
}

struct AppConfig: Codable, Equatable {
    var dip = DIPSwitches()
    var keyOverrides: [String: KeyOverride] = [:]
    var theme: KeyboardThemeID = .white
    var legends: LegendMode = .blank
    var trigger = TriggerConfig()
    var showSystem = true
    var showEmacs = true
    var showRemaps = true
    var defaultScope: SheetScope = .all
    var simpleRemaps: [SimpleRemap] = []
    var comboRules: [ComboRule] = []
    var aloneRules: [AloneRule] = []
    var remapEnabled = false
    var deviceScope: DeviceScope = .allKeyboards
    var rulesFromKarabiner = false
    var onboarded = false

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        dip = c.value(.dip, DIPSwitches())
        keyOverrides = c.value(.keyOverrides, [:])
        theme = c.value(.theme, .white)
        legends = c.value(.legends, .blank)
        trigger = c.value(.trigger, TriggerConfig())
        showSystem = c.value(.showSystem, true)
        showEmacs = c.value(.showEmacs, true)
        showRemaps = c.value(.showRemaps, true)
        defaultScope = c.value(.defaultScope, .all)
        simpleRemaps = c.value(.simpleRemaps, [])
        comboRules = c.value(.comboRules, [])
        aloneRules = c.value(.aloneRules, [])
        remapEnabled = c.value(.remapEnabled, false)
        deviceScope = c.value(.deviceScope, .allKeyboards)
        rulesFromKarabiner = c.value(.rulesFromKarabiner, false)
        onboarded = c.value(.onboarded, false)
    }

    var hasEngineRules: Bool {
        comboRules.contains { $0.enabled } || aloneRules.contains { $0.enabled }
    }
}

enum ConfigStore {
    static var directory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support")
        return base.appendingPathComponent("Mukoku", isDirectory: true)
    }

    static var fileURL: URL { directory.appendingPathComponent("config.json") }

    static func load() -> AppConfig? {
        guard let data = try? Data(contentsOf: fileURL) else { return nil }
        return try? JSONDecoder().decode(AppConfig.self, from: data)
    }

    @discardableResult
    static func save(_ config: AppConfig) -> Bool {
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try encoder.encode(config)
            try data.write(to: fileURL, options: .atomic)
            return true
        } catch {
            return false
        }
    }
}
