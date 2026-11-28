import CoreGraphics

enum PhysicalLayout: String {
    case ansi, iso, jis

    var display: String {
        switch self {
        case .ansi: return "ANSI"
        case .iso: return "ISO"
        case .jis: return "JIS"
        }
    }
}

/// Which finger is responsible for a key in standard touch typing.
/// Mapped by *physical position* (virtual key code), so it is correct for any layout.
enum Finger: Int, CaseIterable {
    case leftPinky, leftRing, leftMiddle, leftIndex, thumb, rightIndex, rightMiddle, rightRing, rightPinky
}

enum ModifierKey { case shift, control, option, command }

enum KeyKind {
    case char(UInt16)
    case special(symbol: String, caption: String, modifier: ModifierKey?)
    case isoReturnTop
    case returnStub
    case arrows
}

struct KeyDef {
    let kind: KeyKind
    let width: CGFloat
    /// Virtual key code for non-character keys, used to light them up when pressed.
    var code: UInt16? = nil

    var keyCode: UInt16? {
        if case let .char(code) = kind { return code }
        return nil
    }

    /// The key code that lights this key up in practice mode.
    var pressCode: UInt16? {
        switch kind {
        case .isoReturnTop, .returnStub: return 36
        default: return keyCode ?? code
        }
    }

    var finger: Finger? {
        guard let code = keyCode else { return nil }
        return KeyboardGeometry.fingers[code]
    }
}

enum KeyboardGeometry {
    /// Every row is exactly 15 key units wide.
    static func rows(for physical: PhysicalLayout) -> [[KeyDef]] {
        func c(_ code: UInt16, _ w: CGFloat = 1) -> KeyDef { KeyDef(kind: .char(code), width: w) }
        func s(_ symbol: String, _ caption: String, _ w: CGFloat, _ mod: ModifierKey? = nil, code: UInt16? = nil) -> KeyDef {
            KeyDef(kind: .special(symbol: symbol, caption: caption, modifier: mod), width: w, code: code)
        }

        let iso = physical == .iso
        let digits: [UInt16] = [18, 19, 20, 21, 23, 22, 26, 28, 25, 29, 27, 24]
        let top: [UInt16] = [12, 13, 14, 15, 17, 16, 32, 34, 31, 35, 33, 30]
        let home: [UInt16] = [0, 1, 2, 3, 5, 4, 38, 40, 37, 41, 39]
        let bottom: [UInt16] = [6, 7, 8, 9, 11, 45, 46, 43, 47, 44]

        let numberRow = [c(iso ? 10 : 50)] + digits.map { c($0) } + [s("⌫", "delete", 2, code: 51)]
        let topRow = [s("⇥", "tab", 1.5, code: 48)] + top.map { c($0) } + (iso ? [KeyDef(kind: .isoReturnTop, width: 1.5)] : [c(42, 1.5)])
        let homeRow = [s("⇪", "caps lock", 1.75, code: 57)] + home.map { c($0) }
            + (iso ? [c(42), KeyDef(kind: .returnStub, width: 1.25)] : [s("⏎", "return", 2.25, code: 36)])
        let bottomRow = (iso ? [s("⇧", "shift", 1.25, .shift), c(50)] : [s("⇧", "shift", 2.25, .shift)])
            + bottom.map { c($0) } + [s("⇧", "shift", 2.75, .shift)]
        let spaceRow: [KeyDef] = [
            s("fn", "", 1),
            s("⌃", "control", 1, .control),
            s("⌥", "option", 1, .option),
            s("⌘", "command", 1.25, .command),
            c(49, 5.5),
            s("⌘", "command", 1.25, .command),
            s("⌥", "option", 1, .option),
            KeyDef(kind: .arrows, width: 3),
        ]
        return [numberRow, topRow, homeRow, bottomRow, spaceRow]
    }

    static let homeRowCodes: Set<UInt16> = [0, 1, 2, 3, 38, 40, 37, 41]
    /// F and J on QWERTY — the keys with tactile bumps.
    static let bumpCodes: Set<UInt16> = [3, 38]

    static let fingers: [UInt16: Finger] = {
        var m: [UInt16: Finger] = [:]
        let groups: [(Finger, [UInt16])] = [
            (.leftPinky, [50, 10, 18, 12, 0, 6]),
            (.leftRing, [19, 13, 1, 7]),
            (.leftMiddle, [20, 14, 2, 8]),
            (.leftIndex, [21, 23, 15, 17, 3, 5, 9, 11]),
            (.thumb, [49]),
            (.rightIndex, [22, 26, 16, 32, 4, 38, 45, 46]),
            (.rightMiddle, [28, 34, 40, 43]),
            (.rightRing, [25, 31, 37, 47]),
            (.rightPinky, [29, 27, 24, 35, 33, 30, 42, 41, 39, 44]),
        ]
        for (finger, codes) in groups { for code in codes { m[code] = finger } }
        return m
    }()

    /// US QWERTY legends by key code, used for the "ghost" hint on each key.
    static let qwerty: [UInt16: String] = [
        50: "`", 10: "§", 18: "1", 19: "2", 20: "3", 21: "4", 23: "5", 22: "6", 26: "7", 28: "8", 25: "9", 29: "0",
        27: "-", 24: "=", 12: "q", 13: "w", 14: "e", 15: "r", 17: "t", 16: "y", 32: "u", 34: "i", 31: "o",
        35: "p", 33: "[", 30: "]", 42: "\\", 0: "a", 1: "s", 2: "d", 3: "f", 5: "g", 4: "h", 38: "j", 40: "k",
        37: "l", 41: ";", 39: "'", 6: "z", 7: "x", 8: "c", 9: "v", 11: "b", 45: "n", 46: "m", 43: ",",
        47: ".", 44: "/",
    ]

    static var allCharCodes: [UInt16] { Array(qwerty.keys) + [49] }
}
