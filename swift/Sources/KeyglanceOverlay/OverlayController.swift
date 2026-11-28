import AppKit
import Carbon
import SwiftUI

/// A borderless panel that never takes focus, floats above everything (including full-screen apps)
/// and lets clicks pass through by default.
final class OverlayPanel: NSPanel {
    /// Only practice mode takes keyboard focus; the glance overlay never steals it.
    var allowsKey = false
    override var canBecomeKey: Bool { allowsKey }
    override var canBecomeMain: Bool { false }
}

/// Accepts the first click even while the app is inactive, so the header switch works with one click.
final class FirstMouseHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

final class OverlayController {
    private var config: Config
    /// Where the Typing switch position is remembered between launches (passed by the Raycast command).
    var stateFile: String?
    /// Where the Raycast command writes the latest settings before asking a warm helper to show.
    var requestFile: String?
    private var theme: Theme
    private let state: OverlayState
    private var panel: OverlayPanel!
    private var hostingView: FirstMouseHostingView<OverlayView>!
    private var ticker: Timer?
    private var signalSources: [DispatchSourceSignal] = []
    private var remaining: Double
    private var lastTick = Date()
    private var keyMonitor: Any?
    private var firstKeystroke: Date?
    private var visible = false
    /// Bumped on every show/hide so a stale fade-out completion can't hide a freshly shown overlay.
    private var generation = 0
    private var idleExit: DispatchWorkItem?

    init(config: Config) {
        self.config = config
        self.theme = Theme.named(config.theme)
        self.state = OverlayState(layout: LayoutReader.read(layoutId: config.layoutId, physicalOverride: config.physical))
        self.remaining = config.delay
        self.state.practice = config.practice
    }

    /// First launch: build the window once, then show it.
    func start() {
        hostingView = FirstMouseHostingView(rootView: makeRoot())
        // Report an intrinsic size for measuring, but never resize the window on our behalf.
        hostingView.sizingOptions = [.intrinsicContentSize]
        hostingView.autoresizingMask = [.width, .height]
        Trace.mark("hosting view created")

        panel = OverlayPanel(
            contentRect: NSRect(x: 0, y: 0, width: 100, height: 100),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.hidesOnDeactivate = false
        panel.isMovable = false
        panel.isReleasedWhenClosed = false
        panel.contentView = hostingView

        startKeyMonitor()
        observeLayoutChanges()
        observeSignals()
        show(fresh: false)
    }

    /// Show the overlay. `fresh` re-reads the layout and rebuilds the view with the current config
    /// (used when a warm helper is woken up again).
    func show(fresh: Bool = true) {
        generation += 1
        idleExit?.cancel()
        visible = true

        if fresh {
            theme = Theme.named(config.theme)
            state.layout = LayoutReader.read(layoutId: config.layoutId, physicalOverride: config.physical)
            hostingView.rootView = makeRoot()
        }
        state.practice = config.practice
        state.text = ""
        state.keystrokes = 0
        state.wpm = 0
        state.pressed = []
        state.progress = 1
        state.appeared = false
        firstKeystroke = nil
        remaining = config.delay

        let size = measure()
        Trace.mark("measured")
        panel.setFrame(NSRect(origin: origin(for: size), size: size), display: false)
        panel.ignoresMouseEvents = config.clickThrough && !state.practice
        panel.allowsKey = state.practice
        panel.alphaValue = 0
        NSApp.unhideWithoutActivation()
        panel.orderFrontRegardless()
        Trace.mark("ordered front")
        DispatchQueue.main.async { Trace.mark("first runloop turn (drawn)") }
        if state.practice { focusPanel() }

        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.11
            panel.animator().alphaValue = config.opacity
        }
        DispatchQueue.main.async { self.state.appeared = true }
        startTicker()
    }

    /// Fade out and hide. The process stays warm (no timers running) so the next show is instant,
    /// until the keep-warm period runs out.
    func dismiss() {
        guard visible else { return }
        visible = false
        generation += 1
        let hideGeneration = generation
        ticker?.invalidate()
        ticker = nil
        state.appeared = false
        state.pressed.removeAll()
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.2
            panel.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            guard let self, self.generation == hideGeneration else { return }
            self.panel.orderOut(nil)
            if NSApp.isActive { NSApp.hide(nil) } // hand focus back to the app you were in
            self.scheduleIdleExit()
        })
    }

    /// Warm helper woken by the Raycast command: hide if showing, otherwise show with the latest settings.
    private func toggleFromRequest() {
        if visible {
            dismiss()
            return
        }
        if let requestFile, let data = FileManager.default.contents(atPath: requestFile),
           let newConfig = try? JSONDecoder().decode(Config.self, from: data) {
            config = newConfig
        }
        show()
    }

    private func scheduleIdleExit() {
        let minutes = config.keepWarm
        if minutes < 0 { return } // stay ready forever
        if minutes == 0 { exit(0) }
        let work = DispatchWorkItem { exit(0) }
        idleExit = work
        DispatchQueue.main.asyncAfter(deadline: .now() + minutes * 60, execute: work)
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

        // Click-through mode still lets you click the header (where the switch lives).
        if config.clickThrough && !state.practice {
            let f = panel.frame
            let header = NSRect(x: f.minX + 48, y: f.maxY - 48 - config.unit * 0.95, width: f.width - 96, height: config.unit * 0.95)
            let ignore = !header.contains(NSEvent.mouseLocation)
            if panel.ignoresMouseEvents != ignore { panel.ignoresMouseEvents = ignore }
        }

        if state.practice {
            updateWPM()
            // Once you start typing the pad stays open until Esc or the hotkey.
            if state.keystrokes > 0 { return }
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

    // MARK: Practice

    private func focusPanel() {
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKey()
    }

    /// Turn the typing pad on or off from the header switch.
    private func setPad(_ on: Bool) {
        guard on != state.practice else { return }
        withAnimation(.spring(response: 0.32, dampingFraction: 0.85)) { state.practice = on }
        remaining = config.delay
        state.progress = 1
        panel.allowsKey = on
        panel.ignoresMouseEvents = config.clickThrough && !on
        if on {
            focusPanel()
        } else {
            state.pressed.removeAll()
            panel.resignKey()
            NSApp.deactivate() // hand focus back to the app you were in
        }
        DispatchQueue.main.async { self.resizeToFit() }
        saveSwitchState(on)
    }

    private func saveSwitchState(_ on: Bool) {
        guard let stateFile else { return }
        var json: [String: Any] = ["practice": on]
        if let pref = config.padPref { json["pref"] = pref }
        if let data = try? JSONSerialization.data(withJSONObject: json) {
            try? data.write(to: URL(fileURLWithPath: stateFile), options: .atomic)
        }
    }

    private func makeRoot() -> OverlayView {
        OverlayView(
            state: state, config: config, theme: theme,
            onTap: { [weak self] in self?.dismiss() },
            onTogglePad: { [weak self] in self?.setPad(!(self?.state.practice ?? false)) }
        )
    }

    /// The hosting view only reports its intrinsic size (it doesn't drive the window), so measuring
    /// is a single layout pass of the real view.
    private func measure() -> NSSize {
        hostingView.fittingSize
    }

    private func resizeToFit() {
        let size = measure()
        var frame = panel.frame
        // Grow/shrink away from the screen edge the overlay is anchored to.
        if config.position != .bottom { frame.origin.y = frame.maxY - size.height }
        frame.size = size
        panel.setFrame(frame, display: true, animate: true)
    }

    private func startKeyMonitor() {
        // A local monitor only sees keys typed into our own window, so no Input Monitoring permission is needed.
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp]) { [weak self] event in
            guard let self else { return event }
            let code = event.keyCode
            if event.type == .keyUp {
                self.state.pressed.remove(code)
                return event
            }
            if code == 53 { // esc
                self.dismiss()
                return nil
            }
            if event.modifierFlags.contains(.command), event.charactersIgnoringModifiers == "k" {
                self.state.text = ""
                self.state.keystrokes = 0
                self.state.wpm = 0
                self.firstKeystroke = nil
                return nil
            }
            self.state.pressed.insert(code)
            if !event.isARepeat, !event.modifierFlags.contains(.command), self.isPrintable(event) {
                if self.firstKeystroke == nil { self.firstKeystroke = Date() }
                self.state.keystrokes += 1
            }
            return event
        }
        // Keys released while another app has focus never send keyUp to us.
        NotificationCenter.default.addObserver(forName: NSWindow.didResignKeyNotification, object: panel, queue: .main) { [weak self] _ in
            self?.state.pressed.removeAll()
        }
    }

    private func isPrintable(_ event: NSEvent) -> Bool {
        guard let chars = event.characters, !chars.isEmpty else { return false }
        return !chars.unicodeScalars.contains { CharacterSet.controlCharacters.contains($0) || (0xF700...0xF8FF).contains($0.value) }
    }

    private func updateWPM() {
        guard let start = firstKeystroke else { return }
        let minutes = Date().timeIntervalSince(start) / 60
        guard minutes > 0.05 else { return }
        let wpm = Int((Double(state.keystrokes) / 5 / minutes).rounded())
        if wpm != state.wpm { state.wpm = wpm }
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

    /// SIGUSR2: show/hide (sent by the Raycast command). SIGUSR1: flip the Typing switch.
    /// SIGTERM: fade out and quit.
    private func observeSignals() {
        func on(_ sig: Int32, _ handler: @escaping () -> Void) {
            signal(sig, SIG_IGN)
            let source = DispatchSource.makeSignalSource(signal: sig, queue: .main)
            source.setEventHandler(handler: handler)
            source.resume()
            signalSources.append(source)
        }
        on(SIGUSR2) { [weak self] in self?.toggleFromRequest() }
        on(SIGUSR1) { [weak self] in
            guard let self, self.visible else { return }
            self.setPad(!self.state.practice)
        }
        on(SIGTERM) { [weak self] in
            guard let self else { exit(0) }
            if self.visible {
                self.config.keepWarm = 0 // quit once the fade-out finishes
                self.dismiss()
            } else {
                exit(0)
            }
        }
    }
}
