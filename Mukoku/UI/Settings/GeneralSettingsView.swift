import SwiftUI

struct GeneralSettingsView: View {
    @Bindable var state: AppState

    var body: some View {
        Form {
            Section {
                HStack(spacing: 12) {
                    Image(systemName: state.axTrusted ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                        .font(.system(size: 22))
                        .foregroundStyle(state.axTrusted ? Color.green : Color.orange)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("辅助功能权限")
                            .font(.headline)
                        Text(state.axTrusted
                             ? "已授权：可以读取菜单快捷键、监听触发键，并运行组合映射。"
                             : "未授权：请在「系统设置 › 隐私与安全性 › 辅助功能」中打开 Mukoku。")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    if !state.axTrusted {
                        Button("请求权限") { state.requestAccessibility() }
                        Button("打开系统设置") { state.openAccessibilitySettings() }
                    }
                }
                .padding(.vertical, 4)
            } header: {
                Text("权限")
            } footer: {
                Text("自己编译的版本每次重新签名后，macOS 可能要求重新授权；在 Xcode 里选择你的开发者团队签名可以避免。")
            }

            Section("呼出速查表") {
                Picker("触发键", selection: state.binding(\.trigger.key)) {
                    ForEach(TriggerKey.allCases) { key in
                        Text(key.title).tag(key)
                    }
                }
                Toggle("按住触发键显示（松开即关闭）", isOn: state.binding(\.trigger.holdEnabled))
                HStack {
                    Text("按住多久后显示")
                    Slider(value: state.binding(\.trigger.holdDelay), in: 0.3...1.5, step: 0.1)
                    Text(String(format: "%.1f 秒", state.config.trigger.holdDelay))
                        .monospacedDigit()
                        .frame(width: 52, alignment: .trailing)
                }
                .disabled(!state.config.trigger.holdEnabled)
                Toggle("双击触发键：固定显示（可搜索、点击执行）", isOn: state.binding(\.trigger.doubleTapEnabled))
                Button("现在显示速查表") {
                    state.showOverlay(pinned: true)
                }
            }

            Section("键盘外观") {
                Picker("配色", selection: state.binding(\.theme)) {
                    ForEach(KeyboardThemeID.allCases) { theme in
                        Text(theme.title).tag(theme)
                    }
                }
                .pickerStyle(.segmented)
                Picker("键帽", selection: state.binding(\.legends)) {
                    ForEach(LegendMode.allCases) { mode in
                        Text(mode.title).tag(mode)
                    }
                }
                HStack {
                    Spacer()
                    HHKBKeyboardView(
                        unit: 30,
                        palette: KeyboardPalette.make(state.config.theme),
                        face: KeyboardFaceBuilder.cheatSheet(
                            layer: .command,
                            shortcuts: previewShortcuts,
                            keymap: state.resolvedKeymap,
                            hovered: nil,
                            hoveredKey: nil,
                            printedLegends: state.config.legends == .printed
                        )
                    )
                    .padding(.vertical, 10)
                    Spacer()
                }
            }

            Section("速查表内容") {
                Picker("默认范围", selection: state.binding(\.defaultScope)) {
                    ForEach(SheetScope.allCases) { scope in
                        Text(scope.title).tag(scope)
                    }
                }
                Toggle("显示 macOS 系统快捷键（会读取你在系统设置里的自定义）", isOn: state.binding(\.showSystem))
                Toggle("显示 Emacs 风格文本编辑快捷键（⌃A ⌃E ⌃K …）", isOn: state.binding(\.showEmacs))
                Toggle("显示键位映射规则", isOn: state.binding(\.showRemaps))
            }

            Section("启动") {
                Toggle("登录时自动打开 Mukoku", isOn: Binding(
                    get: { state.launchAtLogin },
                    set: { state.setLaunchAtLogin($0) }
                ))
            }
        }
        .formStyle(.grouped)
    }

    /// A few familiar ⌘ shortcuts for the appearance preview.
    private var previewShortcuts: [Shortcut] {
        let samples: [(String, KeyID)] = [("拷贝", "c"), ("粘贴", "v"), ("剪切", "x"), ("撤销", "z"),
                                          ("全选", "a"), ("保存", "s"), ("查找", "f"), ("新建", "n"),
                                          ("关闭", "w"), ("退出", "q"), ("行首", "left_arrow")]
        return samples.enumerated().map { index, sample in
            Shortcut(id: "preview.\(index)", title: sample.0, path: "", key: sample.1, keyText: sample.1.symbol,
                     mods: .command, placementMods: .command, enabled: true, source: .system)
        }
    }
}
