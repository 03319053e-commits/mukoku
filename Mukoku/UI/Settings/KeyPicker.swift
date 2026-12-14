import SwiftUI

/// A menu of every key Mukoku knows, grouped by category.
struct KeyPicker: View {
    let title: String
    let selection: KeyID?
    var defaultKey: KeyID? = nil
    var categories: [KeyCategory] = KeyCatalog.pickerCategories
    var allowsNone = false
    let onSelect: (KeyID?) -> Void

    var body: some View {
        Menu {
            if let defaultKey {
                Button("恢复默认（\(defaultKey.symbol) \(defaultKey.name)）") {
                    onSelect(nil)
                }
                Divider()
            }
            if allowsNone {
                Button("无（这一层不输出）") {
                    onSelect(KeyID.vkNone)
                }
                Divider()
            }
            ForEach(categories, id: \.self) { category in
                Menu(category.title) {
                    ForEach(KeyCatalog.keys(in: category), id: \.id) { info in
                        Button("\(info.symbol)   \(info.name)") {
                            onSelect(info.id)
                        }
                    }
                }
            }
        } label: {
            HStack(spacing: 6) {
                if !title.isEmpty {
                    Text(title)
                        .foregroundStyle(.secondary)
                }
                if let selection {
                    ComboBadge(text: selection.symbol)
                    Text(selection.name)
                } else {
                    Text("未设置")
                        .foregroundStyle(.secondary)
                }
            }
        }
        .fixedSize()
    }
}

/// Toggles for ⌃ ⌥ ⇧ ⌘.
struct ModifierToggles: View {
    @Binding var mods: [ModKey]

    var body: some View {
        HStack(spacing: 6) {
            ForEach(ModKey.simpleChoices, id: \.self) { mod in
                let isOn = mods.contains(mod)
                Button {
                    if isOn {
                        mods.removeAll { $0 == mod }
                    } else {
                        mods.append(mod)
                    }
                } label: {
                    Text(mod.symbol)
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                        .frame(width: 30, height: 24)
                }
                .buttonStyle(.bordered)
                .tint(isOn ? Color.accentColor : Color.gray)
            }
        }
    }
}
