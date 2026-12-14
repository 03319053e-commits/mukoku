#if os(macOS)
import AppKit

/// Watches the trigger modifier (⌘ by default, i.e. the HHKB's ◇):
/// hold it alone to peek at the cheat sheet, double-tap it to pin the sheet.
final class TriggerMonitor {
    var config = TriggerConfig()

    var onModifiers: ((Mods) -> Void)?
    var onHoldShow: (() -> Void)?
    var onHoldEnd: (() -> Void)?
    var onDoubleTap: (() -> Void)?
    /// A key or click elsewhere while the trigger is down.
    var onInterrupt: (() -> Void)?
    /// Escape pressed inside Mukoku; return true to swallow it.
    var onEscape: (() -> Bool)?

    private(set) var isRunning = false
    private var monitors: [Any] = []
    private var holdTimer: Timer?
    private var current: Mods = []
    private var holding = false
    private var interrupted = false
    private var pressStart: TimeInterval = 0
    private var lastTapEnd: TimeInterval = 0

    func start() {
        guard !isRunning else { return }
        isRunning = true

        if let monitor = NSEvent.addGlobalMonitorForEvents(matching: .flagsChanged, handler: { [weak self] event in
            self?.flagsChanged(event)
        }) {
            monitors.append(monitor)
        }
        if let monitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.keyDown, .leftMouseDown, .rightMouseDown, .otherMouseDown],
            handler: { [weak self] _ in
                self?.interrupt()
            }) {
            monitors.append(monitor)
        }
        if let monitor = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged, handler: { [weak self] event in
            self?.flagsChanged(event)
            return event
        }) {
            monitors.append(monitor)
        }
        if let monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown, handler: { [weak self] event in
            guard let self else { return event }
            if event.keyCode == 53, self.onEscape?() == true {
                return nil
            }
            self.interrupted = true
            self.cancelHold()
            return event
        }) {
            monitors.append(monitor)
        }
    }

    func stop() {
        for monitor in monitors {
            NSEvent.removeMonitor(monitor)
        }
        monitors.removeAll()
        cancelHold()
        isRunning = false
        holding = false
    }

    /// Called when the sheet was closed some other way.
    func resetHold() {
        holding = false
    }

    private func flagsChanged(_ event: NSEvent) {
        let mods = Mods.fromCocoa(event.modifierFlags.rawValue).intersection(.basic)
        let previous = current
        current = mods
        onModifiers?(mods)

        let trigger = config.key.mods
        let now = ProcessInfo.processInfo.systemUptime

        if mods == trigger && !previous.contains(trigger) {
            // Trigger pressed on its own.
            pressStart = now
            interrupted = false
            cancelHold()
            if config.holdEnabled {
                holdTimer = Timer.scheduledTimer(withTimeInterval: config.holdDelay, repeats: false) { [weak self] _ in
                    self?.holdFired()
                }
            }
        } else if previous.contains(trigger) && !mods.contains(trigger) {
            // Trigger released.
            cancelHold()
            if holding {
                holding = false
                onHoldEnd?()
            } else if config.doubleTapEnabled && !interrupted && previous == trigger && now - pressStart < 0.35 {
                if now - lastTapEnd < 0.45 {
                    lastTapEnd = 0
                    onDoubleTap?()
                } else {
                    lastTapEnd = now
                }
            } else {
                lastTapEnd = 0
            }
        } else if mods.contains(trigger) && mods != trigger && !holding {
            // Other modifiers joined before the sheet appeared: the user is typing a shortcut.
            cancelHold()
            interrupted = true
            lastTapEnd = 0
        }
    }

    private func holdFired() {
        holdTimer = nil
        guard current == config.key.mods, !interrupted else { return }
        holding = true
        onHoldShow?()
    }

    private func interrupt() {
        interrupted = true
        lastTapEnd = 0
        cancelHold()
        if holding {
            holding = false
            onInterrupt?()
        }
    }

    private func cancelHold() {
        holdTimer?.invalidate()
        holdTimer = nil
    }
}
#endif
