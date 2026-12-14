#if os(macOS)
import AppKit
import ApplicationServices

/// Reads every menu-bar shortcut of an app through the Accessibility API (like CheatSheet).
final class MenuShortcutReader {
    struct Output {
        let groups: [ShortcutGroup]
        /// Menu items by shortcut id, so a click in the cheat sheet can press the real menu item.
        let elements: [String: AXUIElement]
    }

    private let attributes: [String] = [
        "AXTitle", "AXMenuItemCmdChar", "AXMenuItemCmdModifiers", "AXMenuItemCmdVirtualKey",
        "AXMenuItemCmdGlyph", "AXEnabled", "AXChildren",
    ]

    func read(pid: pid_t, appName: String, layoutMap: [String: KeyResolver.LayoutEntry]) -> Output {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 1.0)
        guard let menuBar = element(app, "AXMenuBar") else {
            return Output(groups: [], elements: [:])
        }

        var groups: [ShortcutGroup] = []
        var elements: [String: AXUIElement] = [:]
        for (index, top) in children(menuBar).enumerated() {
            var title = string(top, "AXTitle") ?? ""
            if index == 0 {
                title = "Apple"
            } else if index == 1 && title.isEmpty {
                title = appName
            }
            if title.isEmpty { continue }

            var items: [Shortcut] = []
            let prefix = "app.\(index)"
            for menu in children(top) {
                collect(menu, path: [title], prefix: prefix, items: &items, elements: &elements,
                        depth: 0, layoutMap: layoutMap)
            }
            if !items.isEmpty {
                groups.append(ShortcutGroup(id: prefix, title: title,
                                            symbol: index == 0 ? "apple.logo" : nil, items: items))
            }
        }
        return Output(groups: groups, elements: elements)
    }

    private func collect(_ menu: AXUIElement, path: [String], prefix: String, items: inout [Shortcut],
                         elements: inout [String: AXUIElement], depth: Int,
                         layoutMap: [String: KeyResolver.LayoutEntry]) {
        guard depth < 4 else { return }
        for item in children(menu) {
            var raw: CFArray?
            let error = AXUIElementCopyMultipleAttributeValues(item, attributes as CFArray,
                                                               AXCopyMultipleAttributeOptions(rawValue: 0), &raw)
            guard error == .success, let rawArray = raw else { continue }
            guard let values = (rawArray as NSArray) as? [Any], values.count == attributes.count else { continue }

            let title = (values[0] as? String) ?? ""
            if title.isEmpty { continue }
            let char = values[1] as? String
            let modifiers = (values[2] as? NSNumber)?.intValue ?? 0
            let virtualKey = (values[3] as? NSNumber)?.intValue
            let glyph = (values[4] as? NSNumber)?.intValue
            let enabled = (values[5] as? NSNumber)?.boolValue ?? true
            let submenus = (values[6] as? [AXUIElement]) ?? []

            if !submenus.isEmpty {
                for submenu in submenus {
                    collect(submenu, path: path + [title], prefix: prefix, items: &items, elements: &elements,
                            depth: depth + 1, layoutMap: layoutMap)
                }
                continue
            }

            guard let resolved = KeyResolver.resolve(char: char, glyph: glyph, vk: virtualKey, layoutMap: layoutMap) else {
                continue
            }
            let mods = Mods.fromAX(modifiers)
            var placement = mods
            if resolved.impliedShift { placement.insert(.shift) }

            let id = "\(prefix).\(items.count)"
            let pathText = (path.dropFirst() + [title]).joined(separator: " ▸ ")
            items.append(Shortcut(
                id: id,
                title: title,
                path: pathText,
                key: resolved.key,
                keyText: resolved.text,
                mods: mods,
                placementMods: placement,
                enabled: enabled,
                source: .app
            ))
            elements[id] = item
        }
    }

    // MARK: AX helpers

    private func element(_ element: AXUIElement, _ attribute: String) -> AXUIElement? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success,
              let found = value, CFGetTypeID(found) == AXUIElementGetTypeID() else {
            return nil
        }
        return (found as! AXUIElement)
    }

    private func children(_ element: AXUIElement) -> [AXUIElement] {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, "AXChildren" as CFString, &value) == .success,
              let list = value as? [AXUIElement] else {
            return []
        }
        return list
    }

    private func string(_ element: AXUIElement, _ attribute: String) -> String? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success else {
            return nil
        }
        return value as? String
    }

    static func press(_ element: AXUIElement) {
        AXUIElementPerformAction(element, "AXPress" as CFString)
    }
}
#endif
