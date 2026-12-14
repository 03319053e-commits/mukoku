import SwiftUI

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: opacity)
    }
}

/// HHKB colourways. 白 / 墨 / 雪 follow PFU's names; 液态玻璃 draws every keycap as Liquid Glass.
struct KeyboardPalette {
    let caseTop: Color
    let caseBottom: Color
    let caseEdge: Color
    let alphaTop: Color
    let alphaSide: Color
    let modTop: Color
    let modSide: Color
    let ink: Color
    let legendInk: Color
    let frontInk: Color
    let isGlass: Bool
    let isDark: Bool

    static func make(_ theme: KeyboardThemeID) -> KeyboardPalette {
        switch theme {
        case .white:
            return KeyboardPalette(
                caseTop: Color(hex: 0xDEDDD8), caseBottom: Color(hex: 0xC9C8C2), caseEdge: Color(hex: 0xB4B3AD),
                alphaTop: Color(hex: 0xF3F2EE), alphaSide: Color(hex: 0xD9D8D2),
                modTop: Color(hex: 0xBDBEB9), modSide: Color(hex: 0xA2A39E),
                ink: Color(hex: 0x2A2A2A), legendInk: Color(hex: 0x2A2A2A, opacity: 0.30),
                frontInk: Color(hex: 0x5E5E5E), isGlass: false, isDark: false)
        case .charcoal:
            return KeyboardPalette(
                caseTop: Color(hex: 0x3C3D40), caseBottom: Color(hex: 0x2A2B2E), caseEdge: Color(hex: 0x1D1E20),
                alphaTop: Color(hex: 0x56585C), alphaSide: Color(hex: 0x404145),
                modTop: Color(hex: 0x45474B), modSide: Color(hex: 0x323337),
                ink: Color(hex: 0xEDEDED), legendInk: Color(hex: 0xEDEDED, opacity: 0.28),
                frontInk: Color(hex: 0xB4B4B4), isGlass: false, isDark: true)
        case .snow:
            return KeyboardPalette(
                caseTop: Color(hex: 0xF7F7F5), caseBottom: Color(hex: 0xE7E7E3), caseEdge: Color(hex: 0xD6D6D1),
                alphaTop: Color(hex: 0xFFFFFF), alphaSide: Color(hex: 0xE8E8E4),
                modTop: Color(hex: 0xF6F6F4), modSide: Color(hex: 0xDEDEDA),
                ink: Color(hex: 0x3A3A3A), legendInk: Color(hex: 0x3A3A3A, opacity: 0.25),
                frontInk: Color(hex: 0x6A6A6A), isGlass: false, isDark: false)
        case .glass:
            return KeyboardPalette(
                caseTop: Color.clear, caseBottom: Color.clear, caseEdge: Color.white.opacity(0.35),
                alphaTop: Color.clear, alphaSide: Color.clear, modTop: Color.clear, modSide: Color.clear,
                ink: Color.primary, legendInk: Color.primary.opacity(0.3),
                frontInk: Color.secondary, isGlass: true, isDark: false)
        }
    }
}

/// A blank (無刻印) HHKB keycap with optional text.
struct KeycapView: View {
    let key: PhysicalKey
    let unit: CGFloat
    let size: CGSize
    let palette: KeyboardPalette
    let content: KeycapContent
    let state: KeycapState
    let isSelected: Bool

    private var radius: CGFloat { unit * 0.11 }
    private var insetTop: CGFloat { unit * 0.05 }
    private var insetSide: CGFloat { unit * 0.1 }
    private var insetBottom: CGFloat { unit * 0.17 }
    private var faceWidth: CGFloat { max(4, size.width - insetSide * 2) }
    private var faceHeight: CGFloat { max(4, size.height - insetTop - insetBottom) }

    var body: some View {
        ZStack(alignment: .top) {
            if palette.isGlass {
                glassCap
            } else {
                solidCap
            }
            if state.pressed {
                RoundedRectangle(cornerRadius: radius * 0.8, style: .continuous)
                    .fill(Color.accentColor.opacity(0.32))
                    .frame(width: faceWidth, height: faceHeight)
                    .padding(.top, insetTop)
            }
            labels
            if content.extra > 0 {
                Text("+\(content.extra)")
                    .font(.system(size: max(7, unit * 0.11), weight: .bold, design: .rounded))
                    .foregroundStyle(palette.frontInk)
                    .frame(width: size.width - unit * 0.1, alignment: .trailing)
                    .padding(.top, unit * 0.05)
            }
            if state.overridden {
                Circle()
                    .fill(Color.orange)
                    .frame(width: unit * 0.09, height: unit * 0.09)
                    .frame(width: size.width - unit * 0.12, alignment: .leading)
                    .padding(.top, unit * 0.08)
            }
        }
        .frame(width: size.width, height: size.height, alignment: .top)
        .overlay {
            if state.highlighted || isSelected {
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(Color.accentColor, lineWidth: max(1.5, unit * 0.04))
                    .shadow(color: Color.accentColor.opacity(0.75), radius: unit * 0.12)
            }
        }
        .offset(y: state.pressed ? unit * 0.015 : 0)
    }

    private var solidCap: some View {
        let top = key.isMod ? palette.modTop : palette.alphaTop
        let side = key.isMod ? palette.modSide : palette.alphaSide
        return ZStack(alignment: .top) {
            // Skirt
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(LinearGradient(colors: [side.opacity(0.96), side], startPoint: .top, endPoint: .bottom))
                .shadow(color: Color.black.opacity(palette.isDark ? 0.55 : 0.24),
                        radius: state.pressed ? unit * 0.01 : unit * 0.035,
                        x: 0, y: state.pressed ? unit * 0.01 : unit * 0.04)
            // Cylindrical Topre top face, set towards the back like the real caps
            RoundedRectangle(cornerRadius: radius * 0.8, style: .continuous)
                .fill(top)
                .overlay(
                    RoundedRectangle(cornerRadius: radius * 0.8, style: .continuous)
                        .fill(LinearGradient(colors: [Color.white.opacity(palette.isDark ? 0.07 : 0.25),
                                                      Color.white.opacity(0),
                                                      Color.black.opacity(palette.isDark ? 0.12 : 0.05)],
                                             startPoint: .top, endPoint: .bottom))
                )
                .frame(width: faceWidth, height: faceHeight)
                .padding(.top, insetTop)
        }
    }

    private var glassCap: some View {
        let glass: Glass = state.highlighted
            ? Glass.regular.tint(Color.accentColor.opacity(0.4)).interactive()
            : Glass.regular.interactive()
        return RoundedRectangle(cornerRadius: radius, style: .continuous)
            .fill(Color.white.opacity(0.001))
            .glassEffect(glass, in: .rect(cornerRadius: radius))
    }

    private var labels: some View {
        let topText = content.top ?? ""
        let isShort = topText.count <= 2
        let topSize = isShort ? unit * 0.27 : unit * 0.155
        let topColor = content.topIsLegend ? palette.legendInk : palette.ink
        let frontColor: Color = state.fnHighlighted
            ? Color.accentColor
            : (content.frontIsLegend ? palette.legendInk : palette.frontInk)
        return VStack(spacing: 0) {
            Text(topText)
                .font(.system(size: topSize, weight: content.topIsLegend ? .regular : .semibold, design: .rounded))
                .foregroundStyle(topColor)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.5)
                .frame(width: max(4, faceWidth - unit * 0.04), height: faceHeight)
            Text(content.front ?? "")
                .font(.system(size: unit * 0.115, weight: .medium, design: .rounded))
                .foregroundStyle(frontColor)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .frame(width: max(4, size.width - unit * 0.08), height: insetBottom)
        }
        .padding(.top, insetTop)
    }
}

/// The HHKB Professional, drawn to scale: 15u × 5u, 1.5u / 2.5u gaps beside the bottom row.
struct HHKBKeyboardView: View {
    let unit: CGFloat
    let palette: KeyboardPalette
    let face: KeyboardFace
    var selectedKey: String? = nil
    var onHoverKey: ((String, Bool) -> Void)? = nil
    var onTapKey: ((String) -> Void)? = nil

    private var border: CGFloat { unit * 0.3 }
    private var gap: CGFloat { unit * 0.075 }
    private var totalWidth: CGFloat { CGFloat(HHKBLayout.unitsWide) * unit + border * 2 }
    private var totalHeight: CGFloat { CGFloat(HHKBLayout.rowCount) * unit + border * 2 }

    var body: some View {
        ZStack(alignment: .topLeading) {
            caseView
            if palette.isGlass {
                GlassEffectContainer(spacing: gap) {
                    keysLayer
                }
            } else {
                keysLayer
            }
        }
        .frame(width: totalWidth, height: totalHeight)
    }

    @ViewBuilder
    private var caseView: some View {
        let radius = unit * 0.32
        if palette.isGlass {
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .strokeBorder(palette.caseEdge, lineWidth: 1)
                .frame(width: totalWidth, height: totalHeight)
        } else {
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(LinearGradient(colors: [palette.caseTop, palette.caseBottom], startPoint: .top, endPoint: .bottom))
                .overlay(
                    RoundedRectangle(cornerRadius: radius, style: .continuous)
                        .strokeBorder(palette.caseEdge, lineWidth: 1)
                )
                .shadow(color: Color.black.opacity(palette.isDark ? 0.45 : 0.25), radius: unit * 0.4, x: 0, y: unit * 0.2)
                .frame(width: totalWidth, height: totalHeight)
        }
    }

    private var keysLayer: some View {
        ZStack(alignment: .topLeading) {
            ForEach(HHKBLayout.keys) { key in
                keycap(for: key)
            }
        }
        .frame(width: totalWidth, height: totalHeight, alignment: .topLeading)
    }

    private func keycap(for key: PhysicalKey) -> some View {
        let size = CGSize(width: CGFloat(key.width) * unit - gap, height: unit - gap)
        let x = border + CGFloat(key.x) * unit + gap / 2
        let y = border + CGFloat(key.row) * unit + gap / 2
        return KeycapView(
            key: key,
            unit: unit,
            size: size,
            palette: palette,
            content: face.contents[key.id] ?? KeycapContent(),
            state: face.states[key.id] ?? KeycapState(),
            isSelected: selectedKey == key.id
        )
        .contentShape(Rectangle())
        .onHover { inside in
            onHoverKey?(key.id, inside)
        }
        .onTapGesture {
            onTapKey?(key.id)
        }
        .offset(x: x, y: y)
    }
}
