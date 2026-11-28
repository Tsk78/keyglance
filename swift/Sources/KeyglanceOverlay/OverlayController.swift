import AppKit
import Carbon
import SwiftUI

/// A borderless panel that never takes focus, floats above everything (including full-screen apps)
/// and lets clicks pass through by default.
final class OverlayPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

final class OverlayController {
    private let config: Config
    private let theme: Theme
    private let state: OverlayState
    private var panel: OverlayPanel!
    private var ticker: Timer?
    private var signalSource: DispatchSourceSignal?
    private var remaining: Double
    private var lastTick = Date()
    private var dismissing = false

    init(config: Config) {
        self.config = config
        self.theme = Theme.named(config.theme)
        self.state = OverlayState(layout: LayoutReader.read(layoutId: config.layoutId, physicalOverride: config.physical))
        self.remaining = config.delay
    }

    func show() {
        let root = OverlayView(state: state, config: config, theme: theme, onTap: { [weak self] in self?.dismiss() })
        let hosting = NSHostingView(rootView: root)
        let size = hosting.fittingSize
        hosting.frame = NSRect(origin: .zero, size: size)

        panel = OverlayPanel(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.ignoresMouseEvents = config.clickThrough
        panel.hidesOnDeactivate = false
        panel.isMovable = false
        panel.contentView = hosting

        panel.setFrameOrigin(origin(for: size))
        panel.alphaValue = 0
        panel.orderFrontRegardless()

        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.18
            panel.animator().alphaValue = config.opacity
        }
        DispatchQueue.main.async { self.state.appeared = true }

        observeLayoutChanges()
        observeTermination()
        startTicker()
    }

    func dismiss() {
        guard !dismissing else { return }
        dismissing = true
        ticker?.invalidate()
        state.appeared = false
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.28
            panel.animator().alphaValue = 0
        }, completionHandler: {
            exit(0)
        })
    }

    // MARK: - Private

    private func origin(for size: NSSize) -> NSPoint {
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main ?? NSScreen.screens[0]
        let f = screen.visibleFrame
        let x = f.midX - size.width / 2
        switch config.position {
        case .center: return NSPoint(x: x, y: f.midY - size.height / 2)
        case .bottom: return NSPoint(x: x, y: f.minY + 24)
        case .top: return NSPoint(x: x, y: f.maxY - size.height - 12)
        }
    }

    private func startTicker() {
        lastTick = Date()
        ticker = Timer.scheduledTimer(withTimeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
            self?.tick()
        }
        RunLoop.main.add(ticker!, forMode: .common)
    }

    private func tick() {
        let now = Date()
        let dt = now.timeIntervalSince(lastTick)
        lastTick = now

        // Modifier layers: polling the global modifier state needs no extra permissions.
        if config.modifiers != .off {
            let flags = NSEvent.modifierFlags
            set(\.shift, flags.contains(.shift))
            set(\.option, flags.contains(.option))
            set(\.control, flags.contains(.control))
            set(\.command, flags.contains(.command))
        }

        guard config.dismiss == .fade else { return }
        // Hovering over the overlay (or holding a modifier) pauses the countdown.
        let hovering = panel.frame.insetBy(dx: 48, dy: 48).contains(NSEvent.mouseLocation)
        let holding = state.shift || state.option
        if hovering || holding {
            remaining = min(config.delay, remaining + dt * 4)
        } else {
            remaining -= dt
        }
        state.progress = remaining / config.delay
        if remaining <= 0 { dismiss() }
    }

    private func set(_ key: ReferenceWritableKeyPath<OverlayState, Bool>, _ value: Bool) {
        if state[keyPath: key] != value { state[keyPath: key] = value }
    }

    private func observeLayoutChanges() {
        guard config.layoutId == nil else { return }
        let name = Notification.Name(kTISNotifySelectedKeyboardInputSourceChanged as String)
        DistributedNotificationCenter.default().addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
            guard let self else { return }
            let layout = LayoutReader.read(layoutId: nil, physicalOverride: self.config.physical)
            withAnimation(.easeOut(duration: 0.2)) { self.state.layout = layout }
            self.remaining = self.config.delay
        }
    }

    /// The Raycast command sends SIGTERM to toggle the overlay off; fade out instead of vanishing.
    private func observeTermination() {
        signal(SIGTERM, SIG_IGN)
        let source = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
        source.setEventHandler { [weak self] in self?.dismiss() }
        source.resume()
        signalSource = source
    }
}
