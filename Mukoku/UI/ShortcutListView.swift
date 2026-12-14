import SwiftUI

/// Every shortcut of the current scope, in balanced columns (like CheatSheet).
struct ShortcutListView: View {
    @Bindable var state: AppState

    var body: some View {
        let groups = state.visibleGroups
        let keymap = state.resolvedKeymap
        let related = state.relatedShortcutIDs
        let hoveredID = state.hoveredShortcutID
        GeometryReader { proxy in
            let columns = max(1, Int(proxy.size.width / 250))
            let split = ShortcutListView.distribute(groups, into: columns)
            ScrollView(.vertical) {
                if groups.isEmpty {
                    emptyState
                        .frame(maxWidth: .infinity, minHeight: max(80, proxy.size.height - 20))
                } else {
                    HStack(alignment: .top, spacing: 22) {
                        ForEach(0..<split.count, id: \.self) { index in
                            VStack(alignment: .leading, spacing: 16) {
                                ForEach(split[index]) { group in
                                    ShortcutGroupView(
                                        group: group,
                                        keymap: keymap,
                                        hoveredID: hoveredID,
                                        related: related,
                                        onHover: { item, inside in
                                            state.setHoveredShortcut(item, inside: inside)
                                        },
                                        onActivate: { item in
                                            state.perform(item)
                                        }
                                    )
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .topLeading)
                        }
                    }
                    .padding(.bottom, 10)
                }
            }
            .scrollIndicators(.never)
        }
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            Image(systemName: state.axTrusted ? "menubar.rectangle" : "lock.shield")
                .font(.system(size: 26, weight: .light))
                .foregroundStyle(.secondary)
            Text(emptyMessage)
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
    }

    private var emptyMessage: String {
        if !state.axTrusted {
            return "在「系统设置 › 隐私与安全性 › 辅助功能」里允许 Mukoku，\n就能读取每个应用的菜单快捷键。"
        }
        if !state.search.isEmpty { return "没有匹配「\(state.search)」的快捷键" }
        if state.loadingMenus { return "正在读取菜单…" }
        return "这个范围里没有快捷键"
    }

    static func distribute(_ groups: [ShortcutGroup], into columns: Int) -> [[ShortcutGroup]] {
        var result = Array(repeating: [ShortcutGroup](), count: columns)
        var heights = Array(repeating: 0, count: columns)
        for group in groups {
            var target = 0
            for index in heights.indices where heights[index] < heights[target] {
                target = index
            }
            result[target].append(group)
            heights[target] += group.items.count + 2
        }
        return result.filter { !$0.isEmpty }
    }
}

struct ShortcutGroupView: View {
    let group: ShortcutGroup
    let keymap: ResolvedKeymap
    let hoveredID: String?
    let related: Set<String>
    let onHover: (Shortcut, Bool) -> Void
    let onActivate: (Shortcut) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            HStack(spacing: 5) {
                if let symbol = group.symbol {
                    Image(systemName: symbol)
                        .font(.system(size: 10, weight: .semibold))
                }
                Text(group.title)
                    .font(.system(size: 11, weight: .bold))
                    .textCase(.uppercase)
            }
            .foregroundStyle(.secondary)
            .padding(.horizontal, 8)
            .padding(.bottom, 3)

            ForEach(group.items) { item in
                ShortcutRow(
                    item: item,
                    location: item.key.flatMap { keymap.locate($0) },
                    isHovered: hoveredID == item.id,
                    isRelated: related.contains(item.id)
                )
                .onHover { inside in
                    onHover(item, inside)
                }
                .onTapGesture {
                    onActivate(item)
                }
            }
        }
    }
}

struct ShortcutRow: View {
    let item: Shortcut
    let location: KeyLocation?
    let isHovered: Bool
    let isRelated: Bool

    var body: some View {
        HStack(spacing: 8) {
            Text(item.title)
                .font(.system(size: 12.5))
                .foregroundStyle(item.enabled ? Color.primary : Color.secondary)
                .lineLimit(1)
                .truncationMode(.tail)
            Spacer(minLength: 8)
            if location?.viaFn == true {
                Text("Fn")
                    .font(.system(size: 9, weight: .bold, design: .rounded))
                    .padding(.horizontal, 4)
                    .padding(.vertical, 1)
                    .background(Capsule().fill(Color.accentColor.opacity(0.2)))
                    .foregroundStyle(Color.accentColor)
                    .help("在 HHKB 上需要按住 Fn")
            } else if location == nil && item.key != nil {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 10))
                    .foregroundStyle(Color.orange)
                    .help("当前 HHKB 键位里找不到这个键")
            }
            Text(item.combo)
                .font(.system(size: 12.5, weight: .medium, design: .rounded))
                .foregroundStyle(Color.secondary)
                .lineLimit(1)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 3.5)
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(Color.accentColor.opacity(isHovered ? 0.24 : (isRelated ? 0.13 : 0)))
        )
        .contentShape(Rectangle())
        .opacity(item.enabled ? 1 : 0.55)
        .help(item.path)
    }
}
