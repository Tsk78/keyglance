import AppKit
import SwiftUI

final class OverlayState: ObservableObject {
    @Published var layout: LayoutSnapshot
    @Published var shift = false
    @Published var option = false
    @Published var control = false
    @Published var command = false
    /// Remaining time before auto-hide, 1 → 0.
    @Published var progress: Double = 1
    @Published var appeared = false

    // Practice mode
    /// Key codes currently held down (lit up on the keyboard).
    @Published var pressed: Set<UInt16> = []
    @Published var text = ""
    @Published var keystrokes = 0
    /// Whether the typing pad is showing (starts from the setting, flipped by the header switch).
    @Published var practice = false
    @Published var wpm = 0

    init(layout: LayoutSnapshot) { self.layout = layout }
}

extension View {
    @ViewBuilder func `if`<V: View>(_ condition: Bool, _ transform: (Self) -> V) -> some View {
        if condition { transform(self) } else { self }
    }
}

// MARK: - Root

struct OverlayView: View {
    @ObservedObject var state: OverlayState
    let config: Config
    let theme: Theme
    var snapshot = false
    var onTap: () -> Void = {}
    var onTogglePad: () -> Void = {}

    private var unit: CGFloat { config.unit }
    private var gap: CGFloat { (unit * 0.11).rounded() }
    private var corner: CGFloat { unit * 0.5 }

    var body: some View {
        VStack(alignment: .leading, spacing: unit * 0.3) {
            header
            if state.practice {
                PracticeField(state: state, theme: theme, unit: unit, snapshot: snapshot)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
            VStack(spacing: gap) {
                ForEach(Array(KeyboardGeometry.rows(for: state.layout.physical).enumerated()), id: \.offset) { _, row in
                    HStack(spacing: gap) {
                        ForEach(Array(row.enumerated()), id: \.offset) { _, key in
                            KeycapView(def: key, state: state, config: config, theme: theme, unit: unit, gap: gap)
                        }
                    }
                }
            }
            footer
        }
        .padding(.horizontal, unit * 0.42)
        .padding(.top, unit * 0.36)
        .padding(.bottom, unit * 0.3)
        .background(background)
        .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: corner, style: .continuous)
                .strokeBorder(theme.border, lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(theme.isDark ? 0.45 : 0.18), radius: 30, y: 14)
        .scaleEffect(state.appeared ? 1 : 0.94)
        .opacity(state.appeared ? 1 : 0)
        .animation(.spring(response: 0.38, dampingFraction: 0.8), value: state.appeared)
        .padding(48) // room for the soft shadow inside the transparent window
        .environment(\.colorScheme, theme.isDark ? .dark : .light)
        .if(!state.practice) { view in
            view.contentShape(Rectangle()).onTapGesture(perform: onTap)
        }
    }

    @ViewBuilder private var background: some View {
        let tint = LinearGradient(colors: [theme.backgroundTop, theme.backgroundBottom], startPoint: .top, endPoint: .bottom)
        if theme.usesMaterial && !snapshot {
            ZStack {
                VisualEffectBackground()
                tint
            }
        } else if theme.usesMaterial {
            // Static renders can't capture live blur; approximate the glass look.
            ZStack {
                LinearGradient(colors: [Color(hex: 0x3A3F55), Color(hex: 0x1E2130)], startPoint: .topLeading, endPoint: .bottomTrailing)
                tint
            }
        } else {
            tint
        }
    }

    // MARK: Header

    private var activeLayer: String? {
        switch (state.shift, state.option) {
        case (true, true): return "⇧⌥  Shift + Option layer"
        case (true, false): return "⇧  Shift layer"
        case (false, true): return "⌥  Option layer"
        default: return nil
        }
    }

    private var header: some View {
        HStack(spacing: unit * 0.18) {
            Image(systemName: "keyboard")
                .font(.system(size: unit * 0.3, weight: .semibold))
                .foregroundColor(theme.accent)
            Text(state.layout.name)
                .font(.system(size: unit * 0.32, weight: .semibold, design: .rounded))
                .foregroundColor(theme.legend)
            chip(state.layout.physical.display, color: theme.subLegend)
            Spacer(minLength: unit)
            if config.modifiers == .live {
                if let layer = activeLayer {
                    chip(layer, color: theme.accent, filled: true)
                        .transition(.opacity.combined(with: .scale(scale: 0.9)))
                } else {
                    Text("hold ⇧ or ⌥ to see layers")
                        .font(.system(size: unit * 0.22, weight: .medium, design: .rounded))
                        .foregroundColor(theme.subLegend)
                        .transition(.opacity)
                }
            }
            padSwitch
        }
        .animation(.easeOut(duration: 0.15), value: activeLayer)
        .padding(.horizontal, unit * 0.06)
    }

    /// Header switch that shows/hides the typing pad live.
    private var padSwitch: some View {
        let on = state.practice
        let trackW = unit * 0.68, trackH = unit * 0.38, knob = trackH - 4
        return Button(action: onTogglePad) {
            HStack(spacing: unit * 0.14) {
                Image(systemName: "character.cursor.ibeam")
                    .font(.system(size: unit * 0.22, weight: .semibold))
                Text("Typing")
                    .font(.system(size: unit * 0.22, weight: .semibold, design: .rounded))
                ZStack(alignment: on ? .trailing : .leading) {
                    Capsule()
                        .fill(on ? theme.accent.opacity(0.9) : theme.subLegend.opacity(0.25))
                    Capsule()
                        .strokeBorder(on ? Color.clear : theme.subLegend.opacity(0.35), lineWidth: 0.75)
                    Circle()
                        .fill(Color.white)
                        .shadow(color: Color.black.opacity(0.25), radius: 1.5, y: 1)
                        .frame(width: knob, height: knob)
                        .padding(2)
                }
                .frame(width: trackW, height: trackH)
            }
            .foregroundColor(on ? theme.accent : theme.subLegend)
            .padding(.leading, unit * 0.16)
            .padding(.trailing, unit * 0.07)
            .padding(.vertical, unit * 0.06)
            .background(Capsule().fill(theme.subLegend.opacity(0.08)))
            .contentShape(Capsule())
            .animation(.spring(response: 0.25, dampingFraction: 0.75), value: on)
        }
        .buttonStyle(.plain)
        .help(on ? "Hide the typing pad" : "Show a typing pad that lights up keys as you type")
    }

    private func chip(_ text: String, color: Color, filled: Bool = false) -> some View {
        Text(text)
            .font(.system(size: unit * 0.2, weight: .semibold, design: .rounded))
            .foregroundColor(color)
            .padding(.horizontal, unit * 0.14)
            .padding(.vertical, unit * 0.05)
            .background(Capsule().fill(color.opacity(filled ? 0.18 : 0.1)))
            .overlay(Capsule().strokeBorder(color.opacity(0.3), lineWidth: 0.75))
    }

    // MARK: Footer

    private var footer: some View {
        HStack(spacing: unit * 0.3) {
            if config.fingers {
                HStack(spacing: unit * 0.16) {
                    legendDot(.leftPinky, "pinky")
                    legendDot(.leftRing, "ring")
                    legendDot(.leftMiddle, "middle")
                    legendDot(.leftIndex, "index")
                    legendDot(.thumb, "thumb")
                }
            }
            if config.ghost {
                HStack(spacing: unit * 0.08) {
                    Text("Q")
                        .font(.system(size: unit * 0.2, weight: .medium, design: .monospaced))
                        .foregroundColor(theme.ghost)
                    footerText("= QWERTY position")
                }
            }
            Spacer()
            if state.practice && state.keystrokes > 0 {
                HStack(spacing: unit * 0.22) {
                    stat("\(state.wpm)", "wpm")
                    stat("\(state.keystrokes)", "keys")
                    footerText("⌘K clear · esc close")
                }
            } else if config.dismiss == .fade {
                Capsule()
                    .fill(theme.subLegend.opacity(0.18))
                    .frame(width: unit * 2.2, height: 3)
                    .overlay(alignment: .leading) {
                        Capsule()
                            .fill(theme.accent.opacity(0.8))
                            .frame(width: unit * 2.2 * max(0, min(1, state.progress)), height: 3)
                    }
            } else {
                footerText(state.practice ? "esc to close" : "run again to hide")
            }
        }
        .padding(.horizontal, unit * 0.06)
    }

    private func stat(_ value: String, _ label: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: unit * 0.05) {
            Text(value)
                .font(.system(size: unit * 0.26, weight: .semibold, design: .rounded).monospacedDigit())
                .foregroundColor(theme.accent)
            footerText(label)
        }
    }

    private func legendDot(_ finger: Finger, _ label: String) -> some View {
        HStack(spacing: unit * 0.06) {
            Circle().fill(theme.finger(finger)).frame(width: unit * 0.13, height: unit * 0.13)
            footerText(label)
        }
    }

    private func footerText(_ text: String) -> some View {
        Text(text)
            .font(.system(size: unit * 0.2, weight: .medium, design: .rounded))
            .foregroundColor(theme.subLegend)
    }
}

// MARK: - Keycap

struct KeycapView: View {
    let def: KeyDef
    @ObservedObject var state: OverlayState
    let config: Config
    let theme: Theme
    let unit: CGFloat
    let gap: CGFloat

    private var width: CGFloat { def.width * unit - gap }
    private var height: CGFloat { unit - gap }
    private var radius: CGFloat { unit * 0.17 }

    var body: some View {
        switch def.kind {
        case .arrows:
            arrows
        case .isoReturnTop:
            // Drawn by the stub below as one continuous L-shaped key.
            Color.clear.frame(width: width, height: height)
        case .returnStub:
            Color.clear
                .frame(width: width, height: height)
                .overlay(alignment: .bottomTrailing) { isoReturn }
        default:
            cap(width: width, height: height, special: isSpecial, active: modifierActive) { content }
        }
    }

    private var isSpecial: Bool {
        if case .char = def.kind { return false }
        return true
    }

    private var modifierActive: Bool {
        guard case let .special(_, _, mod?) = def.kind else { return false }
        switch mod {
        case .shift: return state.shift
        case .option: return state.option
        case .control: return state.control
        case .command: return state.command
        }
    }

    // MARK: Cap body

    private func cap<Content: View>(width: CGFloat, height: CGFloat, special: Bool, active: Bool,
                                    pressCode: UInt16? = nil,
                                    @ViewBuilder content: () -> Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let fingerColor = config.fingers ? def.finger.map(theme.finger) : nil
        let home = config.homeRow && def.keyCode.map(KeyboardGeometry.homeRowCodes.contains) == true
        let code = pressCode ?? def.pressCode
        let isPressed = code.map(state.pressed.contains) ?? false
        let glow = fingerColor ?? theme.accent

        return ZStack {
            shape.fill(LinearGradient(
                colors: special ? [theme.specialTop, theme.specialBottom] : [theme.keyTop, theme.keyBottom],
                startPoint: .top, endPoint: .bottom
            ))
            if let fingerColor {
                shape.fill(fingerColor.opacity(theme.isDark ? 0.13 : 0.12))
            }
            if active {
                shape.fill(theme.accent.opacity(0.28))
            }
            if isPressed {
                shape.fill(glow.opacity(theme.isDark ? 0.55 : 0.42))
            }
            shape.strokeBorder(
                LinearGradient(colors: [theme.keyHighlight, .clear], startPoint: .top, endPoint: .center),
                lineWidth: 1
            )
            shape.strokeBorder(
                isPressed ? glow : active ? theme.accent : (home ? theme.accent.opacity(0.45) : theme.keyStroke),
                lineWidth: isPressed ? 1.75 : active || home ? 1.25 : 0.75
            )
            if let fingerColor, def.keyCode != 49 {
                VStack {
                    Spacer()
                    Capsule()
                        .fill(fingerColor.opacity(0.9))
                        .frame(width: width * (def.width > 1 ? 0.2 : 0.34), height: max(2, unit * 0.05))
                        .padding(.bottom, unit * 0.07)
                }
            }
            content()
        }
        .frame(width: width, height: height)
        .shadow(color: isPressed ? glow.opacity(0.8) : theme.shadow, radius: isPressed ? 10 : 1.2, y: isPressed ? 0 : 1.2)
        .scaleEffect(isPressed ? 0.92 : 1)
        .animation(.easeOut(duration: 0.12), value: active)
        // Snap down on press, ease back out on release so fast typing leaves a short trail.
        .animation(isPressed ? .spring(response: 0.12, dampingFraction: 0.6) : .easeOut(duration: 0.35), value: isPressed)
    }

    // MARK: Content

    @ViewBuilder private var content: some View {
        switch def.kind {
        case let .char(code):
            charContent(code)
        case let .special(symbol, caption, _):
            VStack(spacing: unit * 0.02) {
                Text(symbol)
                    .font(.system(size: unit * (symbol.count > 1 ? 0.22 : 0.27), weight: .medium, design: .rounded))
                    .foregroundColor(modifierActive ? theme.accent : theme.legend.opacity(0.8))
                if !caption.isEmpty && def.width > 1 {
                    Text(caption)
                        .font(.system(size: unit * 0.16, weight: .medium, design: .rounded))
                        .foregroundColor(theme.subLegend)
                }
            }
        default:
            EmptyView()
        }
    }

    private func pretty(_ s: String) -> String {
        switch s {
        case " ", "\u{00A0}": return "␣"
        default: return s
        }
    }

    private func mainLabel(_ l: KeyLabels) -> String {
        if config.modifiers == .live {
            switch (state.shift, state.option) {
            case (true, true): return l.shiftOption
            case (true, false): return l.shift
            case (false, true): return l.option
            default: break
            }
        }
        // Show letters in capitals like a real keycap.
        if l.base.count == 1, l.base.lowercased() == l.base, l.base.uppercased() == l.shift, l.base != l.shift {
            return l.shift
        }
        return l.base
    }

    @ViewBuilder private func charContent(_ code: UInt16) -> some View {
        let l = state.layout.labels[code] ?? KeyLabels()
        if code == 49 {
            Text(state.layout.name.lowercased())
                .font(.system(size: unit * 0.17, weight: .medium, design: .rounded))
                .foregroundColor(theme.ghost)
        } else {
            let main = mainLabel(l)
            let showCorners = config.modifiers == .corners
            let shiftCorner = (l.shift != l.base.uppercased() && l.shift != main) ? l.shift : ""
            let ghostLetter = KeyboardGeometry.qwerty[code] ?? ""
            let showGhost = config.ghost && !ghostLetter.isEmpty
                && ghostLetter.uppercased() != l.base.uppercased()
            let bump = config.homeRow && KeyboardGeometry.bumpCodes.contains(code)

            ZStack {
                Text(pretty(main))
                    .font(.system(size: unit * 0.36, weight: .medium, design: .rounded))
                    .foregroundColor(theme.legend)
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
                    .padding(.horizontal, 2)
                    .id(main)
                    .transition(.opacity.combined(with: .scale(scale: 0.8)))

                if bump {
                    Capsule()
                        .fill(theme.legend.opacity(0.45))
                        .frame(width: unit * 0.16, height: 1.5)
                        .offset(y: unit * 0.23)
                }

                if showCorners && !shiftCorner.isEmpty {
                    corner(pretty(shiftCorner), .topLeading, theme.subLegend)
                }
                if showCorners && !l.option.isEmpty {
                    corner(pretty(l.option), .topTrailing, theme.accent.opacity(0.9))
                }
                if showGhost {
                    corner(ghostLetter.uppercased(), .bottomLeading, theme.ghost, mono: true)
                }
            }
            .animation(.easeOut(duration: 0.14), value: main)
        }
    }

    private func corner(_ text: String, _ alignment: Alignment, _ color: Color, mono: Bool = false) -> some View {
        Text(text)
            .font(.system(size: unit * 0.18, weight: .medium, design: mono ? .monospaced : .rounded))
            .foregroundColor(color)
            .lineLimit(1)
            .padding(.horizontal, unit * 0.09)
            .padding(.vertical, unit * 0.06)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: alignment)
    }

    // MARK: ISO return

    private var isoReturn: some View {
        let topWidth = 1.5 * unit - gap
        let total = 2 * unit - gap
        let shape = ZStack(alignment: .topTrailing) {
            RoundedRectangle(cornerRadius: radius, style: .continuous).frame(width: topWidth, height: height)
            RoundedRectangle(cornerRadius: radius, style: .continuous).frame(width: width, height: total)
        }
        .frame(width: topWidth, height: total, alignment: .topTrailing)

        return ZStack(alignment: .top) {
            LinearGradient(colors: [theme.specialTop, theme.specialBottom], startPoint: .top, endPoint: .bottom)
                .mask(shape)
            LinearGradient(colors: [theme.keyHighlight.opacity(0.6), .clear], startPoint: .top, endPoint: .init(x: 0.5, y: 0.08))
                .mask(shape)
            theme.accent.opacity(state.pressed.contains(36) ? 0.5 : 0)
                .mask(shape)
                .animation(.easeOut(duration: 0.3), value: state.pressed.contains(36))
            VStack(spacing: unit * 0.02) {
                Text("⏎")
                    .font(.system(size: unit * 0.27, weight: .medium, design: .rounded))
                    .foregroundColor(theme.legend.opacity(0.8))
                Text("return")
                    .font(.system(size: unit * 0.16, weight: .medium, design: .rounded))
                    .foregroundColor(theme.subLegend)
            }
            .frame(height: height)
        }
        .frame(width: topWidth, height: total)
        .shadow(color: theme.shadow, radius: 1.2, y: 1.2)
    }

    // MARK: Arrow cluster

    private var arrows: some View {
        let w = unit - gap
        let half = (height - gap / 2) / 2
        func small(_ s: String, _ code: UInt16) -> some View {
            cap(width: w, height: half, special: true, active: false, pressCode: code) {
                Text(s)
                    .font(.system(size: unit * 0.16, weight: .semibold))
                    .foregroundColor(theme.legend.opacity(0.7))
            }
        }
        return HStack(alignment: .bottom, spacing: gap) {
            small("◀", 123)
            VStack(spacing: gap / 2) {
                small("▲", 126)
                small("▼", 125)
            }
            small("▶", 124)
        }
        .frame(width: width, height: height, alignment: .bottom)
    }
}

// MARK: - Frosted glass

struct VisualEffectBackground: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .hudWindow
        view.blendingMode = .behindWindow
        view.state = .active
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}

// MARK: - Practice input

struct PracticeField: View {
    @ObservedObject var state: OverlayState
    let theme: Theme
    let unit: CGFloat
    var snapshot = false
    @FocusState private var focused: Bool

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: unit * 0.24, style: .continuous)
        HStack(alignment: .top, spacing: unit * 0.2) {
            Image(systemName: "character.cursor.ibeam")
                .font(.system(size: unit * 0.3, weight: .medium))
                .foregroundColor(focused || snapshot ? theme.accent : theme.subLegend)
                .padding(.top, unit * 0.06)
            if snapshot {
                // ImageRenderer can't draw AppKit-backed text fields; show static text with a caret.
                (Text(state.text).foregroundColor(theme.legend) + Text("|").foregroundColor(theme.accent))
                    .font(.system(size: unit * 0.38, weight: .regular, design: .rounded))
                    .lineLimit(2, reservesSpace: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                TextField(
                    "",
                    text: $state.text,
                    prompt: Text("Start typing to practise — keys light up as you press them").foregroundColor(theme.ghost),
                    axis: .vertical
                )
                .textFieldStyle(.plain)
                .font(.system(size: unit * 0.38, weight: .regular, design: .rounded))
                .foregroundColor(theme.legend)
                .tint(theme.accent)
                .lineLimit(2, reservesSpace: true)
                .focused($focused)
            }
        }
        .padding(.horizontal, unit * 0.28)
        .padding(.vertical, unit * 0.2)
        .background(shape.fill(theme.isDark ? Color.black.opacity(0.22) : Color.white.opacity(0.7)))
        .overlay(shape.strokeBorder(focused || snapshot ? theme.accent.opacity(0.55) : theme.keyStroke, lineWidth: 1))
        .onAppear {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { focused = true }
        }
    }
}
