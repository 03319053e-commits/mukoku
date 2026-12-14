import AppKit
import ApplicationServices
import Observation
import ServiceManagement
import SwiftUI

struct FrontAppInfo: Equatable {
    let pid: pid_t
    let name: String
    let bundleID: String?
    let icon: NSImage?
}

private struct MenuCacheEntry {
    let date: Date
    let groups: [ShortcutGroup]
    let elements: [String: AXUIElement]
}

/// Central state: configuration, the frontmost app's shortcuts, the overlay and the remap engine.
@Observable
final class AppState {
    static let shared = AppState()

    // MARK: Persisted configuration

    private(set) var config: AppConfig

    // MARK: Live state

    var axTrusted = false
    var frontApp: FrontAppInfo?
    var appGroups: [ShortcutGroup] = []
    var loadingMenus = false
    var systemGroups: [ShortcutGroup] = []
    var heldMods: Mods = []
    var selectedLayer: Mods = .command
    var hoveredShortcutID: String?
    var hoveredKey: String?
    var search = ""
    var scope: SheetScope = .all
    var pinned = false
    var overlayVisible = false
    var overlayUnit: CGFloat = 52
    var overlaySize = CGSize(width: 960, height: 720)
    var karabinerRunning = false
    var keyboards: [KeyboardDevice] = []
    var engineStatus = "未启用"
    var hidStatus = ""
    var launchAtLogin = false
    var lastImportSummary: String?

    // MARK: Services

    let reader = MenuShortcutReader()
    let engine = RemapEngine()
    let trigger = TriggerMonitor()

    @ObservationIgnored private var elements: [String: AXUIElement] = [:]
    @ObservationIgnored private var menuCache: [pid_t: MenuCacheEntry] = [:]
    @ObservationIgnored private var appliedScope: DeviceScope?
    @ObservationIgnored private var layoutMap: [String: KeyResolver.LayoutEntry] = [:]
    @ObservationIgnored private var observers: [NSObjectProtocol] = []
    @ObservationIgnored private var saveWork: DispatchWorkItem?
    @ObservationIgnored private var prefetchWork: DispatchWorkItem?
    @ObservationIgnored private var trustTimer: Timer?
    @ObservationIgnored private var keyboardTimer: Timer?
    @ObservationIgnored private var keyboardSignature = ""
    @ObservationIgnored private var overlay: OverlayController?
    @ObservationIgnored private var started = false
    private let menuQueue = DispatchQueue(label: "app.mukoku.menus", qos: .userInitiated)

    private init() {
        let loaded = ConfigStore.load() ?? AppConfig()
        config = loaded
        scope = loaded.defaultScope
    }

    // MARK: Lifecycle

    func start() {
        guard !started else { return }
        started = true

        layoutMap = LayoutCharMap.current()
        rebuildSystemGroups()
        refreshKarabinerState()
        refreshKeyboards()
        launchAtLogin = SMAppService.mainApp.status == .enabled
        engine.onShellCommand = { command in
            DispatchQueue.global(qos: .userInitiated).async {
                let process = Process()
                process.executableURL = URL(fileURLWithPath: "/bin/sh")
                process.arguments = ["-c", command]
                try? process.run()
            }
        }
        configureTrigger()
        installObservers()
        if let front = NSWorkspace.shared.frontmostApplication {
            noteActivation(front, prefetch: false)
        }

        axTrusted = AXIsProcessTrusted()
        if axTrusted {
            trustGranted()
        } else {
            if !config.onboarded {
                requestAccessibility()
            }
            waitForTrust()
            applyRemaps()
        }
        startKeyboardWatch()

        if !config.onboarded {
            update { $0.onboarded = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
                self?.openSettings()
            }
        }
    }

    func shutdown() {
        engine.stop()
        trigger.stop()
        if let scope = appliedScope {
            HIDRemapper.clear(scope: scope)
            appliedScope = nil
        }
        saveNow()
    }

    // MARK: Accessibility permission

    func requestAccessibility() {
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
        waitForTrust()
    }

    func openAccessibilitySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    private func waitForTrust() {
        guard trustTimer == nil else { return }
        trustTimer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] timer in
            guard let self else {
                timer.invalidate()
                return
            }
            if AXIsProcessTrusted() {
                timer.invalidate()
                self.trustTimer = nil
                self.axTrusted = true
                self.trustGranted()
            }
        }
    }

    private func trustGranted() {
        trigger.start()
        applyRemaps()
        loadMenus(maxAge: 0)
    }

    // MARK: Configuration

    func update(_ change: (inout AppConfig) -> Void) {
        var next = config
        change(&next)
        guard next != config else { return }
        let previous = config
        config = next
        scheduleSave()
        configDidChange(from: previous)
    }

    func binding<Value>(_ keyPath: WritableKeyPath<AppConfig, Value>) -> Binding<Value> {
        Binding(
            get: { self.config[keyPath: keyPath] },
            set: { newValue in self.update { $0[keyPath: keyPath] = newValue } }
        )
    }

    private func configDidChange(from old: AppConfig) {
        if old.trigger != config.trigger {
            trigger.config = config.trigger
        }
        if old.showSystem != config.showSystem || old.showEmacs != config.showEmacs {
            rebuildSystemGroups()
        }
        if old.simpleRemaps != config.simpleRemaps || old.comboRules != config.comboRules
            || old.aloneRules != config.aloneRules || old.remapEnabled != config.remapEnabled
            || old.deviceScope != config.deviceScope {
            applyRemaps()
        }
    }

    private func scheduleSave() {
        saveWork?.cancel()
        let snapshot = config
        let work = DispatchWorkItem {
            ConfigStore.save(snapshot)
        }
        saveWork = work
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 0.4, execute: work)
    }

    func saveNow() {
        saveWork?.cancel()
        ConfigStore.save(config)
    }

    // MARK: Keymap

    var remapsAffectDisplay: Bool {
        config.remapEnabled || (karabinerRunning && config.rulesFromKarabiner)
    }

    /// What macOS receives from each HHKB key (DIP switches + edits + simple remaps).
    var resolvedKeymap: ResolvedKeymap {
        KeymapResolver.resolve(dip: config.dip, overrides: config.keyOverrides,
                               remaps: remapsAffectDisplay ? config.simpleRemaps : [])
    }

    /// DIP switches + manual edits only.
    var hardwareKeymap: ResolvedKeymap {
        KeymapResolver.hardware(dip: config.dip, overrides: config.keyOverrides)
    }

    func setBaseOverride(_ physical: String, _ key: KeyID?) {
        update { config in
            var entry = config.keyOverrides[physical] ?? KeyOverride()
            entry.base = key
            config.keyOverrides[physical] = entry.isEmpty ? nil : entry
        }
    }

    func setFnOverride(_ physical: String, _ key: KeyID?) {
        update { config in
            var entry = config.keyOverrides[physical] ?? KeyOverride()
            entry.fn = key
            config.keyOverrides[physical] = entry.isEmpty ? nil : entry
        }
    }

    func resetOverrides() {
        update { $0.keyOverrides = [:] }
    }

    func setDIP(_ index: Int, _ on: Bool) {
        update { $0.dip[index] = on }
    }

    // MARK: Shortcut data for the sheet

    func rebuildSystemGroups() {
        systemGroups = SystemShortcutCatalog.groups(
            includeSystem: config.showSystem,
            includeEmacs: config.showEmacs,
            overrides: SystemShortcutCatalog.loadOverrides()
        )
    }

    var remapGroups: [ShortcutGroup] {
        guard config.showRemaps else { return [] }
        var groups: [ShortcutGroup] = []

        let combos: [Shortcut] = config.comboRules.filter { $0.enabled }.map { rule in
            let mods = rule.mandatory.generic.intersection(.basic)
            return Shortcut(id: "remap.c.\(rule.id.uuidString)", title: rule.title, path: rule.action.display,
                            key: rule.fromKey, keyText: rule.fromKey.symbol, mods: mods, placementMods: mods,
                            enabled: true, source: .remap, note: rule.action.display,
                            cap: "→ " + rule.action.display)
        }
        if !combos.isEmpty {
            groups.append(ShortcutGroup(id: "remap.combo", title: "组合映射", symbol: "arrow.triangle.branch", items: combos))
        }

        let alones: [Shortcut] = config.aloneRules.filter { $0.enabled }.map { rule in
            let output = rule.strokes.map { $0.display }.joined(separator: " ")
            return Shortcut(id: "remap.a.\(rule.id.uuidString)", title: "单按 \(rule.modifier.name)",
                            path: "单独按下", key: rule.modifier, keyText: "→ " + output, mods: [], placementMods: [],
                            enabled: true, source: .remap, note: output, cap: "单按 " + output)
        }
        if !alones.isEmpty {
            groups.append(ShortcutGroup(id: "remap.alone", title: "单独按下", symbol: "hand.tap", items: alones))
        }

        let simple: [Shortcut] = config.simpleRemaps.filter { $0.enabled }.map { remap in
            Shortcut(id: "remap.s.\(remap.id.uuidString)", title: remap.longDisplay, path: "按键映射", key: nil,
                     keyText: remap.display, mods: [], placementMods: [], enabled: true, source: .remap)
        }
        if !simple.isEmpty {
            groups.append(ShortcutGroup(id: "remap.simple", title: "按键映射", symbol: "arrow.left.arrow.right", items: simple))
        }
        return groups
    }

    /// System groups without entries the app already lists for the same keys.
    var dedupedSystemGroups: [ShortcutGroup] {
        var taken = Set<String>()
        for group in appGroups {
            for item in group.items {
                if let key = item.key { taken.insert("\(key.raw)|\(item.layer.rawValue)") }
            }
        }
        return systemGroups.compactMap { group in
            var copy = group
            copy.items = group.items.filter { item in
                guard let key = item.key else { return true }
                return !taken.contains("\(key.raw)|\(item.layer.rawValue)")
            }
            return copy.items.isEmpty ? nil : copy
        }
    }

    var scopedGroups: [ShortcutGroup] {
        switch scope {
        case .app: return appGroups
        case .system: return systemGroups
        case .remap: return remapGroups
        case .all: return appGroups + dedupedSystemGroups + remapGroups
        }
    }

    var visibleGroups: [ShortcutGroup] {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        let groups = scopedGroups
        guard !query.isEmpty else { return groups }
        return groups.compactMap { group in
            var copy = group
            copy.items = group.items.filter { $0.matches(query) }
            return copy.items.isEmpty ? nil : copy
        }
    }

    var visibleShortcuts: [Shortcut] {
        visibleGroups.flatMap { $0.items }
    }

    var availableLayers: [Mods] {
        var layers = Set<Mods>()
        for item in visibleShortcuts where item.key != nil {
            layers.insert(item.layer)
        }
        layers.insert(.command)
        return layers.sorted { lhs, rhs in
            if lhs.layerSortIndex != rhs.layerSortIndex { return lhs.layerSortIndex < rhs.layerSortIndex }
            return lhs.rawValue < rhs.rawValue
        }
    }

    func layerCount(_ layer: Mods) -> Int {
        visibleShortcuts.filter { $0.key != nil && $0.layer == layer }.count
    }

    var activeLayer: Mods {
        let held = heldMods.intersection(.basic)
        if overlayVisible && !held.isEmpty { return held }
        return selectedLayer
    }

    var cheatSheetFace: KeyboardFace {
        let shortcuts = visibleShortcuts
        let hovered = hoveredShortcutID.flatMap { id in shortcuts.first(where: { $0.id == id }) }
        return KeyboardFaceBuilder.cheatSheet(layer: activeLayer, shortcuts: shortcuts, keymap: resolvedKeymap,
                                              hovered: hovered, hoveredKey: hoveredKey,
                                              printedLegends: config.legends == .printed)
    }

    var relatedShortcutIDs: Set<String> {
        guard let hoveredKey else { return [] }
        return KeyboardFaceBuilder.shortcutIDs(on: hoveredKey, layer: activeLayer,
                                               shortcuts: visibleShortcuts, keymap: resolvedKeymap)
    }

    // MARK: Front app and menus

    private func installObservers() {
        let center = NSWorkspace.shared.notificationCenter
        observers.append(center.addObserver(forName: NSWorkspace.didActivateApplicationNotification,
                                            object: nil, queue: .main) { [weak self] note in
            guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
            self?.noteActivation(app, prefetch: true)
        })
        observers.append(center.addObserver(forName: NSWorkspace.didLaunchApplicationNotification,
                                            object: nil, queue: .main) { [weak self] _ in
            self?.refreshKarabinerState()
        })
        observers.append(center.addObserver(forName: NSWorkspace.didTerminateApplicationNotification,
                                            object: nil, queue: .main) { [weak self] note in
            if let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication {
                self?.forgetMenus(of: app.processIdentifier)
            }
            self?.refreshKarabinerState()
        })
        observers.append(DistributedNotificationCenter.default().addObserver(
            forName: NSNotification.Name("com.apple.Carbon.TISNotifySelectedKeyboardInputSourceChanged"),
            object: nil, queue: .main) { [weak self] _ in
            self?.refreshLayoutMap()
        })
    }

    private func refreshLayoutMap() {
        layoutMap = LayoutCharMap.current()
    }

    private func forgetMenus(of pid: pid_t) {
        menuCache[pid] = nil
    }

    private func noteActivation(_ app: NSRunningApplication, prefetch: Bool) {
        guard app.bundleIdentifier != Bundle.main.bundleIdentifier else { return }
        let info = FrontAppInfo(pid: app.processIdentifier, name: app.localizedName ?? "应用",
                                bundleID: app.bundleIdentifier, icon: app.icon)
        if frontApp?.pid != info.pid {
            frontApp = info
            appGroups = menuCache[info.pid]?.groups ?? []
            elements = menuCache[info.pid]?.elements ?? [:]
        }
        engine.frontmostBundleID = info.bundleID
        guard prefetch && axTrusted else { return }
        prefetchWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            // Prefetch only apps we have never read (or read long ago); showing the sheet refreshes.
            self?.loadMenus(maxAge: 600)
        }
        prefetchWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8, execute: work)
    }

    /// Reads the front app's menus unless the cached copy is younger than `maxAge` seconds.
    func loadMenus(maxAge: TimeInterval) {
        guard axTrusted, let app = frontApp else { return }
        if let cached = menuCache[app.pid] {
            appGroups = cached.groups
            elements = cached.elements
            if Date().timeIntervalSince(cached.date) < maxAge { return }
        }
        loadingMenus = true
        let pid = app.pid
        let name = app.name
        let map = layoutMap
        let reader = self.reader
        let finish: (MenuShortcutReader.Output) -> Void = { [weak self] output in
            self?.menusLoaded(output, pid: pid)
        }
        menuQueue.async {
            let output = reader.read(pid: pid, appName: name, layoutMap: map)
            DispatchQueue.main.async {
                finish(output)
            }
        }
    }

    private func menusLoaded(_ output: MenuShortcutReader.Output, pid: pid_t) {
        menuCache[pid] = MenuCacheEntry(date: Date(), groups: output.groups, elements: output.elements)
        if menuCache.count > 12 {
            let oldest = menuCache.sorted { $0.value.date < $1.value.date }.prefix(menuCache.count - 12)
            for (stale, _) in oldest { menuCache[stale] = nil }
        }
        if frontApp?.pid == pid {
            appGroups = output.groups
            elements = output.elements
        }
        loadingMenus = false
    }

    // MARK: Overlay

    private func configureTrigger() {
        trigger.config = config.trigger
        trigger.onModifiers = { [weak self] mods in
            self?.heldMods = mods
        }
        trigger.onHoldShow = { [weak self] in
            guard let self, !self.overlayVisible else { return }
            self.showOverlay(pinned: false)
        }
        trigger.onHoldEnd = { [weak self] in
            guard let self, !self.pinned else { return }
            self.hideOverlay()
        }
        trigger.onInterrupt = { [weak self] in
            guard let self, !self.pinned else { return }
            self.hideOverlay()
        }
        trigger.onDoubleTap = { [weak self] in
            self?.toggleOverlay()
        }
        trigger.onEscape = { [weak self] in
            guard let self, self.overlayVisible else { return false }
            self.hideOverlay()
            return true
        }
    }

    func showOverlay(pinned: Bool) {
        guard axTrusted else {
            requestAccessibility()
            openSettings()
            return
        }
        if let front = NSWorkspace.shared.frontmostApplication {
            noteActivation(front, prefetch: false)
        }
        loadMenus(maxAge: 10)
        search = ""
        hoveredShortcutID = nil
        hoveredKey = nil
        scope = config.defaultScope
        self.pinned = pinned
        if !pinned {
            selectedLayer = config.trigger.key.mods
        }

        let screen = OverlayController.preferredScreen()
        layoutOverlay(for: screen)
        if overlay == nil {
            overlay = OverlayController(state: self)
        }
        overlayVisible = true
        overlay?.show(on: screen, size: overlaySize, makeKey: pinned)
    }

    func hideOverlay() {
        guard overlayVisible else { return }
        overlayVisible = false
        pinned = false
        hoveredShortcutID = nil
        hoveredKey = nil
        trigger.resetHold()
        overlay?.hide()
    }

    func toggleOverlay() {
        if overlayVisible { hideOverlay() } else { showOverlay(pinned: true) }
    }

    /// Keep the sheet open after the trigger key is released (first click or double-tap).
    func pin() {
        guard overlayVisible, !pinned else { return }
        pinned = true
        overlay?.makeKey()
    }

    func pinOrClose() {
        if pinned { hideOverlay() } else { pin() }
    }

    func perform(_ shortcut: Shortcut) {
        guard shortcut.source == .app, shortcut.enabled, let element = elements[shortcut.id] else { return }
        hideOverlay()
        DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + 0.08) {
            MenuShortcutReader.press(element)
        }
    }

    func setHoveredShortcut(_ shortcut: Shortcut, inside: Bool) {
        if inside {
            hoveredShortcutID = shortcut.id
        } else if hoveredShortcutID == shortcut.id {
            hoveredShortcutID = nil
        }
    }

    func setHoveredKey(_ physical: String, inside: Bool) {
        if inside {
            hoveredKey = physical
        } else if hoveredKey == physical {
            hoveredKey = nil
        }
    }

    private func layoutOverlay(for screen: NSScreen) {
        let frame = screen.visibleFrame
        let padding: CGFloat = 26
        let maxWidth = min(frame.width * 0.84, 1220)
        let unit = max(34, min(62, floor((maxWidth - padding * 2) / 15.6)))
        let keyboardWidth = unit * 15.6
        let keyboardHeight = unit * 5.6
        let width = max(keyboardWidth + padding * 2, 780)
        let chrome: CGFloat = 22 * 2 + 44 + 14 + keyboardHeight + 14 + 34 + 14
        let listHeight = max(140, min(400, frame.height * 0.92 - chrome))
        overlayUnit = unit
        overlaySize = CGSize(width: width, height: chrome + listHeight)
    }

    // MARK: Remapping

    func setRemapEnabled(_ on: Bool) {
        update { $0.remapEnabled = on }
    }

    func applyRemaps() {
        if let scope = appliedScope, !config.remapEnabled || scope != config.deviceScope {
            HIDRemapper.clear(scope: scope)
            appliedScope = nil
        }
        guard config.remapEnabled else {
            engine.stop()
            engineStatus = "未启用"
            hidStatus = ""
            return
        }

        let simple = config.simpleRemaps.filter { $0.enabled }
        if simple.isEmpty && appliedScope == nil {
            hidStatus = "没有简单映射"
        } else {
            let result = HIDRemapper.apply(simple, scope: config.deviceScope)
            appliedScope = config.deviceScope
            hidStatus = result.ok ? "hidutil 已应用 \(simple.count) 条简单映射" : "hidutil 出错：\(result.message)"
        }

        engine.configure(combos: config.comboRules, alones: config.aloneRules)
        engine.frontmostBundleID = frontApp?.bundleID
        guard config.hasEngineRules else {
            engine.stop()
            engineStatus = "没有组合 / 单按规则"
            return
        }
        guard axTrusted else {
            engineStatus = "等待辅助功能权限"
            return
        }
        let count = config.comboRules.filter { $0.enabled }.count + config.aloneRules.filter { $0.enabled }.count
        engineStatus = engine.start() ? "运行中：\(count) 条组合 / 单按规则" : "无法创建事件监听，请检查辅助功能权限"
    }

    func addSimple(_ remap: SimpleRemap) {
        update { $0.simpleRemaps.append(remap) }
    }

    func removeSimple(_ id: UUID) {
        update { config in config.simpleRemaps.removeAll { $0.id == id } }
    }

    func setSimpleEnabled(_ id: UUID, _ on: Bool) {
        update { config in
            if let index = config.simpleRemaps.firstIndex(where: { $0.id == id }) {
                config.simpleRemaps[index].enabled = on
            }
        }
    }

    func addCombo(_ rule: ComboRule) {
        update { $0.comboRules.append(rule) }
    }

    func removeCombo(_ id: UUID) {
        update { config in config.comboRules.removeAll { $0.id == id } }
    }

    func setComboEnabled(_ id: UUID, _ on: Bool) {
        update { config in
            if let index = config.comboRules.firstIndex(where: { $0.id == id }) {
                config.comboRules[index].enabled = on
            }
        }
    }

    func addAlone(_ rule: AloneRule) {
        update { $0.aloneRules.append(rule) }
    }

    func removeAlone(_ id: UUID) {
        update { config in config.aloneRules.removeAll { $0.id == id } }
    }

    func setAloneEnabled(_ id: UUID, _ on: Bool) {
        update { config in
            if let index = config.aloneRules.firstIndex(where: { $0.id == id }) {
                config.aloneRules[index].enabled = on
            }
        }
    }

    func removeAllRules() {
        update { config in
            config.simpleRemaps = []
            config.comboRules = []
            config.aloneRules = []
            config.rulesFromKarabiner = false
        }
    }

    func applyImport(_ report: KarabinerImportReport, replace: Bool) {
        update { config in
            if replace {
                config.simpleRemaps = report.simple
                config.comboRules = report.combos
                config.aloneRules = report.alones
            } else {
                config.simpleRemaps += report.simple
                config.comboRules += report.combos
                config.aloneRules += report.alones
            }
            config.rulesFromKarabiner = true
        }
        lastImportSummary = "已从「\(report.profileName)」导入 \(report.importedCount) 条规则"
    }

    func refreshKarabinerState() {
        karabinerRunning = NSWorkspace.shared.runningApplications.contains { app in
            (app.bundleIdentifier ?? "").hasPrefix("org.pqrs.")
        }
    }

    var karabinerConfigExists: Bool {
        FileManager.default.fileExists(atPath: KarabinerImporter.defaultConfigURL.path)
    }

    func refreshKeyboards() {
        keyboards = HIDRemapper.keyboards()
        keyboardSignature = keyboards.map { $0.id }.sorted().joined(separator: ",")
    }

    /// hidutil mappings are attached to the devices present when they were set, so re-apply them
    /// when a keyboard (re)connects — e.g. an HHKB Hybrid waking up over Bluetooth.
    private func startKeyboardWatch() {
        keyboardTimer?.invalidate()
        keyboardTimer = Timer.scheduledTimer(withTimeInterval: 8, repeats: true) { [weak self] _ in
            self?.checkKeyboards()
        }
        observers.append(NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            self?.checkKeyboards(force: true)
        })
    }

    private func checkKeyboards(force: Bool = false) {
        guard force || config.remapEnabled else { return }
        let previous = keyboardSignature
        let current = HIDRemapper.keyboards()
        let signature = current.map { $0.id }.sorted().joined(separator: ",")
        guard force || signature != previous else { return }
        keyboards = current
        keyboardSignature = signature
        if config.remapEnabled && !config.simpleRemaps.isEmpty {
            applyRemaps()
        }
    }

    // MARK: Misc

    func setLaunchAtLogin(_ on: Bool) {
        do {
            if on {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            NSSound.beep()
        }
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }

    func openSettings() {
        hideOverlay()
        refreshKeyboards()
        refreshKarabinerState()
        SettingsWindowController.shared.show(state: self)
    }
}
