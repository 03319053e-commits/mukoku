import AppKit
import SwiftUI

/// The overlay: header, the blank HHKB with this layer's shortcuts written on it, layer chips, and the list.
struct CheatSheetView: View {
    @Bindable var state: AppState
    @FocusState private var searchFocused: Bool
    @Namespace private var glassSpace

    var body: some View {
        VStack(spacing: 14) {
            header
            HHKBKeyboardView(
                unit: state.overlayUnit,
                palette: KeyboardPalette.make(state.config.theme),
                face: state.cheatSheetFace,
                onHoverKey: { physical, inside in
                    state.setHoveredKey(physical, inside: inside)
                }
            )
            layerBar
            ShortcutListView(state: state)
        }
        .padding(.horizontal, 26)
        .padding(.vertical, 22)
        .frame(width: state.overlaySize.width, height: state.overlaySize.height, alignment: .top)
        .onChange(of: state.pinned, initial: true) { _, isPinned in
            searchFocused = isPinned
        }
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 12) {
            appBadge
            VStack(alignment: .leading, spacing: 2) {
                Text(state.frontApp?.name ?? "Mukoku")
                    .font(.system(size: 17, weight: .semibold))
                    .lineLimit(1)
                Text(subtitle)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 12)
            Picker("范围", selection: $state.scope) {
                ForEach(SheetScope.allCases) { scope in
                    Text(scope.title).tag(scope)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 220)
            searchField
            GlassEffectContainer(spacing: 8) {
                HStack(spacing: 8) {
                    Button {
                        state.pinOrClose()
                    } label: {
                        Image(systemName: state.pinned ? "xmark" : "pin")
                            .frame(width: 18, height: 18)
                    }
                    .buttonStyle(.glass)
                    .help(state.pinned ? "关闭（Esc）" : "固定面板")
                    Button {
                        state.openSettings()
                    } label: {
                        Image(systemName: "gearshape")
                            .frame(width: 18, height: 18)
                    }
                    .buttonStyle(.glass)
                    .help("设置")
                }
            }
        }
        .frame(height: 44)
    }

    @ViewBuilder
    private var appBadge: some View {
        if let icon = state.frontApp?.icon {
            Image(nsImage: icon)
                .resizable()
                .interpolation(.high)
                .frame(width: 34, height: 34)
        } else {
            Image(systemName: "keyboard")
                .font(.system(size: 20, weight: .medium))
                .frame(width: 34, height: 34)
        }
    }

    private var subtitle: String {
        if !state.axTrusted { return "需要辅助功能权限才能读取菜单快捷键" }
        if state.loadingMenus && state.appGroups.isEmpty { return "正在读取菜单…" }
        let key = state.config.trigger.key.symbol
        if state.pinned { return "点击条目即可执行 · 悬停高亮键位 · Esc 关闭" }
        return "松开 \(key) 关闭 · 点一下面板即可固定 · 双击 \(key) 也能固定"
    }

    private var searchField: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
            TextField("搜索快捷键", text: $state.search)
                .textFieldStyle(.plain)
                .focused($searchFocused)
                .frame(width: 150)
            if !state.search.isEmpty {
                Button {
                    state.search = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .glassEffect(.regular, in: .capsule)
    }

    // MARK: Layer chips

    private var layerBar: some View {
        HStack(spacing: 10) {
            Text("修饰层")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)
            ScrollView(.horizontal, showsIndicators: false) {
                GlassEffectContainer(spacing: 6) {
                    HStack(spacing: 6) {
                        ForEach(state.availableLayers, id: \.self) { layer in
                            layerChip(layer)
                        }
                    }
                    .padding(.vertical, 3)
                    .padding(.horizontal, 2)
                }
            }
            Spacer(minLength: 8)
            hhkbHint
        }
        .frame(height: 34)
    }

    private func layerChip(_ layer: Mods) -> some View {
        let selected = layer == state.activeLayer
        let count = state.layerCount(layer)
        let glass: Glass = selected
            ? Glass.regular.tint(Color.accentColor.opacity(0.55)).interactive()
            : Glass.regular.interactive()
        return Button {
            state.selectedLayer = layer
        } label: {
            HStack(spacing: 5) {
                Text(layer.isEmpty ? "无修饰" : layer.symbols)
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                Text("\(count)")
                    .font(.system(size: 10, weight: .medium, design: .rounded))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 5)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .glassEffect(glass, in: .capsule)
        .glassEffectID(layer.rawValue, in: glassSpace)
    }

    private var hhkbHint: some View {
        HStack(spacing: 10) {
            Label("◇ = ⌘", systemImage: "command")
            Label("Alt = ⌥", systemImage: "option")
            Label("前沿小字 = 按住 Fn", systemImage: "rectangle.bottomhalf.inset.filled")
        }
        .labelStyle(.titleOnly)
        .font(.system(size: 11))
        .foregroundStyle(.secondary)
    }
}
