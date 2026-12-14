import Foundation

struct SystemShortcutDef {
    /// ID in com.apple.symbolichotkeys, when the shortcut is configurable in System Settings.
    let symbolicID: Int?
    let group: String
    let title: String
    let key: KeyID
    let mods: Mods
    let enabledByDefault: Bool

    init(_ group: String, _ title: String, _ key: KeyID, _ mods: Mods, id: Int? = nil, on: Bool = true) {
        self.symbolicID = id
        self.group = group
        self.title = title
        self.key = key
        self.mods = mods
        self.enabledByDefault = on
    }
}

struct SymbolicOverride: Equatable {
    let enabled: Bool
    let key: KeyID?
    let mods: Mods
}

enum SystemShortcutCatalog {
    static let groupSymbols: [String: String] = [
        "窗口与应用": "macwindow.on.rectangle",
        "聚焦与搜索": "magnifyingglass",
        "截屏与录屏": "camera.viewfinder",
        "调度中心与桌面": "rectangle.3.group",
        "输入法": "globe",
        "键盘导航": "keyboard",
        "辅助功能": "accessibility",
        "文本编辑（Emacs 风格）": "character.cursor.ibeam",
    ]

    static let defs: [SystemShortcutDef] = {
        let cmd: Mods = .command
        let ctrl: Mods = .control
        var list: [SystemShortcutDef] = []
        var g = "窗口与应用"
        list += [
            SystemShortcutDef(g, "切换应用", "tab", cmd),
            SystemShortcutDef(g, "反向切换应用", "tab", [.shift, .command]),
            SystemShortcutDef(g, "切换同一应用的窗口", "grave_accent_and_tilde", cmd, id: 27),
            SystemShortcutDef(g, "隐藏当前应用", "h", cmd),
            SystemShortcutDef(g, "隐藏其他应用", "h", [.option, .command]),
            SystemShortcutDef(g, "最小化窗口", "m", cmd),
            SystemShortcutDef(g, "关闭窗口", "w", cmd),
            SystemShortcutDef(g, "退出应用", "q", cmd),
            SystemShortcutDef(g, "打开应用设置", "comma", cmd),
            SystemShortcutDef(g, "进入 / 退出全屏", "f", [.control, .command]),
            SystemShortcutDef(g, "强制退出", "escape", [.option, .command]),
            SystemShortcutDef(g, "锁定屏幕", "q", [.control, .command]),
            SystemShortcutDef(g, "退出登录", "q", [.shift, .command]),
            SystemShortcutDef(g, "表情与符号", "spacebar", [.control, .command]),
            SystemShortcutDef(g, "显示 / 隐藏程序坞", "d", [.option, .command], id: 52),
        ]
        g = "聚焦与搜索"
        list += [
            SystemShortcutDef(g, "聚焦搜索 Spotlight", "spacebar", cmd, id: 64),
            SystemShortcutDef(g, "访达搜索窗口", "spacebar", [.option, .command], id: 65),
        ]
        g = "截屏与录屏"
        list += [
            SystemShortcutDef(g, "截取整个屏幕", "3", [.shift, .command], id: 28),
            SystemShortcutDef(g, "截取整个屏幕到剪贴板", "3", [.control, .shift, .command], id: 29),
            SystemShortcutDef(g, "截取所选区域", "4", [.shift, .command], id: 30),
            SystemShortcutDef(g, "截取所选区域到剪贴板", "4", [.control, .shift, .command], id: 31),
            SystemShortcutDef(g, "截屏与录屏选项", "5", [.shift, .command], id: 184),
        ]
        g = "调度中心与桌面"
        list += [
            SystemShortcutDef(g, "调度中心", "up_arrow", ctrl, id: 32),
            SystemShortcutDef(g, "应用程序窗口", "down_arrow", ctrl, id: 33),
            SystemShortcutDef(g, "向左切换桌面", "left_arrow", ctrl, id: 79),
            SystemShortcutDef(g, "向右切换桌面", "right_arrow", ctrl, id: 81),
            SystemShortcutDef(g, "显示桌面", "f11", [], id: 36),
        ]
        for n in 1...9 {
            list.append(SystemShortcutDef(g, "切换到桌面 \(n)", KeyID("\(n)"), ctrl, id: 117 + n, on: false))
        }
        g = "输入法"
        list += [
            SystemShortcutDef(g, "上一个输入法", "spacebar", ctrl, id: 60),
            SystemShortcutDef(g, "输入法菜单中的下一个", "spacebar", [.control, .option], id: 61),
        ]
        g = "键盘导航"
        list += [
            SystemShortcutDef(g, "打开 / 关闭键盘导航", "f1", ctrl, id: 12),
            SystemShortcutDef(g, "将焦点移到菜单栏", "f2", ctrl, id: 7),
            SystemShortcutDef(g, "将焦点移到程序坞", "f3", ctrl, id: 8),
            SystemShortcutDef(g, "将焦点移到当前或下一个窗口", "f4", ctrl, id: 9),
            SystemShortcutDef(g, "将焦点移到窗口工具栏", "f5", ctrl, id: 10),
            SystemShortcutDef(g, "将焦点移到浮动窗口", "f6", ctrl, id: 11),
            SystemShortcutDef(g, "切换 Tab 键的聚焦方式", "f7", ctrl, id: 13),
            SystemShortcutDef(g, "将焦点移到状态菜单", "f8", ctrl, id: 57),
        ]
        g = "辅助功能"
        list += [
            SystemShortcutDef(g, "缩放开关", "8", [.option, .command], id: 15, on: false),
            SystemShortcutDef(g, "放大", "equal_sign", [.option, .command], id: 17, on: false),
            SystemShortcutDef(g, "缩小", "hyphen", [.option, .command], id: 19, on: false),
            SystemShortcutDef(g, "反转颜色", "8", [.control, .option, .command], id: 21, on: false),
            SystemShortcutDef(g, "旁白 VoiceOver", "f5", cmd, id: 59),
            SystemShortcutDef(g, "辅助功能快捷键面板", "f5", [.option, .command], id: 162),
        ]
        return list
    }()

    /// Cocoa text-system bindings — what makes an HHKB's Control key shine.
    static let emacs: [SystemShortcutDef] = {
        let g = "文本编辑（Emacs 风格）"
        let ctrl: Mods = .control
        return [
            SystemShortcutDef(g, "移到行首", "a", ctrl),
            SystemShortcutDef(g, "移到行尾", "e", ctrl),
            SystemShortcutDef(g, "前进一个字符", "f", ctrl),
            SystemShortcutDef(g, "后退一个字符", "b", ctrl),
            SystemShortcutDef(g, "下一行", "n", ctrl),
            SystemShortcutDef(g, "上一行", "p", ctrl),
            SystemShortcutDef(g, "删除右侧字符", "d", ctrl),
            SystemShortcutDef(g, "删除左侧字符", "h", ctrl),
            SystemShortcutDef(g, "删除到行尾（剪切）", "k", ctrl),
            SystemShortcutDef(g, "粘贴 ⌃K 删除的内容", "y", ctrl),
            SystemShortcutDef(g, "交换前后字符", "t", ctrl),
            SystemShortcutDef(g, "在光标后插入新行", "o", ctrl),
            SystemShortcutDef(g, "向下翻页", "v", ctrl),
            SystemShortcutDef(g, "使光标行居中", "l", ctrl),
            SystemShortcutDef(g, "按单词左移", "left_arrow", .option),
            SystemShortcutDef(g, "按单词右移", "right_arrow", .option),
            SystemShortcutDef(g, "移到行首", "left_arrow", .command),
            SystemShortcutDef(g, "移到行尾", "right_arrow", .command),
            SystemShortcutDef(g, "移到文稿开头", "up_arrow", .command),
            SystemShortcutDef(g, "移到文稿末尾", "down_arrow", .command),
            SystemShortcutDef(g, "删除左侧单词", "delete_or_backspace", .option),
            SystemShortcutDef(g, "删除到行首", "delete_or_backspace", .command),
        ]
    }()

    static func groups(includeSystem: Bool, includeEmacs: Bool, overrides: [Int: SymbolicOverride]) -> [ShortcutGroup] {
        var order: [String] = []
        var buckets: [String: [Shortcut]] = [:]
        var source: [SystemShortcutDef] = []
        if includeSystem { source += defs }
        if includeEmacs { source += emacs }

        for (index, def) in source.enumerated() {
            var key = def.key
            var mods = def.mods
            var enabled = def.enabledByDefault
            if let id = def.symbolicID, let custom = overrides[id] {
                enabled = custom.enabled
                if let customKey = custom.key {
                    key = customKey
                    mods = custom.mods
                }
            }
            guard enabled else { continue }
            let item = Shortcut(
                id: "sys.\(index)",
                title: def.title,
                path: def.group,
                key: key,
                keyText: key.symbol,
                mods: mods,
                placementMods: mods,
                enabled: true,
                source: .system
            )
            if buckets[def.group] == nil {
                order.append(def.group)
                buckets[def.group] = []
            }
            buckets[def.group]?.append(item)
        }
        return order.map { name in
            ShortcutGroup(id: "sys.\(name)", title: name, symbol: groupSymbols[name], items: buckets[name] ?? [])
        }
    }

    /// Parse the `AppleSymbolicHotKeys` dictionary from com.apple.symbolichotkeys.
    static func parseOverrides(_ dict: [String: Any]) -> [Int: SymbolicOverride] {
        var result: [Int: SymbolicOverride] = [:]
        for (rawID, rawEntry) in dict {
            guard let id = Int(rawID), let entry = rawEntry as? [String: Any] else { continue }
            let enabled: Bool
            if let flag = entry["enabled"] as? Bool {
                enabled = flag
            } else if let number = entry["enabled"] as? Int {
                enabled = number != 0
            } else {
                enabled = true
            }
            var key: KeyID? = nil
            var mods = Mods()
            if let value = entry["value"] as? [String: Any],
               let parameters = value["parameters"] as? [Int], parameters.count >= 3 {
                let vk = parameters[1]
                if vk != 65535, let info = KeyCatalog.byVK[vk] {
                    key = info.id
                }
                mods = Mods.fromCocoa(UInt(truncatingIfNeeded: parameters[2])).intersection(.basic)
            }
            result[id] = SymbolicOverride(enabled: enabled, key: key, mods: mods)
        }
        return result
    }

    #if os(macOS)
    static func loadOverrides() -> [Int: SymbolicOverride] {
        let value = CFPreferencesCopyAppValue("AppleSymbolicHotKeys" as CFString, "com.apple.symbolichotkeys" as CFString)
        guard let dict = value as? [String: Any] else { return [:] }
        return parseOverrides(dict)
    }
    #endif
}
