import AppKit
import SwiftUI

final class FloatingPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    init(contentRect: NSRect) {
        super.init(
            contentRect: contentRect,
            styleMask: [.nonactivatingPanel, .fullSizeContentView, .borderless],
            backing: .buffered,
            defer: false
        )

        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        isMovableByWindowBackground = true
        hidesOnDeactivate = false
        animationBehavior = .utilityWindow
        isReleasedWhenClosed = false
    }
}

private final class EventMonitorToken: @unchecked Sendable {
    private var monitor: Any?

    init(_ monitor: Any?) {
        self.monitor = monitor
    }

    func invalidate() {
        if let monitor {
            NSEvent.removeMonitor(monitor)
            self.monitor = nil
        }
    }

    deinit {
        invalidate()
    }
}

@MainActor
final class FloatingPanelController {
    static func panelSize(for mode: ViewMode) -> CGSize {
        switch mode {
        case .full:
            return CGSize(width: 360, height: 480)
        case .compact:
            return CGSize(width: 580, height: 372)
        }
    }

    private let workspace: WorkspaceProviding
    private let panel: FloatingPanel
    private var globalClickMonitor: EventMonitorToken?
    private var localKeyMonitor: EventMonitorToken?

    private(set) var previousApp: RunningAppInfo?
    private(set) var currentMode: ViewMode = .full

    var isVisible: Bool {
        panel.isVisible
    }

    /// Return `true` from this closure to consume the key event and prevent it from reaching the text field.
    var onKeyEvent: ((NSEvent) -> Bool)?
    var onVisibilityChanged: ((Bool) -> Void)?

    init(workspace: WorkspaceProviding = SystemWorkspaceAdapter()) {
        self.workspace = workspace
        let initialSize = Self.panelSize(for: .full)
        self.panel = FloatingPanel(contentRect: NSRect(origin: .zero, size: initialSize))
    }

    func setContentView<Content: View>(_ view: Content) {
        let hostingView = NSHostingView(rootView: view)
        hostingView.wantsLayer = true
        hostingView.layer?.backgroundColor = NSColor.clear.cgColor
        panel.contentView = hostingView
    }

    func show(mode: ViewMode) {
        currentMode = mode
        if !panel.isVisible {
            let frontmost = workspace.frontmostAppInfo
            if frontmost?.bundleID != AppConstants.bundleID {
                previousApp = frontmost
            }
        }

        let mouseLocation = NSEvent.mouseLocation
        let targetScreen = NSScreen.screens.first(where: { NSMouseInRect(mouseLocation, $0.frame, false) })
            ?? NSScreen.main
            ?? NSScreen.screens.first
        let visibleFrame = targetScreen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)

        let targetFrame = PanelPositioner.frame(
            panelSize: Self.panelSize(for: mode),
            mode: mode,
            mouseLocation: mouseLocation,
            screenVisibleFrame: visibleFrame
        )

        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        panel.setFrame(targetFrame, display: true)
        panel.invalidateShadow()

        if !panel.isVisible && !reduceMotion {
            panel.alphaValue = 0
            panel.orderFrontRegardless()
            panel.makeKey()
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.12
                context.timingFunction = CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)
                panel.animator().alphaValue = 1
            }
        } else {
            panel.alphaValue = 1
            panel.orderFrontRegardless()
            panel.makeKey()
        }

        installEventMonitors()
        onVisibilityChanged?(true)
    }

    func hide() {
        removeEventMonitors()
        guard panel.isVisible else { return }
        panel.orderOut(nil)
        panel.alphaValue = 1
        onVisibilityChanged?(false)
    }

    func toggle(mode: ViewMode) {
        if panel.isVisible {
            hide()
        } else {
            show(mode: mode)
        }
    }

    func resize(for mode: ViewMode, animated: Bool = true) {
        currentMode = mode
        let targetSize = Self.panelSize(for: mode)
        let screen = panel.screen ?? NSScreen.main ?? NSScreen.screens.first
        let visibleFrame = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)

        let referencePoint: CGPoint
        if mode == .full {
            // Keep anchored cleanly near current horizontal center & top edge when expanding from compact
            referencePoint = CGPoint(x: panel.frame.midX, y: panel.frame.maxY)
        } else {
            referencePoint = NSEvent.mouseLocation
        }

        let targetFrame = PanelPositioner.frame(
            panelSize: targetSize,
            mode: mode,
            mouseLocation: referencePoint,
            screenVisibleFrame: visibleFrame
        )

        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        if animated && panel.isVisible && !reduceMotion {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.24
                context.timingFunction = CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)
                context.allowsImplicitAnimation = true
                panel.animator().setFrame(targetFrame, display: true)
            } completionHandler: { [weak self] in
                Task { @MainActor [weak self] in
                    self?.panel.invalidateShadow()
                }
            }
        } else {
            panel.setFrame(targetFrame, display: true)
            panel.invalidateShadow()
        }
    }

    private func installEventMonitors() {
        removeEventMonitors()

        let globalToken = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.panel.isVisible else { return }
                let clickLocation = NSEvent.mouseLocation
                if !self.panel.frame.contains(clickLocation) {
                    self.hide()
                }
            }
        }
        globalClickMonitor = EventMonitorToken(globalToken)

        let localToken = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, self.panel.isVisible else { return event }
            if self.onKeyEvent?(event) == true {
                return nil
            }
            return event
        }
        localKeyMonitor = EventMonitorToken(localToken)
    }

    private func removeEventMonitors() {
        globalClickMonitor?.invalidate()
        globalClickMonitor = nil
        localKeyMonitor?.invalidate()
        localKeyMonitor = nil
    }
}
