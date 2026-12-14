import SwiftUI

struct RemapSettingsView: View {
    @Bindable var state: AppState
    @State private var showImport = false
    @State private var showAddSimple = false
    @State private var showAddCombo = false
    @State private var showAddAlone = false
    @State private var confirmClear = false

    var body: some View {
        Form {
            engineSection
            karabinerSection
            simpleSection
            comboSection
            aloneSection
        }
        .formStyle(.grouped)
        .sheet(isPresented: $showImport) {
            KarabinerImportSheet(state: state)
        }
        .sheet(isPresented: $showAddSimple) {
            SimpleRemapEditor { remap in state.addSimple(remap) }
        }
        .sheet(isPresented: $showAddCombo) {
            ComboRuleEditor { rule in state.addCombo(rule) }
        }
        .sheet(isPresented: $showAddAlone) {
            AloneRuleEditor { rule in state.addAlone(rule) }
        }
        .confirmationDialog("删除全部映射规则？", isPresented: $confirmClear) {
            Button("全部删除", role: .destructive) { state.removeAllRules() }
        }
    }

    // MARK: Sections

    private var engineSection: some View {
        Section {
            Toggle(isOn: Binding(get: { state.config.remapEnabled }, set: { state.setRemapEnabled($0) })) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("启用内置键位映射")
                    Text("简单映射用系统自带的 hidutil；组合 / 单按规则用事件监听。退出 Mukoku 时自动恢复。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            if state.config.remapEnabled {
                LabeledContent("简单映射", value: state.hidStatus.isEmpty ? "—" : state.hidStatus)
                LabeledContent("组合映射", value: state.engineStatus)
            }
            if state.karabinerRunning {
                Label("Karabiner-Elements 正在运行。两边同时改键会叠加生效，建议只开一个；只想在速查表里显示 Karabiner 的规则时，导入后保持这里关闭即可。",
                      systemImage: "exclamationmark.triangle.fill")
                    .font(.callout)
                    .foregroundStyle(Color.orange)
            }
            Picker("简单映射作用于", selection: state.binding(\.deviceScope)) {
                Text("所有键盘").tag(DeviceScope.allKeyboards)
                ForEach(state.keyboards) { keyboard in
                    Text((keyboard.isHHKB ? "⌨︎ " : "") + keyboard.displayName).tag(keyboard.scope)
                }
                if scopeIsDisconnected {
                    Text(state.config.deviceScope.title + "（未连接）").tag(state.config.deviceScope)
                }
            }
            HStack {
                Text("组合 / 单按规则对所有键盘生效。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("刷新键盘列表") { state.refreshKeyboards() }
            }
        } header: {
            Text("映射引擎")
        }
    }

    private var karabinerSection: some View {
        Section {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(state.karabinerConfigExists ? "找到 ~/.config/karabiner/karabiner.json" : "没有找到 karabiner.json")
                    Text("可导入：简单映射、修饰键+按键 → 按键 / shell 命令、单独按下修饰键（to_if_alone）、按应用生效的条件。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("从 Karabiner 导入…") { showImport = true }
            }
            if let summary = state.lastImportSummary {
                Text(summary)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        } header: {
            Text("Karabiner-Elements")
        }
    }

    private var simpleSection: some View {
        Section {
            if state.config.simpleRemaps.isEmpty {
                Text("还没有简单映射。").foregroundStyle(.secondary)
            }
            ForEach(state.config.simpleRemaps) { remap in
                HStack(spacing: 10) {
                    Toggle("", isOn: Binding(get: { remap.enabled }, set: { state.setSimpleEnabled(remap.id, $0) }))
                        .labelsHidden()
                    ComboBadge(text: remap.from.symbol)
                    Text(remap.from.name)
                    Image(systemName: "arrow.right").foregroundStyle(.secondary)
                    ComboBadge(text: remap.to.symbol)
                    Text(remap.to.name)
                    Spacer()
                    sourceLabel(remap.source)
                    deleteButton { state.removeSimple(remap.id) }
                }
            }
        } header: {
            sectionHeader("简单映射（按键 → 按键）") { showAddSimple = true }
        }
    }

    private var comboSection: some View {
        Section {
            if state.config.comboRules.isEmpty {
                Text("还没有组合映射。例如 ⌃H → ⌫、⌃[ → Esc。").foregroundStyle(.secondary)
            }
            ForEach(state.config.comboRules) { rule in
                HStack(spacing: 10) {
                    Toggle("", isOn: Binding(get: { rule.enabled }, set: { state.setComboEnabled(rule.id, $0) }))
                        .labelsHidden()
                    ComboBadge(text: rule.fromDisplay)
                    Image(systemName: "arrow.right").foregroundStyle(.secondary)
                    ComboBadge(text: rule.action.display)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(rule.title).lineLimit(1)
                        if !rule.appIf.isEmpty || !rule.appUnless.isEmpty || rule.note != nil {
                            Text(conditionText(rule))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                    Spacer()
                    sourceLabel(rule.source)
                    deleteButton { state.removeCombo(rule.id) }
                }
            }
        } header: {
            sectionHeader("组合映射") { showAddCombo = true }
        }
    }

    private var aloneSection: some View {
        Section {
            if state.config.aloneRules.isEmpty {
                Text("还没有单按规则。例如单按 Control 输出 Esc。").foregroundStyle(.secondary)
            }
            ForEach(state.config.aloneRules) { rule in
                HStack(spacing: 10) {
                    Toggle("", isOn: Binding(get: { rule.enabled }, set: { state.setAloneEnabled(rule.id, $0) }))
                        .labelsHidden()
                    Text("单按")
                    ComboBadge(text: rule.modifier.symbol)
                    Text(rule.modifier.name)
                    Image(systemName: "arrow.right").foregroundStyle(.secondary)
                    ComboBadge(text: rule.strokes.map { $0.display }.joined(separator: " "))
                    Spacer()
                    sourceLabel(rule.source)
                    deleteButton { state.removeAlone(rule.id) }
                }
            }
            HStack {
                Spacer()
                Button("删除全部规则…", role: .destructive) { confirmClear = true }
                    .disabled(state.config.simpleRemaps.isEmpty && state.config.comboRules.isEmpty
                              && state.config.aloneRules.isEmpty)
            }
        } header: {
            sectionHeader("单独按下修饰键") { showAddAlone = true }
        }
    }

    // MARK: Helpers

    /// The saved device is not plugged in right now; keep it selectable in the picker.
    private var scopeIsDisconnected: Bool {
        let scope = state.config.deviceScope
        if scope == .allKeyboards { return false }
        return !state.keyboards.contains(where: { $0.scope == scope })
    }

    private func sectionHeader(_ title: String, add: @escaping () -> Void) -> some View {
        HStack {
            Text(title)
            Spacer()
            Button(action: add) {
                Image(systemName: "plus")
            }
            .buttonStyle(.borderless)
            .help("添加")
        }
    }

    @ViewBuilder
    private func sourceLabel(_ source: String?) -> some View {
        if let source {
            Text(source)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .frame(maxWidth: 180, alignment: .trailing)
        }
    }

    private func deleteButton(_ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: "trash")
        }
        .buttonStyle(.borderless)
        .foregroundStyle(.secondary)
        .help("删除")
    }

    private func conditionText(_ rule: ComboRule) -> String {
        var parts: [String] = []
        if !rule.appIf.isEmpty { parts.append("仅在：" + rule.appIf.joined(separator: ", ")) }
        if !rule.appUnless.isEmpty { parts.append("除了：" + rule.appUnless.joined(separator: ", ")) }
        if let note = rule.note { parts.append(note) }
        return parts.joined(separator: " · ")
    }
}

// MARK: - Editors

struct SimpleRemapEditor: View {
    let onSave: (SimpleRemap) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var from: KeyID? = nil
    @State private var to: KeyID? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("新建简单映射").font(.title2.weight(.semibold))
            Text("按下「原按键」时，系统会当作按下了「改成」。在硬件层完成，所有应用都有效。")
                .foregroundStyle(.secondary)
            KeyPicker(title: "原按键", selection: from) { from = $0 }
            KeyPicker(title: "改成", selection: to) { to = $0 }
            Spacer()
            HStack {
                Spacer()
                Button("取消") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("添加") {
                    if let from, let to {
                        onSave(SimpleRemap(from: from, to: to))
                    }
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(from == nil || to == nil)
            }
        }
        .padding(24)
        .frame(width: 520, height: 300)
    }
}

struct ComboRuleEditor: View {
    let onSave: (ComboRule) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var fromKey: KeyID? = nil
    @State private var fromMods: [ModKey] = [.control]
    @State private var allowOthers = true
    @State private var useShell = false
    @State private var toKey: KeyID? = nil
    @State private var toMods: [ModKey] = []
    @State private var shell = ""
    @State private var apps = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("新建组合映射").font(.title2.weight(.semibold))
            TextField("名称（可选）", text: $title)
            GroupBox("按下") {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        ModifierToggles(mods: $fromMods)
                        Text("+")
                        KeyPicker(title: "", selection: fromKey,
                                  categories: [.letter, .number, .symbol, .editing, .navigation, .function]) { fromKey = $0 }
                    }
                    Toggle("同时按着其他修饰键时也生效（Karabiner 的 optional any）", isOn: $allowOthers)
                }
                .padding(6)
            }
            GroupBox("变成") {
                VStack(alignment: .leading, spacing: 10) {
                    Picker("", selection: $useShell) {
                        Text("按键").tag(false)
                        Text("执行 shell 命令").tag(true)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    if useShell {
                        TextField("例如：open -a Terminal", text: $shell)
                            .font(.system(.body, design: .monospaced))
                    } else {
                        HStack {
                            ModifierToggles(mods: $toMods)
                            Text("+")
                            KeyPicker(title: "", selection: toKey,
                                      categories: [.letter, .number, .symbol, .editing, .navigation, .function, .keypad, .media]) { toKey = $0 }
                        }
                    }
                }
                .padding(6)
            }
            TextField("只在这些应用里生效（Bundle ID，用逗号分隔，留空 = 所有应用）", text: $apps)
            Spacer()
            HStack {
                Spacer()
                Button("取消") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("添加") {
                    save()
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(!isValid)
            }
        }
        .padding(24)
        .frame(width: 600, height: 520)
    }

    private var isValid: Bool {
        guard fromKey != nil else { return false }
        return useShell ? !shell.trimmingCharacters(in: .whitespaces).isEmpty : toKey != nil
    }

    private func save() {
        guard let fromKey else { return }
        let action: ComboAction
        if useShell {
            action = .shell(shell.trimmingCharacters(in: .whitespaces))
        } else {
            guard let toKey else { return }
            action = .keys([KeyStroke(key: toKey, mods: toMods)])
        }
        let bundleIDs = apps.split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .map { "^" + NSRegularExpression.escapedPattern(for: $0) + "$" }
        let name = title.trimmingCharacters(in: .whitespaces)
        let rule = ComboRule(title: name.isEmpty ? "\(fromMods.symbols)\(fromKey.symbol) → \(action.display)" : name,
                             fromKey: fromKey, mandatory: fromMods, optional: [], optionalAny: allowOthers,
                             action: action, appIf: bundleIDs, appUnless: [], enabled: true, source: "手动添加")
        onSave(rule)
    }
}

struct AloneRuleEditor: View {
    let onSave: (AloneRule) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var modifier: KeyID? = "left_control"
    @State private var toKey: KeyID? = "escape"
    @State private var toMods: [ModKey] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("新建单按规则").font(.title2.weight(.semibold))
            Text("单独按下再松开这个修饰键（1 秒内、中间没按别的键）时，输出另一个按键；和其他键一起按时仍是修饰键。")
                .foregroundStyle(.secondary)
            KeyPicker(title: "修饰键", selection: modifier, categories: [.modifier]) { modifier = $0 }
            HStack {
                Text("输出").foregroundStyle(.secondary)
                ModifierToggles(mods: $toMods)
                Text("+")
                KeyPicker(title: "", selection: toKey) { toKey = $0 }
            }
            Spacer()
            HStack {
                Spacer()
                Button("取消") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("添加") {
                    if let modifier, let toKey {
                        onSave(AloneRule(modifier: modifier, strokes: [KeyStroke(key: toKey, mods: toMods)],
                                         source: "手动添加"))
                    }
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(modifier == nil || toKey == nil)
            }
        }
        .padding(24)
        .frame(width: 560, height: 340)
    }
}
