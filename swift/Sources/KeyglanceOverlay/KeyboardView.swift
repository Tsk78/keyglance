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

    init(layout: LayoutSnapshot) { self.layout = layout }
}

// MARK: - Root

struct OverlayView: View {
    @ObservedObject var state: OverlayState
    let config: Config
    let theme: Theme
    var snapshot = false
    var onTap: () -> Void = {}

    private var unit: CGFloat { config.unit }
    private var gap: CGFloat { (unit * 0.11).rounded() }
    private var corner: CGFloat { unit * 0.5 }

    var body: some View {
        VStack(alignment: .leading, spacing: unit * 0.3) {
            header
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
        .contentShape(Rectangle())
        .onTapGesture(perform: onTap)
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
        }
        .animation(.easeOut(duration: 0.15), value: activeLayer)
        .padding(.horizontal, unit * 0.06)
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
            if config.dismiss == .fade {
                Capsule()
                    .fill(theme.subLegend.opacity(0.18))
                    .frame(width: unit * 2.2, height: 3)
                    .overlay(alignment: .leading) {
                        Capsule()
                            .fill(theme.accent.opacity(0.8))
                            .frame(width: unit * 2.2 * max(0, min(1, state.progress)), height: 3)
                    }
            } else {
                footerText("run again to hide")
            }
        }
        .padding(.horizontal, unit * 0.06)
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
                                    @ViewBuilder content: () -> Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let fingerColor = config.fingers ? def.finger.map(theme.finger) : nil
        let home = config.homeRow && def.keyCode.map(KeyboardGeometry.homeRowCodes.contains) == true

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
            shape.strokeBorder(
                LinearGradient(colors: [theme.keyHighlight, .clear], startPoint: .top, endPoint: .center),
                lineWidth: 1
            )
            shape.strokeBorder(
                active ? theme.accent : (home ? theme.accent.opacity(0.45) : theme.keyStroke),
                lineWidth: active || home ? 1.25 : 0.75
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
        .shadow(color: theme.shadow, radius: 1.2, y: 1.2)
        .animation(.easeOut(duration: 0.12), value: active)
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
        func small(_ s: String) -> some View {
            cap(width: w, height: half, special: true, active: false) {
                Text(s)
                    .font(.system(size: unit * 0.16, weight: .semibold))
                    .foregroundColor(theme.legend.opacity(0.7))
            }
        }
        return HStack(alignment: .bottom, spacing: gap) {
            small("◀")
            VStack(spacing: gap / 2) {
                small("▲")
                small("▼")
            }
            small("▶")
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
