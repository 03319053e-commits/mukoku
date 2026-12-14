import AppKit
import SwiftUI

struct AboutView: View {
    @Bindable var state: AppState
    @State private var results: [SelfTestResult] = []

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(spacing: 16) {
                    Image(nsImage: NSApp.applicationIconImage)
                        .resizable()
                        .frame(width: 64, height: 64)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Mukoku 無刻")
                            .font(.title.weight(.semibold))
                        Text("给无刻 HHKB 用的快捷键速查表 · 版本 \(version)")
                            .foregroundStyle(.secondary)
                    }
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("用法").font(.headline)
                    Text("• 按住 \(state.config.trigger.key.symbol)（HHKB 的 ◇）片刻：显示当前应用的全部菜单快捷键，写在空白键帽上；再按住 ⇧ / ⌥ / ⌃ 可切换到对应的修饰层。")
                    Text("• 双击 \(state.config.trigger.key.symbol)，或在面板上点一下：固定面板，可以搜索，点条目直接执行。")
                    Text("• 键帽前沿的小字是 HHKB 的 Fn 层：比如 ⌘← 会写在 ; 键的前沿，表示按 ◇ + Fn + ;。")
                    Text("• 「HHKB 键位」里照着背面的 DIP 开关设置，并可以逐键修改；「键位映射」可以改键，并能从 Karabiner 导入。")
                }
                .font(.callout)

                Divider()

                HStack {
                    Text("自检").font(.headline)
                    Spacer()
                    if !results.isEmpty {
                        let passed = results.filter { $0.passed }.count
                        Text("\(passed) / \(results.count) 通过")
                            .foregroundStyle(passed == results.count ? Color.green : Color.orange)
                    }
                    Button("运行自检") {
                        results = SelfTest.run()
                    }
                }
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(results) { result in
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Image(systemName: result.passed ? "checkmark.circle.fill" : "xmark.circle.fill")
                                .foregroundStyle(result.passed ? Color.green : Color.red)
                            Text(result.name)
                            if !result.detail.isEmpty {
                                Text(result.detail)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        }
                        .font(.callout)
                    }
                }

                Divider()

                VStack(alignment: .leading, spacing: 4) {
                    Text("状态").font(.headline)
                    LabeledContent("辅助功能权限", value: state.axTrusted ? "已授权" : "未授权")
                    LabeledContent("当前应用", value: state.frontApp?.name ?? "—")
                    LabeledContent("菜单快捷键", value: "\(state.appGroups.reduce(0) { $0 + $1.items.count }) 个")
                    LabeledContent("系统快捷键", value: "\(state.systemGroups.reduce(0) { $0 + $1.items.count }) 个")
                    LabeledContent("Karabiner-Elements", value: state.karabinerRunning ? "运行中" : "未运行")
                    LabeledContent("配置文件", value: ConfigStore.fileURL.path)
                }
                .font(.callout)
            }
            .padding(28)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .onAppear {
            if results.isEmpty { results = SelfTest.run() }
        }
    }

    private var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = info?["CFBundleVersion"] as? String ?? "1"
        return "\(short) (\(build))"
    }
}
