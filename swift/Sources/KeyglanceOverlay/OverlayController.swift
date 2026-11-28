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
    private let config: Config
    /// Where the Typing switch position is remembered between launches (passed by the Raycast command).
    var stateFile: String?
    private let theme: Theme
    private let state: OverlayState
    private var panel: OverlayPanel!
    private var ticker: Timer?
    private var signalSource: DispatchSourceSignal?
    private var toggleSource: DispatchSourceSignal?
    private var remaining: Double
    private var lastTick = Date()
    private var dismissing = false
    private var keyMonitor: Any?
    private var firstKeystroke: Date?
    private var hosting: NSView!

    init(config: Config) {
        self.config = config
        self.theme = Theme.named(config.theme)
        self.state = OverlayState(layout: LayoutReader.read(layoutId: config.layoutId, physicalOverride: config.physical))
        self.remaining = config.delay
        self.state.practice = config.practice
    }

    func show() {
        let hostingView = FirstMouseHostingView(rootView: makeRoot())
        hostingView.sizingOptions = [] // we size the panel ourselves when the pad is toggled
        let size = measure()
        hostingView.frame = NSRect(origin: .zero, size: size)
        hosting = hostingView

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
        panel.ignoresMouseEvents = config.clickThrough && !config.practice
        panel.allowsKey = config.practice
        hosting.autoresizingMask = [.width, .height]
        panel.hidesOnDeactivate = false
        panel.isMovable = false
        panel.contentView = hosting

        panel.setFrameOrigin(origin(for: size))
        panel.alphaValue = 0
        panel.orderFrontRegardless()
        startKeyMonitor()
        if state.practice { focusPanel() }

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

    /// The displayed hosting view has automatic sizing turned off (its fittingSize is then zero),
    /// so measure the content with a throwaway view that uses default sizing.
    private func measure() -> NSSize {
        NSHostingView(rootView: makeRoot()).fittingSize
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

    /// The Raycast command sends SIGTERM to toggle the overlay off; fade out instead of vanishing.
    private func observeTermination() {
        signal(SIGTERM, SIG_IGN)
        let source = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
        source.setEventHandler { [weak self] in self?.dismiss() }
        source.resume()
        signalSource = source

        // SIGUSR1 flips the Typing switch (handy for scripting and tests).
        signal(SIGUSR1, SIG_IGN)
        let toggle = DispatchSource.makeSignalSource(signal: SIGUSR1, queue: .main)
        toggle.setEventHandler { [weak self] in
            guard let self else { return }
            self.setPad(!self.state.practice)
        }
        toggle.resume()
        toggleSource = toggle
    }
}
