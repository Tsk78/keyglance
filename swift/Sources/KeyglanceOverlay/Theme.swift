import AppKit
import SwiftUI

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: alpha
        )
    }
}

struct Theme {
    var isDark: Bool
    /// When true the panel background is real macOS frosted glass (behind-window blur).
    var usesMaterial: Bool
    var backgroundTop: Color
    var backgroundBottom: Color
    var border: Color
    var keyTop: Color
    var keyBottom: Color
    var specialTop: Color
    var specialBottom: Color
    var keyStroke: Color
    var keyHighlight: Color
    var legend: Color
    var subLegend: Color
    var ghost: Color
    var accent: Color
    var shadow: Color
    /// Finger colours, indexed by `Finger.rawValue` (mirrored left/right).
    var fingers: [Color]

    func finger(_ f: Finger) -> Color { fingers[f.rawValue] }

    static func named(_ name: String) -> Theme {
        switch name {
        case "midnight": return .midnight
        case "paper": return .paper
        case "dusk": return .dusk
        case "matcha": return .matcha
        default: return .glass
        }
    }

    private static func fingerSet(_ pinky: UInt32, _ ring: UInt32, _ middle: UInt32, _ index: UInt32, _ thumb: UInt32) -> [Color] {
        [pinky, ring, middle, index, thumb, index, middle, ring, pinky].map { Color(hex: $0) }
    }

    static let glass = Theme(
        isDark: true, usesMaterial: true,
        backgroundTop: Color.white.opacity(0.07), backgroundBottom: Color.black.opacity(0.22),
        border: Color.white.opacity(0.16),
        keyTop: Color.white.opacity(0.15), keyBottom: Color.white.opacity(0.08),
        specialTop: Color.white.opacity(0.08), specialBottom: Color.white.opacity(0.04),
        keyStroke: Color.white.opacity(0.10), keyHighlight: Color.white.opacity(0.22),
        legend: Color.white.opacity(0.95), subLegend: Color.white.opacity(0.55), ghost: Color.white.opacity(0.32),
        accent: Color(hex: 0x8AD4FF), shadow: Color.black.opacity(0.35),
        fingers: fingerSet(0xFF8FA3, 0xFFC46B, 0x7EE0B5, 0x8AB8FF, 0xC9C9D6)
    )

    static let midnight = Theme(
        isDark: true, usesMaterial: false,
        backgroundTop: Color(hex: 0x1D2031), backgroundBottom: Color(hex: 0x0E1019),
        border: Color.white.opacity(0.08),
        keyTop: Color(hex: 0x2D3148), keyBottom: Color(hex: 0x232639),
        specialTop: Color(hex: 0x232639), specialBottom: Color(hex: 0x1C1F2F),
        keyStroke: Color.white.opacity(0.06), keyHighlight: Color.white.opacity(0.10),
        legend: Color(hex: 0xE9EBF8), subLegend: Color(hex: 0x8C90AD), ghost: Color(hex: 0x5D6185),
        accent: Color(hex: 0xA78BFA), shadow: Color.black.opacity(0.5),
        fingers: fingerSet(0xF38BA8, 0xFAB387, 0xA6E3A1, 0x89B4FA, 0x9399B2)
    )

    static let paper = Theme(
        isDark: false, usesMaterial: false,
        backgroundTop: Color(hex: 0xFAF8F3), backgroundBottom: Color(hex: 0xECE7DC),
        border: Color.black.opacity(0.08),
        keyTop: Color(hex: 0xFFFFFF), keyBottom: Color(hex: 0xF4F1EA),
        specialTop: Color(hex: 0xEFEBE2), specialBottom: Color(hex: 0xE6E1D6),
        keyStroke: Color.black.opacity(0.09), keyHighlight: Color.white.opacity(0.9),
        legend: Color(hex: 0x2A2A2E), subLegend: Color(hex: 0x7B7A80), ghost: Color(hex: 0xB0ADA6),
        accent: Color(hex: 0x2F6FEB), shadow: Color.black.opacity(0.13),
        fingers: fingerSet(0xE5607A, 0xE89B2F, 0x3FB27F, 0x4C84F0, 0x9A9AA6)
    )

    static let dusk = Theme(
        isDark: true, usesMaterial: false,
        backgroundTop: Color(hex: 0x2C1F33), backgroundBottom: Color(hex: 0x17111D),
        border: Color(hex: 0xF4A4C0, alpha: 0.15),
        keyTop: Color(hex: 0x3D2C45), keyBottom: Color(hex: 0x312338),
        specialTop: Color(hex: 0x30223A), specialBottom: Color(hex: 0x281C2F),
        keyStroke: Color.white.opacity(0.06), keyHighlight: Color(hex: 0xF4A4C0, alpha: 0.18),
        legend: Color(hex: 0xF7E4EE), subLegend: Color(hex: 0xB596AC), ghost: Color(hex: 0x7D6077),
        accent: Color(hex: 0xF4A4C0), shadow: Color.black.opacity(0.5),
        fingers: fingerSet(0xFF8FB1, 0xFFC18F, 0xB6E3A8, 0xA9B8FF, 0xA392A8)
    )

    static let matcha = Theme(
        isDark: false, usesMaterial: false,
        backgroundTop: Color(hex: 0xF1F6EF), backgroundBottom: Color(hex: 0xDCE8D9),
        border: Color(hex: 0x24372A, alpha: 0.10),
        keyTop: Color(hex: 0xFCFEFB), keyBottom: Color(hex: 0xEFF5ED),
        specialTop: Color(hex: 0xE6EFE3), specialBottom: Color(hex: 0xDCE7D8),
        keyStroke: Color(hex: 0x24372A, alpha: 0.10), keyHighlight: Color.white.opacity(0.9),
        legend: Color(hex: 0x203226), subLegend: Color(hex: 0x6C8270), ghost: Color(hex: 0xA6B6A8),
        accent: Color(hex: 0x2F9C66), shadow: Color(hex: 0x24372A, alpha: 0.14),
        fingers: fingerSet(0xE0708A, 0xDDA03A, 0x3AA876, 0x4F8CE0, 0x94A096)
    )
}
