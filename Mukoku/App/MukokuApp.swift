import AppKit
import SwiftUI

@main
struct MukokuApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        MenuBarExtra("Mukoku", systemImage: "keyboard") {
            MenuBarContent(state: AppState.shared)
        }
        .menuBarExtraStyle(.menu)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        AppState.shared.start()
        #if DEBUG
        let results = SelfTest.run()
        let failed = results.filter { !$0.passed }
        print("[Mukoku] self-test \(results.count - failed.count)/\(results.count) passed")
        for result in failed {
            print("[Mukoku] FAIL \(result.name) \(result.detail)")
        }
        print("[Mukoku] layout chars: \(LayoutCharMap.current().count), keyboards: \(HIDRemapper.keyboards().map { $0.displayName })")
        #endif
    }

    func applicationWillTerminate(_ notification: Notification) {
        AppState.shared.shutdown()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        AppState.shared.openSettings()
        return true
    }
}

struct MenuBarContent: View {
    let state: AppState

    var body: some View {
        Button("显示速查表") {
            state.showOverlay(pinned: true)
        }
        Text("按住 \(state.config.trigger.key.symbol) 偷看 · 双击 \(state.config.trigger.key.symbol) 固定")
        Divider()
        Toggle("启用内置键位映射", isOn: Binding(
            get: { state.config.remapEnabled },
            set: { state.setRemapEnabled($0) }
        ))
        if state.karabinerRunning && state.config.remapEnabled {
            Text("⚠︎ Karabiner-Elements 也在运行")
        }
        if !state.axTrusted {
            Button("授予辅助功能权限…") {
                state.requestAccessibility()
            }
        }
        Divider()
        Button("设置…") {
            state.openSettings()
        }
        .keyboardShortcut(",")
        Button("退出 Mukoku") {
            NSApp.terminate(nil)
        }
        .keyboardShortcut("q")
    }
}

/// The settings window is managed by AppKit so it can be opened from the overlay and the menu.
final class SettingsWindowController {
    static let shared = SettingsWindowController()

    private var window: NSWindow?

    func show(state: AppState) {
        if window == nil {
            let controller = NSHostingController(rootView: SettingsRootView(state: state))
            let newWindow = NSWindow(contentViewController: controller)
            newWindow.title = "Mukoku 设置"
            newWindow.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
            newWindow.setContentSize(NSSize(width: 960, height: 700))
            newWindow.minSize = NSSize(width: 860, height: 600)
            newWindow.isReleasedWhenClosed = false
            newWindow.center()
            window = newWindow
        }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }
}
