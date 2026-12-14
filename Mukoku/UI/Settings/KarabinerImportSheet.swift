import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct KarabinerImportSheet: View {
    let state: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var data: Data? = nil
    @State private var fileName = ""
    @State private var profiles: [KarabinerProfileInfo] = []
    @State private var profileIndex = 0
    @State private var report: KarabinerImportReport? = nil
    @State private var errorText: String? = nil
    @State private var replace = true

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("从 Karabiner-Elements 导入")
                .font(.title2.weight(.semibold))
            HStack(spacing: 10) {
                Image(systemName: "doc.text")
                    .foregroundStyle(.secondary)
                Text(fileName.isEmpty ? "还没有选择文件" : fileName)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer()
                Button("读取 karabiner.json") {
                    load(KarabinerImporter.defaultConfigURL)
                }
                .disabled(!state.karabinerConfigExists)
                Button("选择文件…") {
                    chooseFile()
                }
            }
            if profiles.count > 1 {
                Picker("配置文件（profile）", selection: $profileIndex) {
                    ForEach(profiles) { profile in
                        Text(profile.name + (profile.selected ? "（当前使用）" : "")).tag(profile.id)
                    }
                }
                .onChange(of: profileIndex) { _, _ in
                    parse()
                }
            }
            if let errorText {
                Label(errorText, systemImage: "xmark.octagon.fill")
                    .foregroundStyle(Color.red)
            }
            if let report {
                ImportReportView(report: report)
            } else {
                Spacer()
            }
            Toggle("替换现有规则（关闭则追加在后面）", isOn: $replace)
            HStack {
                Text("导入后可在「键位映射」里逐条开关；Karabiner 本身不会被修改。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("取消") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("导入") {
                    if let report {
                        state.applyImport(report, replace: replace)
                    }
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(report?.isEmpty ?? true)
            }
        }
        .padding(24)
        .frame(width: 680, height: 600)
        .onAppear {
            if data == nil && state.karabinerConfigExists {
                load(KarabinerImporter.defaultConfigURL)
            }
        }
    }

    private func chooseFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.showsHiddenFiles = true
        panel.directoryURL = KarabinerImporter.configDirectory
        panel.message = "选择 karabiner.json，或 complex_modifications 里的规则文件"
        if panel.runModal() == .OK, let url = panel.url {
            load(url)
        }
    }

    private func load(_ url: URL) {
        errorText = nil
        report = nil
        do {
            let contents = try Data(contentsOf: url)
            data = contents
            fileName = url.path
            profiles = try KarabinerImporter.profiles(in: contents)
            profileIndex = profiles.first(where: { $0.selected })?.id ?? 0
            parse()
        } catch {
            data = nil
            profiles = []
            errorText = "读取失败：\(error.localizedDescription)"
        }
    }

    private func parse() {
        guard let data else { return }
        do {
            report = try KarabinerImporter.importData(data, profileIndex: profiles.isEmpty ? nil : profileIndex)
            errorText = nil
        } catch {
            report = nil
            errorText = error.localizedDescription
        }
    }
}

struct ImportReportView: View {
    let report: KarabinerImportReport

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 16) {
                stat("简单映射", report.simple.count, "arrow.left.arrow.right")
                stat("组合映射", report.combos.count, "arrow.triangle.branch")
                stat("单独按下", report.alones.count, "hand.tap")
                stat("跳过", report.skipped.count, "exclamationmark.triangle")
            }
            List {
                if !report.simple.isEmpty {
                    Section("简单映射") {
                        ForEach(report.simple) { remap in
                            Text(remap.longDisplay)
                        }
                    }
                }
                if !report.combos.isEmpty {
                    Section("组合映射") {
                        ForEach(report.combos) { rule in
                            HStack {
                                ComboBadge(text: rule.fromDisplay)
                                Image(systemName: "arrow.right").foregroundStyle(.secondary)
                                Text(rule.action.display).lineLimit(1)
                                Spacer()
                                Text(rule.title).foregroundStyle(.secondary).lineLimit(1)
                            }
                        }
                    }
                }
                if !report.alones.isEmpty {
                    Section("单独按下") {
                        ForEach(report.alones) { rule in
                            Text(rule.display)
                        }
                    }
                }
                if !report.skipped.isEmpty || !report.notes.isEmpty {
                    Section("没有导入") {
                        ForEach(Array((report.skipped + report.notes).enumerated()), id: \.offset) { entry in
                            Text(entry.element)
                                .font(.callout)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .listStyle(.inset)
        }
    }

    private func stat(_ title: String, _ count: Int, _ symbol: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: symbol).foregroundStyle(.secondary)
            Text("\(count)").font(.title3.weight(.semibold)).monospacedDigit()
            Text(title).foregroundStyle(.secondary)
        }
    }
}
