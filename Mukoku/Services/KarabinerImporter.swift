import Foundation

struct KarabinerProfileInfo: Identifiable, Hashable {
    let id: Int
    let name: String
    let selected: Bool
}

struct KarabinerImportReport {
    var profileName = ""
    var simple: [SimpleRemap] = []
    var combos: [ComboRule] = []
    var alones: [AloneRule] = []
    /// Rules that could not be imported, with a reason.
    var skipped: [String] = []
    var notes: [String] = []

    var isEmpty: Bool { simple.isEmpty && combos.isEmpty && alones.isEmpty }
    var importedCount: Int { simple.count + combos.count + alones.count }
}

enum KarabinerImportError: LocalizedError {
    case notJSON
    case noProfiles

    var errorDescription: String? {
        switch self {
        case .notJSON: return "文件不是有效的 JSON。"
        case .noProfiles: return "没有找到 profiles，也不是 complex_modifications 规则文件。"
        }
    }
}

/// Reads ~/.config/karabiner/karabiner.json (or a complex_modifications rule file) and converts
/// what Mukoku's engine can run: simple key→key remaps, modifier+key combos, shell commands,
/// and modifiers tapped alone. Everything else is listed in `skipped` with a reason.
enum KarabinerImporter {
    /// PFU Limited — the HHKB's USB vendor id.
    static let hhkbVendorID = 1278

    static var defaultConfigURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".config/karabiner/karabiner.json")
    }

    static var configDirectory: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".config/karabiner")
    }

    static func profiles(in data: Data) throws -> [KarabinerProfileInfo] {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw KarabinerImportError.notJSON
        }
        guard let profiles = root["profiles"] as? [[String: Any]] else { return [] }
        return profiles.enumerated().map { index, profile in
            KarabinerProfileInfo(
                id: index,
                name: (profile["name"] as? String) ?? "Profile \(index + 1)",
                selected: (profile["selected"] as? Bool) ?? false
            )
        }
    }

    static func importData(_ data: Data, profileIndex: Int?) throws -> KarabinerImportReport {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw KarabinerImportError.notJSON
        }
        var report = KarabinerImportReport()

        // A complex_modifications asset file: { "title": ..., "rules": [...] }
        if let rules = root["rules"] as? [[String: Any]] {
            report.profileName = (root["title"] as? String) ?? "规则文件"
            parseRules(rules, into: &report, source: "Karabiner · \(report.profileName)")
            return report
        }

        guard let profiles = root["profiles"] as? [[String: Any]], !profiles.isEmpty else {
            throw KarabinerImportError.noProfiles
        }
        let selectedIndex = profiles.firstIndex(where: { ($0["selected"] as? Bool) == true }) ?? 0
        let index = min(max(profileIndex ?? selectedIndex, 0), profiles.count - 1)
        let profile = profiles[index]
        let name = (profile["name"] as? String) ?? "Profile \(index + 1)"
        report.profileName = name
        let source = "Karabiner · \(name)"

        parseSimple(profile["simple_modifications"], into: &report, source: source)

        if let devices = profile["devices"] as? [[String: Any]] {
            for device in devices {
                let identifiers = (device["identifiers"] as? [String: Any]) ?? [:]
                let vendor = identifiers["vendor_id"] as? Int
                let product = identifiers["product_id"] as? Int
                let entries = (device["simple_modifications"] as? [Any]) ?? []
                if entries.isEmpty { continue }
                if (device["ignore"] as? Bool) == true { continue }
                if vendor == hhkbVendorID {
                    parseSimple(device["simple_modifications"], into: &report, source: source + " · HHKB")
                } else {
                    let v = vendor.map { String($0) } ?? "?"
                    let p = product.map { String($0) } ?? "?"
                    report.skipped.append("设备 \(v):\(p) 的专用简单映射（只导入 HHKB 的设备规则）")
                }
            }
        }

        if let fnKeys = profile["fn_function_keys"] as? [Any], !fnKeys.isEmpty {
            report.notes.append("fn_function_keys 只作用于带 fn 键的 Apple 键盘，HHKB 用不到，已跳过。")
        }

        if let complex = profile["complex_modifications"] as? [String: Any],
           let rules = complex["rules"] as? [[String: Any]] {
            parseRules(rules, into: &report, source: source)
        }
        return report
    }

    // MARK: Simple modifications

    private static func parseSimple(_ value: Any?, into report: inout KarabinerImportReport, source: String) {
        if let entries = value as? [[String: Any]] {
            for entry in entries {
                guard let from = entry["from"] as? [String: Any] else { continue }
                guard let fromName = (from["key_code"] as? String) ?? (from["consumer_key_code"] as? String) else {
                    report.skipped.append("简单映射：不支持的 from（鼠标键等）")
                    continue
                }
                let targets = eventList(entry["to"])
                guard targets.count == 1 else {
                    report.skipped.append("简单映射 \(fromName)：to 为空或包含多个按键")
                    continue
                }
                let target = targets[0]
                guard target["modifiers"] == nil,
                      let toName = (target["key_code"] as? String) ?? (target["consumer_key_code"] as? String)
                else {
                    report.skipped.append("简单映射 \(fromName)：to 不是单个按键")
                    continue
                }
                addSimple(from: fromName, to: toName, into: &report, source: source)
            }
        } else if let legacy = value as? [String: String] {
            // Karabiner-Elements before v12 stored { "from": "to" }.
            for (fromName, toName) in legacy.sorted(by: { $0.key < $1.key }) {
                addSimple(from: fromName, to: toName, into: &report, source: source)
            }
        }
    }

    private static func addSimple(from fromName: String, to toName: String,
                                  into report: inout KarabinerImportReport, source: String) {
        let from = KeyID(fromName)
        let to = KeyID(toName)
        guard from.info?.hidValue != nil, to.info?.hidValue != nil else {
            report.skipped.append("简单映射 \(fromName) → \(toName)：未知键码")
            return
        }
        report.simple.append(SimpleRemap(from: from, to: to, enabled: true, source: source))
    }

    // MARK: Complex modifications

    private enum Parsed {
        case combo(ComboRule)
        case alone(AloneRule, SimpleRemap?)
        case simple(SimpleRemap)
        case skipped(String)
    }

    private static func parseRules(_ rules: [[String: Any]], into report: inout KarabinerImportReport, source: String) {
        for (ruleIndex, rule) in rules.enumerated() {
            if (rule["enabled"] as? Bool) == false { continue }
            var description = (rule["description"] as? String) ?? ""
            if description.isEmpty { description = "规则 \(ruleIndex + 1)" }
            guard let manipulators = rule["manipulators"] as? [[String: Any]] else { continue }
            for (index, manipulator) in manipulators.enumerated() {
                let label = manipulators.count > 1 ? "\(description) #\(index + 1)" : description
                switch parseManipulator(manipulator, title: description, source: source) {
                case .combo(let combo):
                    report.combos.append(combo)
                case .alone(let alone, let extra):
                    report.alones.append(alone)
                    if let extra { report.simple.append(extra) }
                case .simple(let simple):
                    report.simple.append(simple)
                case .skipped(let reason):
                    report.skipped.append("「\(label)」\(reason)")
                }
            }
        }
    }

    private static func parseManipulator(_ m: [String: Any], title: String, source: String) -> Parsed {
        if let type = m["type"] as? String, type != "basic" {
            return .skipped("类型 \(type) 暂不支持")
        }
        guard let from = m["from"] as? [String: Any] else { return .skipped("缺少 from") }
        if from["simultaneous"] != nil { return .skipped("同时按键（simultaneous）暂不支持") }
        guard let fromName = from["key_code"] as? String else {
            if from["consumer_key_code"] != nil { return .skipped("媒体键作为触发键暂不支持") }
            if from["pointing_button"] != nil { return .skipped("鼠标按键暂不支持") }
            return .skipped("无法识别的 from")
        }
        let fromKey = KeyID(fromName)
        guard fromKey.isKnown, fromKey.vk != nil else { return .skipped("未知键码 \(fromName)") }

        // Modifiers
        var mandatory: [ModKey] = []
        var optional: [ModKey] = []
        var optionalAny = false
        if let mods = from["modifiers"] as? [String: Any] {
            for name in stringList(mods["mandatory"]) {
                guard let key = ModKey(karabinerName: name) else { return .skipped("未知修饰键 \(name)") }
                mandatory.append(key)
            }
            for name in stringList(mods["optional"]) {
                if name == "any" {
                    optionalAny = true
                } else if let key = ModKey(karabinerName: name) {
                    optional.append(key)
                }
            }
        }

        // Conditions
        var appIf: [String] = []
        var appUnless: [String] = []
        if let conditions = m["conditions"] as? [[String: Any]] {
            for condition in conditions {
                let type = (condition["type"] as? String) ?? ""
                switch type {
                case "frontmost_application_if", "frontmost_application_unless":
                    let ids = stringList(condition["bundle_identifiers"])
                    if ids.isEmpty { return .skipped("按文件路径匹配应用暂不支持") }
                    if type.hasSuffix("_if") { appIf += ids } else { appUnless += ids }
                case "device_if":
                    let devices = (condition["identifiers"] as? [[String: Any]]) ?? []
                    if !devices.contains(where: { ($0["vendor_id"] as? Int) == hhkbVendorID }) {
                        return .skipped("只对其他设备生效（device_if）")
                    }
                case "device_unless":
                    let devices = (condition["identifiers"] as? [[String: Any]]) ?? []
                    if devices.contains(where: { ($0["vendor_id"] as? Int) == hhkbVendorID }) {
                        return .skipped("排除了 HHKB（device_unless）")
                    }
                case "keyboard_type_if", "keyboard_type_unless":
                    continue
                default:
                    return .skipped("条件 \(type) 暂不支持")
                }
            }
        }

        let toEvents = eventList(m["to"])
        let aloneEvents = eventList(m["to_if_alone"])
        var ignored: [String] = []
        for key in ["to_if_held_down", "to_after_key_up", "to_delayed_action"] where m[key] != nil {
            ignored.append(key)
        }

        // Modifier tapped alone, e.g. left_control → escape
        if fromKey.isModifier && !aloneEvents.isEmpty {
            guard mandatory.isEmpty else { return .skipped("带必需修饰键的 to_if_alone 暂不支持") }
            guard appIf.isEmpty && appUnless.isEmpty else { return .skipped("带应用条件的 to_if_alone 暂不支持") }
            guard let aloneStrokes = parseStrokes(aloneEvents) else { return .skipped("to_if_alone 含不支持的事件") }
            var target = fromKey
            var extra: SimpleRemap? = nil
            if toEvents.count == 1 {
                guard toEvents[0]["modifiers"] == nil,
                      let name = toEvents[0]["key_code"] as? String,
                      KeyID(name).isModifier else {
                    return .skipped("to 部分不是单个修饰键")
                }
                let toKey = KeyID(name)
                if toKey != fromKey {
                    extra = SimpleRemap(from: fromKey, to: toKey, enabled: true, source: source)
                    target = toKey
                }
            } else if toEvents.count > 1 {
                return .skipped("to 部分过于复杂")
            }
            let rule = AloneRule(modifier: target, strokes: aloneStrokes, timeoutMs: 1000, enabled: true,
                                 source: source + " · " + title)
            return .alone(rule, extra)
        }

        // Modifier → modifier without extras is just a simple remap.
        if fromKey.isModifier {
            if mandatory.isEmpty && appIf.isEmpty && appUnless.isEmpty && toEvents.count == 1,
               toEvents[0]["modifiers"] == nil,
               let name = toEvents[0]["key_code"] as? String,
               KeyID(name).info?.hidValue != nil {
                return .simple(SimpleRemap(from: fromKey, to: KeyID(name), enabled: true, source: source))
            }
            return .skipped("修饰键作为触发键（除 to_if_alone 外）暂不支持")
        }

        if !aloneEvents.isEmpty { ignored.append("to_if_alone") }
        guard !toEvents.isEmpty else { return .skipped("缺少 to") }

        let action: ComboAction
        if toEvents.count == 1, let command = toEvents[0]["shell_command"] as? String {
            action = .shell(command)
        } else {
            guard let outStrokes = parseStrokes(toEvents) else {
                return .skipped("to 含不支持的事件（变量 / 鼠标 / 输入法切换等）")
            }
            if outStrokes.contains(where: { $0.key.isModifier }) {
                return .skipped("输出单独的修饰键暂不支持")
            }
            action = .keys(outStrokes)
        }

        var rule = ComboRule(title: title, fromKey: fromKey, mandatory: mandatory, optional: optional,
                             optionalAny: optionalAny, action: action, appIf: appIf, appUnless: appUnless,
                             enabled: true, source: source)
        if !ignored.isEmpty {
            rule.note = "已忽略 " + ignored.joined(separator: "、")
        }
        return .combo(rule)
    }

    // MARK: Helpers

    private static func parseStrokes(_ events: [[String: Any]]) -> [KeyStroke]? {
        var result: [KeyStroke] = []
        for event in events {
            guard let name = (event["key_code"] as? String) ?? (event["consumer_key_code"] as? String) else {
                return nil
            }
            let key = KeyID(name)
            guard key.isKnown else { return nil }
            var mods: [ModKey] = []
            for modName in stringList(event["modifiers"]) {
                guard let mod = ModKey(karabinerName: modName) else { return nil }
                mods.append(mod)
            }
            result.append(KeyStroke(key: key, mods: mods))
        }
        return result
    }

    private static func eventList(_ value: Any?) -> [[String: Any]] {
        if let list = value as? [[String: Any]] { return list }
        if let single = value as? [String: Any] { return [single] }
        return []
    }

    private static func stringList(_ value: Any?) -> [String] {
        if let list = value as? [String] { return list }
        if let single = value as? String { return [single] }
        return []
    }
}
