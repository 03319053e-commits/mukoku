import SwiftUI

struct KeymapSettingsView: View {
    @Bindable var state: AppState
    @State private var selectedKey: String? = nil

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("DIP 开关")
                        .font(.title3.weight(.semibold))
                    Text("照着 HHKB 背面的开关拨一下。Mukoku 读不到真实开关，这里只是告诉它键盘现在送出什么键。")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                DIPSwitchPanel(dip: state.config.dip) { index, on in
                    state.setDIP(index, on)
                }

                Divider()

                VStack(alignment: .leading, spacing: 6) {
                    Text("键位图")
                        .font(.title3.weight(.semibold))
                    Text("点任意键修改它送给 Mac 的按键。键帽上是普通层，前沿小字是按住 Fn 时的输出。用 HHKB 键位映射工具改过键位的话，在这里照着改。橙点表示改过。")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                HStack {
                    Spacer()
                    HHKBKeyboardView(
                        unit: 48,
                        palette: KeyboardPalette.make(state.config.theme),
                        face: KeyboardFaceBuilder.editor(keymap: state.hardwareKeymap,
                                                         overrides: state.config.keyOverrides,
                                                         selected: selectedKey),
                        selectedKey: selectedKey,
                        onTapKey: { physical in
                            selectedKey = selectedKey == physical ? nil : physical
                        }
                    )
                    Spacer()
                }

                if let id = selectedKey, let key = HHKBLayout.byID[id] {
                    KeyInspector(state: state, key: key)
                } else {
                    Text("选择一个键来编辑。")
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .center)
                }

                HStack {
                    Button("全部恢复为 DIP 默认") {
                        state.resetOverrides()
                    }
                    .disabled(state.config.keyOverrides.isEmpty)
                    Spacer()
                    Text("已修改 \(state.config.keyOverrides.count) 个键")
                        .foregroundStyle(.secondary)
                }
            }
            .padding(28)
        }
    }
}

struct KeyInspector: View {
    @Bindable var state: AppState
    let key: PhysicalKey

    var body: some View {
        let hardware = state.hardwareKeymap
        let override = state.config.keyOverrides[key.id]
        let dipBase = KeymapResolver.dipBase(key, state.config.dip)
        let dipFn = KeymapResolver.dipFn(key, state.config.dip)
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                ComboBadge(text: key.legend.isEmpty ? "Space" : key.legend)
                Text("第 \(key.row + 1) 排 · \(String(format: "%g", key.width))u")
                    .foregroundStyle(.secondary)
                if let front = key.frontLegend {
                    Text("HHKB 前沿印字：\(front)")
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }
            HStack(spacing: 18) {
                KeyPicker(title: "普通层", selection: hardware.base[key.id],
                          defaultKey: override?.base != nil ? dipBase : nil) { picked in
                    state.setBaseOverride(key.id, picked)
                }
                KeyPicker(title: "Fn 层", selection: hardware.fn[key.id],
                          defaultKey: override?.fn != nil ? (dipFn ?? KeyID.vkNone) : nil,
                          allowsNone: true) { picked in
                    state.setFnOverride(key.id, picked)
                }
                Spacer()
            }
            if key.id == "fn" || hardware.base[key.id] == .hhkbFn {
                Text("这个键是 HHKB 的 Fn：它不会发送给 Mac，只负责切到 Fn 层。")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.primary.opacity(0.05))
        )
    }
}

/// A red DIP-switch block like the one under the HHKB's cover.
struct DIPSwitchPanel: View {
    let dip: DIPSwitches
    let onToggle: (Int, Bool) -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 24) {
            VStack(spacing: 4) {
                HStack(spacing: 0) {
                    Text("ON")
                        .font(.system(size: 10, weight: .heavy, design: .rounded))
                        .foregroundStyle(Color.white.opacity(0.9))
                    Spacer()
                }
                HStack(spacing: 7) {
                    ForEach(0..<6, id: \.self) { index in
                        DIPSwitchView(number: index + 1, isOn: dip[index]) {
                            onToggle(index, !dip[index])
                        }
                    }
                }
            }
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color(hex: 0xC4322B))
                    .shadow(color: Color.black.opacity(0.25), radius: 4, y: 2)
            )

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Text("当前模式")
                        .foregroundStyle(.secondary)
                    Text(dip.mode.title)
                        .fontWeight(.semibold)
                        .foregroundStyle(dip.mode == .invalid ? Color.red : Color.primary)
                }
                ForEach(0..<6, id: \.self) { index in
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(dip[index] ? "ON" : "OFF")
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .foregroundStyle(dip[index] ? Color.accentColor : Color.secondary)
                            .frame(width: 30, alignment: .leading)
                        Text(DIPSwitches.descriptions[index])
                            .font(.callout)
                    }
                }
            }
        }
    }
}

struct DIPSwitchView: View {
    let number: Int
    let isOn: Bool
    let action: () -> Void

    var body: some View {
        VStack(spacing: 4) {
            Button(action: action) {
                ZStack(alignment: isOn ? .top : .bottom) {
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .fill(Color.black.opacity(0.35))
                        .frame(width: 20, height: 40)
                    RoundedRectangle(cornerRadius: 2, style: .continuous)
                        .fill(Color.white)
                        .frame(width: 16, height: 18)
                        .padding(2)
                }
            }
            .buttonStyle(.plain)
            .animation(.spring(duration: 0.25), value: isOn)
            Text("\(number)")
                .font(.system(size: 10, weight: .bold, design: .rounded))
                .foregroundStyle(Color.white.opacity(0.9))
        }
    }
}
