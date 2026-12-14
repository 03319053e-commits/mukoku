import Foundation

enum ShortcutSource: String, Codable, Hashable {
    case app, system, remap
}

struct Shortcut: Identifiable, Hashable {
    let id: String
    let title: String
    /// Menu path for display, e.g. "文件 ▸ 导出".
    let path: String
    /// The key to press; nil for list-only entries.
    let key: KeyID?
    /// Text shown for the key in the list ("N", "←", "+").
    let keyText: String
    /// Modifiers as written in the menu.
    let mods: Mods
    /// Modifiers actually needed on the keyboard (adds ⇧ for characters like "+" or "?").
    let placementMods: Mods
    let enabled: Bool
    let source: ShortcutSource
    var note: String? = nil
    /// Overrides the keycap label (e.g. "⌫" for a remap rule).
    var cap: String? = nil

    var combo: String { mods.symbols + keyText }

    /// Layer this shortcut lives on (side-less, without Apple fn).
    var layer: Mods { placementMods.intersection(.basic) }

    /// Compact label for a keycap.
    var capTitle: String {
        if let cap { return cap }
        var text = title
        for suffix in ["…", "...", "⋯"] where text.hasSuffix(suffix) {
            text = String(text.dropLast(suffix.count))
        }
        return text.trimmingCharacters(in: .whitespaces)
    }

    func matches(_ query: String) -> Bool {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if q.isEmpty { return true }
        if title.lowercased().contains(q) { return true }
        if path.lowercased().contains(q) { return true }
        if combo.lowercased().contains(q) { return true }
        if let note, note.lowercased().contains(q) { return true }
        return false
    }
}

struct ShortcutGroup: Identifiable, Hashable {
    let id: String
    let title: String
    /// SF Symbol name.
    let symbol: String?
    var items: [Shortcut]
}

enum SheetScope: String, Codable, CaseIterable, Identifiable {
    case all, app, system, remap

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: return "全部"
        case .app: return "应用"
        case .system: return "系统"
        case .remap: return "映射"
        }
    }
}
