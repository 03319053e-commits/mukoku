import SwiftUI

enum SettingsSection: String, CaseIterable, Identifiable {
    case general, keyboard, remap, about

    var id: Self { self }

    var title: String {
        switch self {
        case .general: return "通用"
        case .keyboard: return "HHKB 键位"
        case .remap: return "键位映射"
        case .about: return "关于与自检"
        }
    }

    var symbol: String {
        switch self {
        case .general: return "gearshape"
        case .keyboard: return "keyboard"
        case .remap: return "arrow.triangle.swap"
        case .about: return "checkmark.seal"
        }
    }
}

struct SettingsRootView: View {
    @Bindable var state: AppState
    @State private var section: SettingsSection? = .general

    var body: some View {
        NavigationSplitView {
            List(SettingsSection.allCases, selection: $section) { item in
                Label(item.title, systemImage: item.symbol)
                    .tag(item)
            }
            .navigationSplitViewColumnWidth(min: 170, ideal: 190, max: 240)
        } detail: {
            detail
                .navigationTitle((section ?? .general).title)
        }
        .frame(minWidth: 860, minHeight: 600)
    }

    @ViewBuilder
    private var detail: some View {
        switch section ?? .general {
        case .general:
            GeneralSettingsView(state: state)
        case .keyboard:
            KeymapSettingsView(state: state)
        case .remap:
            RemapSettingsView(state: state)
        case .about:
            AboutView(state: state)
        }
    }
}

/// Small rounded badge used for key combos in settings.
struct ComboBadge: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 12, weight: .semibold, design: .rounded))
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color.primary.opacity(0.08))
            )
    }
}
