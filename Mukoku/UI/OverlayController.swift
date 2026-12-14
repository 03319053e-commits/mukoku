import AppKit
import SwiftUI

/// Borderless, non-activating panel: the frontmost app keeps focus while the sheet is shown.
final class OverlayPanel: NSPanel {
    var onMouseDown: (() -> Void)?

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .leftMouseDown || event.type == .rightMouseDown {
            onMouseDown?()
        }
        super.sendEvent(event)
    }
}

/// Hosts the SwiftUI cheat sheet inside an AppKit Liquid Glass surface (NSGlassEffectView).
final class OverlayController {
    private let panel: OverlayPanel
    private let glass: NSGlassEffectView
    private let host: NSHostingView<CheatSheetView>
    private weak var state: AppState?
    private var generation = 0
    private var resignObserver: NSObjectProtocol?

    init(state: AppState) {
        self.state = state
        let initial = NSRect(x: 0, y: 0, width: 960, height: 720)
        panel = OverlayPanel(contentRect: initial, styleMask: [.borderless, .nonactivatingPanel],
                             backing: .buffered, defer: false)
        glass = NSGlassEffectView(frame: initial)
        host = NSHostingView(rootView: CheatSheetView(state: state))

        panel.isFloatingPanel = true
        panel.level = .statusBar
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = false
        panel.isReleasedWhenClosed = false
        panel.animationBehavior = .none
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        panel.onMouseDown = { [weak state] in
            state?.pin()
        }

        glass.style = .regular
        glass.cornerRadius = 30
        glass.autoresizingMask = [.width, .height]
        host.sizingOptions = []
        host.frame = glass.bounds
        host.autoresizingMask = [.width, .height]
        glass.contentView = host
        panel.contentView = glass

        resignObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.didResignKeyNotification, object: panel, queue: .main
        ) { [weak state] _ in
            guard let state, state.pinned, state.overlayVisible else { return }
            state.hideOverlay()
        }
    }

    deinit {
        if let resignObserver {
            NotificationCenter.default.removeObserver(resignObserver)
        }
    }

    static func preferredScreen() -> NSScreen {
        let mouse = NSEvent.mouseLocation
        if let screen = NSScreen.screens.first(where: { NSMouseInRect(mouse, $0.frame, false) }) {
            return screen
        }
        return NSScreen.main ?? NSScreen.screens[0]
    }

    func show(on screen: NSScreen, size: CGSize, makeKey: Bool) {
        generation += 1
        let visible = screen.visibleFrame
        let origin = NSPoint(x: (visible.midX - size.width / 2).rounded(),
                             y: (visible.midY - size.height / 2 + visible.height * 0.03).rounded())
        panel.setFrame(NSRect(origin: origin, size: size), display: true)
        panel.invalidateShadow()
        if !panel.isVisible {
            panel.alphaValue = 0
        }
        if makeKey {
            panel.makeKeyAndOrderFront(nil)
        } else {
            panel.orderFrontRegardless()
        }
        let target = panel
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.18
            target.animator().alphaValue = 1
        }
    }

    func makeKey() {
        panel.makeKeyAndOrderFront(nil)
    }

    func hide() {
        generation += 1
        let current = generation
        let target = panel
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.14
            target.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            guard let self, self.generation == current else { return }
            target.orderOut(nil)
        })
    }
}
