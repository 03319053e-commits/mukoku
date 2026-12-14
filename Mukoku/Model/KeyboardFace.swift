import Foundation

/// What is written on one keycap.
struct KeycapContent: Equatable {
    /// Main text on the key top (an action, or a faint printed legend).
    var top: String? = nil
    /// Small text on the front edge — the Fn layer, like HHKB's front-printed legends.
    var front: String? = nil
    var topIsLegend = false
    var frontIsLegend = false
    /// More actions share this key in this layer.
    var extra = 0
}

/// How one keycap is drawn.
struct KeycapState: Equatable {
    /// Part of the shortcut under the mouse.
    var highlighted = false
    /// A modifier of the layer being shown.
    var pressed = false
    /// The Fn-layer action of this key is the one being pointed at.
    var fnHighlighted = false
    /// Editor: this key differs from the DIP-switch default.
    var overridden = false
}

struct KeyboardFace: Equatable {
    var contents: [String: KeycapContent] = [:]
    var states: [String: KeycapState] = [:]
}

enum KeyboardFaceBuilder {
    private static let singleMods: [Mods] = [.control, .option, .shift, .command]

    /// The cheat-sheet face: every shortcut of `layer` written on the key you press for it.
    static func cheatSheet(layer: Mods, shortcuts: [Shortcut], keymap: ResolvedKeymap,
                           hovered: Shortcut?, hoveredKey: String?, printedLegends: Bool) -> KeyboardFace {
        var face = KeyboardFace()

        for shortcut in shortcuts where shortcut.layer == layer {
            guard let key = shortcut.key, let location = keymap.locate(key) else { continue }
            var content = face.contents[location.physical] ?? KeycapContent()
            if location.viaFn {
                if content.front == nil { content.front = shortcut.capTitle } else { content.extra += 1 }
            } else {
                if content.top == nil { content.top = shortcut.capTitle } else { content.extra += 1 }
            }
            face.contents[location.physical] = content
        }

        for single in singleMods where layer.contains(single) {
            for physical in keymap.modifierKeys(for: single) {
                face.states[physical, default: KeycapState()].pressed = true
                if face.contents[physical]?.top == nil {
                    face.contents[physical, default: KeycapContent()].top = single.symbols
                }
            }
        }

        if printedLegends {
            for key in HHKBLayout.keys {
                var content = face.contents[key.id] ?? KeycapContent()
                if content.top == nil && !key.legend.isEmpty {
                    content.top = key.legend
                    content.topIsLegend = true
                }
                if content.front == nil, let front = key.frontLegend {
                    content.front = front
                    content.frontIsLegend = true
                }
                face.contents[key.id] = content
            }
        }

        if let hovered, let key = hovered.key, let location = keymap.locate(key) {
            if location.viaFn {
                face.states[location.physical, default: KeycapState()].fnHighlighted = true
                face.states[location.physical, default: KeycapState()].highlighted = true
                for fnKey in keymap.fnKeys {
                    face.states[fnKey, default: KeycapState()].highlighted = true
                }
            } else {
                face.states[location.physical, default: KeycapState()].highlighted = true
            }
            for single in singleMods where hovered.layer.contains(single) {
                if let physical = keymap.modifierKeys(for: single).first {
                    face.states[physical, default: KeycapState()].highlighted = true
                }
            }
        }
        if let hoveredKey {
            face.states[hoveredKey, default: KeycapState()].highlighted = true
        }
        return face
    }

    /// The keymap editor face: what each key sends, Fn layer on the front edge.
    static func editor(keymap: ResolvedKeymap, overrides: [String: KeyOverride], selected: String?) -> KeyboardFace {
        var face = KeyboardFace()
        for key in HHKBLayout.keys {
            var content = KeycapContent()
            if let base = keymap.base[key.id] {
                content.top = base == KeyID("spacebar") ? "Space" : base.symbol
            }
            if let fn = keymap.fn[key.id] {
                content.front = fn.symbol
            }
            face.contents[key.id] = content
            var state = KeycapState()
            state.overridden = !(overrides[key.id]?.isEmpty ?? true)
            state.highlighted = selected == key.id
            face.states[key.id] = state
        }
        return face
    }

    /// Ids of shortcuts in `layer` that live on `physical`.
    static func shortcutIDs(on physical: String, layer: Mods, shortcuts: [Shortcut], keymap: ResolvedKeymap) -> Set<String> {
        var ids = Set<String>()
        for shortcut in shortcuts where shortcut.layer == layer {
            if let key = shortcut.key, let location = keymap.locate(key), location.physical == physical {
                ids.insert(shortcut.id)
            }
        }
        return ids
    }
}
