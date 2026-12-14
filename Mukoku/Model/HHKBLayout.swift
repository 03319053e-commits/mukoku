import Foundation

/// One physical key of the HHKB Professional (US / English layout).
struct PhysicalKey: Identifiable, Hashable {
    let id: String
    let row: Int
    /// Left edge, in key units (1u = 19.05 mm).
    let x: Double
    let width: Double
    /// Drawn with the darker "modifier" keycap colour on HHKB colourways.
    let isMod: Bool
    /// What a printed HHKB keycap would say on top.
    let legend: String
    /// What a printed HHKB keycap would say on its front face (the Fn layer).
    let frontLegend: String?
    /// Output for keys whose meaning does not depend on DIP switches.
    let standard: KeyID
}

enum HHKBLayout {
    static let unitsWide: Double = 15
    static let rowCount = 5

    static let keys: [PhysicalKey] = build()

    static let byID: [String: PhysicalKey] = {
        var result: [String: PhysicalKey] = [:]
        for key in keys { result[key.id] = key }
        return result
    }()

    private static func build() -> [PhysicalKey] {
        var list: [PhysicalKey] = []

        func add(_ id: String, _ row: Int, _ x: Double, _ width: Double = 1, mod: Bool = false,
                 legend: String, front: String? = nil, standard: KeyID) {
            list.append(PhysicalKey(id: id, row: row, x: x, width: width, isMod: mod,
                                    legend: legend, frontLegend: front, standard: standard))
        }

        // Row 1: Esc 1 2 3 4 5 6 7 8 9 0 - = \ `
        add("esc", 0, 0, mod: true, legend: "Esc", front: "Power", standard: "escape")
        let numberRow: [(String, String, KeyID)] = [
            ("1", "1", "1"), ("2", "2", "2"), ("3", "3", "3"), ("4", "4", "4"), ("5", "5", "5"),
            ("6", "6", "6"), ("7", "7", "7"), ("8", "8", "8"), ("9", "9", "9"), ("0", "0", "0"),
            ("minus", "-", "hyphen"), ("equal", "=", "equal_sign"),
        ]
        for (index, entry) in numberRow.enumerated() {
            add(entry.0, 0, Double(index + 1), legend: entry.1, front: "F\(index + 1)", standard: entry.2)
        }
        add("backslash", 0, 13, legend: "\\", front: "Ins", standard: "backslash")
        add("grave", 0, 14, legend: "`", front: "Del", standard: "grave_accent_and_tilde")

        // Row 2: Tab Q W E R T Y U I O P [ ] Delete
        add("tab", 1, 0, 1.5, mod: true, legend: "Tab", front: "Caps", standard: "tab")
        let row2: [(String, String, String?, KeyID)] = [
            ("q", "Q", nil, "q"), ("w", "W", nil, "w"), ("e", "E", nil, "e"), ("r", "R", nil, "r"),
            ("t", "T", nil, "t"), ("y", "Y", nil, "y"), ("u", "U", nil, "u"), ("i", "I", "PSc", "i"),
            ("o", "O", "SLk", "o"), ("p", "P", "Pus", "p"), ("lbracket", "[", "↑", "open_bracket"),
            ("rbracket", "]", nil, "close_bracket"),
        ]
        for (index, entry) in row2.enumerated() {
            add(entry.0, 1, 1.5 + Double(index), legend: entry.1, front: entry.2, standard: entry.3)
        }
        add("delete", 1, 13.5, 1.5, mod: true, legend: "Delete", front: "BS", standard: "delete_or_backspace")

        // Row 3: Control A S D F G H J K L ; ' Return
        add("control", 2, 0, 1.75, mod: true, legend: "Control", standard: "left_control")
        let row3: [(String, String, String?, KeyID)] = [
            ("a", "A", "VolDn", "a"), ("s", "S", "VolUp", "s"), ("d", "D", "Mute", "d"),
            ("f", "F", "Eject", "f"), ("g", "G", nil, "g"), ("h", "H", "*", "h"), ("j", "J", "/", "j"),
            ("k", "K", "Home", "k"), ("l", "L", "PgUp", "l"), ("semicolon", ";", "←", "semicolon"),
            ("quote", "'", "→", "quote"),
        ]
        for (index, entry) in row3.enumerated() {
            add(entry.0, 2, 1.75 + Double(index), legend: entry.1, front: entry.2, standard: entry.3)
        }
        add("return", 2, 12.75, 2.25, mod: true, legend: "Return", front: "Enter", standard: "return_or_enter")

        // Row 4: Shift Z X C V B N M , . / Shift Fn
        add("lshift", 3, 0, 2.25, mod: true, legend: "Shift", standard: "left_shift")
        let row4: [(String, String, String?, KeyID)] = [
            ("z", "Z", nil, "z"), ("x", "X", nil, "x"), ("c", "C", nil, "c"), ("v", "V", nil, "v"),
            ("b", "B", nil, "b"), ("n", "N", "+", "n"), ("m", "M", "−", "m"),
            ("comma", ",", "End", "comma"), ("period", ".", "PgDn", "period"), ("slash", "/", "↓", "slash"),
        ]
        for (index, entry) in row4.enumerated() {
            add(entry.0, 3, 2.25 + Double(index), legend: entry.1, front: entry.2, standard: entry.3)
        }
        add("rshift", 3, 12.25, 1.75, mod: true, legend: "Shift", standard: "right_shift")
        add("fn", 3, 14, mod: true, legend: "Fn", standard: .hhkbFn)

        // Row 5: (gap 1.5u) Alt ◇ Space ◇ Alt (gap 2.5u)
        add("lalt", 4, 1.5, mod: true, legend: "Alt", standard: "left_option")
        add("lcmd", 4, 2.5, 1.5, mod: true, legend: "◇", standard: "left_command")
        add("space", 4, 4, 6, legend: "", standard: "spacebar")
        add("rcmd", 4, 10, 1.5, mod: true, legend: "◇", standard: "right_command")
        add("ralt", 4, 11.5, mod: true, legend: "Alt", standard: "right_option")

        return list
    }
}
