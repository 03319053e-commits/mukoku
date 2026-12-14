import Foundation

struct SelfTestResult: Identifiable {
    let id: Int
    let name: String
    let passed: Bool
    let detail: String
}

/// Checks of the pure logic (layout, keymap, menu decoding, Karabiner import, rule matching).
/// Shown on the About page so a build can be verified on the Mac it runs on.
enum SelfTest {
    static func run() -> [SelfTestResult] {
        var results: [SelfTestResult] = []
        func check(_ name: String, _ condition: Bool, _ detail: String = "") {
            results.append(SelfTestResult(id: results.count, name: name, passed: condition, detail: detail))
        }

        // Key catalog
        let ids = KeyCatalog.all.map { $0.id }
        check("键码表没有重复项", Set(ids).count == ids.count)
        check("caps_lock 的 HID 值正确", KeyID("caps_lock").info?.hidValue == 0x7_0000_0039)
        check("Karabiner 别名 left_alt = left_option", KeyID("left_alt") == KeyID("left_option"))
        check("26 个字母都有 macOS 键码", KeyCatalog.keys(in: .letter).allSatisfy { $0.vk != nil })

        // Layout geometry
        check("HHKB 共 60 个键", HHKBLayout.keys.count == 60, "\(HHKBLayout.keys.count)")
        for row in 0..<HHKBLayout.rowCount {
            let keys = HHKBLayout.keys.filter { $0.row == row }.sorted { $0.x < $1.x }
            var ok = true
            for (a, b) in zip(keys, keys.dropFirst()) where a.x + a.width > b.x + 0.0001 {
                ok = false
            }
            let right = keys.map { $0.x + $0.width }.max() ?? 0
            check("第 \(row + 1) 行不重叠且不超过 15u", ok && right <= 15.0001, String(format: "%.2fu", right))
        }

        // Keymap
        let mac = KeymapResolver.resolve(dip: DIPSwitches(), overrides: [:], remaps: [])
        check("Mac 模式：◇ = ⌘", mac.base["lcmd"] == KeyID("left_command"))
        check("Mac 模式：Alt = ⌥", mac.base["lalt"] == KeyID("left_option"))
        check("Mac 模式：Delete = 退格", mac.base["delete"] == KeyID("delete_or_backspace"))
        check("Fn + [ = ↑", mac.fn["lbracket"] == KeyID("up_arrow"))
        check("← 位于 Fn + ;", mac.locate("left_arrow") == KeyLocation(physical: "semicolon", viaFn: true))
        check("F13 = Fn + I（PrtSc）", mac.locate("f13") == KeyLocation(physical: "i", viaFn: true))
        check("Help = Fn + \\（Ins）", mac.locate("help") == KeyLocation(physical: "backslash", viaFn: true))
        check("⌘ 键是左右两个 ◇", Set(mac.modifierKeys(for: .command)) == Set(["lcmd", "rcmd"]))

        var swapped = DIPSwitches()
        swapped.sw5 = true
        let swappedMap = KeymapResolver.resolve(dip: swapped, overrides: [:], remaps: [])
        check("SW5：Alt ⇄ ◇", swappedMap.base["lalt"] == KeyID("left_command"))

        var leftFn = DIPSwitches()
        leftFn.sw4 = true
        let leftFnMap = KeymapResolver.resolve(dip: leftFn, overrides: [:], remaps: [])
        check("SW4：左 ◇ 变成 Fn", Set(leftFnMap.fnKeys) == Set(["fn", "lcmd"]))

        var hhk = DIPSwitches()
        hhk.sw2 = false
        let hhkMap = KeymapResolver.resolve(dip: hhk, overrides: [:], remaps: [])
        check("HHK 模式：Delete = 向前删除", hhkMap.base["delete"] == KeyID("delete_forward"))

        let remapped = KeymapResolver.resolve(dip: DIPSwitches(), overrides: [:],
                                              remaps: [SimpleRemap(from: "left_option", to: "left_control")])
        check("简单映射作用到键位图", remapped.base["lalt"] == KeyID("left_control"))

        // Keyboard face (what the cheat sheet writes on the caps)
        let copy = Shortcut(id: "t.copy", title: "拷贝", path: "", key: "c", keyText: "C",
                            mods: .command, placementMods: .command, enabled: true, source: .app)
        let home = Shortcut(id: "t.home", title: "行首…", path: "", key: "left_arrow", keyText: "←",
                            mods: .command, placementMods: .command, enabled: true, source: .app)
        let face = KeyboardFaceBuilder.cheatSheet(layer: .command, shortcuts: [copy, home], keymap: mac,
                                                  hovered: home, hoveredKey: nil, printedLegends: false)
        check("⌘C 写在 C 键上", face.contents["c"]?.top == "拷贝")
        check("⌘← 写在 ; 键前沿（Fn 层）", face.contents["semicolon"]?.front == "行首")
        check("⌘ 层时 ◇ 显示为按下", face.states["lcmd"]?.pressed == true && face.states["rcmd"]?.pressed == true)
        check("悬停 ⌘← 时高亮 ◇ + Fn + ;",
              face.states["semicolon"]?.fnHighlighted == true && face.states["fn"]?.highlighted == true
                && face.states["lcmd"]?.highlighted == true)
        let blank = KeyboardFaceBuilder.cheatSheet(layer: .control, shortcuts: [copy], keymap: mac,
                                                   hovered: nil, hoveredKey: nil, printedLegends: false)
        check("无刻：其他层不显示 ⌘ 快捷键", blank.contents["c"]?.top == nil)

        // Accessibility menu modifiers
        check("AX 修饰值 0 → ⌘", Mods.fromAX(0) == .command)
        check("AX 修饰值 1 → ⇧⌘", Mods.fromAX(1) == [.shift, .command])
        check("AX 修饰值 12 → ⌃", Mods.fromAX(12) == .control)
        check("AX 修饰值 6 → ⌃⌥⌘", Mods.fromAX(6) == [.control, .option, .command])

        // Menu key decoding
        let plus = KeyResolver.resolve(char: "+", glyph: nil, vk: nil, layoutMap: [:])
        check("“+” = ⇧ + =", plus?.key == KeyID("equal_sign") && plus?.impliedShift == true)
        let left = KeyResolver.resolve(char: "\u{F702}", glyph: nil, vk: nil, layoutMap: [:])
        check("NSLeftArrowFunctionKey → ←", left?.key == KeyID("left_arrow"))
        let back = KeyResolver.resolve(char: nil, glyph: 0x17, vk: nil, layoutMap: [:])
        check("菜单字形 0x17 → ⌫", back?.key == KeyID("delete_or_backspace"))
        let f5 = KeyResolver.resolve(char: nil, glyph: 0x73, vk: nil, layoutMap: [:])
        check("菜单字形 0x73 → F5", f5?.key == KeyID("f5"))
        let letter = KeyResolver.resolve(char: "N", glyph: nil, vk: nil, layoutMap: [:])
        check("字母不隐含 ⇧", letter?.key == KeyID("n") && letter?.impliedShift == false)
        let ghost = KeyResolver.resolve(char: nil, glyph: nil, vk: 0, layoutMap: [:])
        check("无快捷键的菜单项不会被当成 A", ghost == nil)

        // Karabiner import
        do {
            let report = try KarabinerImporter.importData(Data(sampleKarabinerJSON.utf8), profileIndex: nil)
            check("Karabiner 示例：简单映射 2 条（含 HHKB 设备规则）", report.simple.count == 2, "\(report.simple.count)")
            check("Karabiner 示例：组合映射 2 条", report.combos.count == 2, "\(report.combos.count)")
            check("Karabiner 示例：单独按下 1 条", report.alones.count == 1, "\(report.alones.count)")
            check("Karabiner 示例：鼠标键被跳过", report.skipped.count == 1, report.skipped.joined(separator: "；"))
            if let ctrlH = report.combos.first(where: { $0.fromKey == KeyID("h") }) {
                check("Karabiner 示例：⌃H → ⌫", ctrlH.mandatory == [.control] && ctrlH.optionalAny)
            } else {
                check("Karabiner 示例：⌃H → ⌫", false)
            }
            let profiles = try KarabinerImporter.profiles(in: Data(sampleKarabinerJSON.utf8))
            check("Karabiner 示例：读到 1 个 profile", profiles.count == 1 && profiles[0].selected)
        } catch {
            check("Karabiner 示例可以解析", false, error.localizedDescription)
        }

        // Rule matching
        let rule = ComboRule(title: "退格", fromKey: "h", mandatory: [.control],
                             action: .keys([KeyStroke(key: "delete_or_backspace")]))
        if let compiled = CompiledCombo(rule) {
            let ctrl = ModifierState(generic: [.control], sided: [.leftControl])
            let ctrlShift = ModifierState(generic: [.control, .shift], sided: [.leftControl, .leftShift])
            check("⌃H 命中规则", compiled.matches(vk: 0x04, state: ctrl, bundleID: "com.apple.TextEdit"))
            check("⌃⇧H 不命中（没有 optional any）", !compiled.matches(vk: 0x04, state: ctrlShift, bundleID: nil))
            var anyRule = rule
            anyRule.optionalAny = true
            let stroke = KeyStroke(key: "delete_or_backspace")
            check("输出时去掉必需修饰键、保留其他修饰键",
                  RuleMatcher.outputMods(state: ctrlShift, rule: anyRule, stroke: stroke) == .shift)
        } else {
            check("组合规则可以编译", false)
        }
        var appRule = rule
        appRule.appIf = ["^com\\.apple\\.Terminal$"]
        if let compiled = CompiledCombo(appRule) {
            let ctrl = ModifierState(generic: [.control], sided: [.leftControl])
            check("应用条件：终端内命中", compiled.matches(vk: 0x04, state: ctrl, bundleID: "com.apple.Terminal"))
            check("应用条件：其他应用不命中", !compiled.matches(vk: 0x04, state: ctrl, bundleID: "com.apple.Safari"))
        }

        // Config round trip
        var config = AppConfig()
        config.comboRules = [rule]
        config.keyOverrides["lalt"] = KeyOverride(base: "left_control", fn: nil)
        if let data = try? JSONEncoder().encode(config),
           let back = try? JSONDecoder().decode(AppConfig.self, from: data) {
            check("配置可以保存并读回", back == config)
        } else {
            check("配置可以保存并读回", false)
        }
        if let legacy = try? JSONDecoder().decode(AppConfig.self, from: Data("{\"theme\":\"charcoal\"}".utf8)) {
            check("缺字段的旧配置也能读取", legacy.theme == .charcoal && legacy.dip.sw2)
        } else {
            check("缺字段的旧配置也能读取", false)
        }

        return results
    }

    static let sampleKarabinerJSON = """
    {
      "profiles": [
        {
          "name": "Default",
          "selected": true,
          "simple_modifications": [
            { "from": { "key_code": "caps_lock" }, "to": [ { "key_code": "left_control" } ] }
          ],
          "devices": [
            {
              "identifiers": { "is_keyboard": true, "vendor_id": 1278, "product_id": 33 },
              "simple_modifications": [
                { "from": { "key_code": "right_option" }, "to": [ { "key_code": "right_control" } ] }
              ]
            }
          ],
          "complex_modifications": {
            "rules": [
              {
                "description": "Control+H 退格",
                "manipulators": [
                  {
                    "type": "basic",
                    "from": { "key_code": "h", "modifiers": { "mandatory": ["control"], "optional": ["any"] } },
                    "to": [ { "key_code": "delete_or_backspace" } ]
                  }
                ]
              },
              {
                "description": "单按左 Control 为 Esc",
                "manipulators": [
                  {
                    "type": "basic",
                    "from": { "key_code": "left_control", "modifiers": { "optional": ["any"] } },
                    "to": [ { "key_code": "left_control" } ],
                    "to_if_alone": [ { "key_code": "escape" } ]
                  }
                ]
              },
              {
                "description": "Hyper+T 打开终端",
                "manipulators": [
                  {
                    "type": "basic",
                    "from": { "key_code": "t", "modifiers": { "mandatory": ["command", "option", "control", "shift"] } },
                    "to": [ { "shell_command": "open -a Terminal" } ]
                  }
                ]
              },
              {
                "description": "鼠标键",
                "manipulators": [
                  {
                    "type": "basic",
                    "from": { "key_code": "j", "modifiers": { "mandatory": ["fn"] } },
                    "to": [ { "mouse_key": { "y": 1536 } } ]
                  }
                ]
              }
            ]
          }
        }
      ]
    }
    """
}
