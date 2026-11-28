import Carbon
import Foundation

/// What a single physical key types on each modifier layer.
struct KeyLabels: Equatable {
    var base = ""
    var shift = ""
    var option = ""
    var shiftOption = ""
}

struct LayoutSnapshot {
    var name: String
    var sourceID: String
    var physical: PhysicalLayout
    var labels: [UInt16: KeyLabels]
}

/// Reads the active (or a named) keyboard layout straight from macOS, so any layout —
/// Colemak, Dvorak, Workman, AZERTY, custom .keylayout files — renders correctly.
enum LayoutReader {
    static func read(layoutId: String?, physicalOverride: Config.Physical) -> LayoutSnapshot {
        let source = layoutId.flatMap(inputSource(withID:)) ?? currentLayoutSource()
        let display = layoutId == nil ? displaySource() ?? source : source

        let name = stringProperty(display, kTISPropertyLocalizedName) ?? "Keyboard"
        let id = stringProperty(source, kTISPropertyInputSourceID) ?? ""

        var labels: [UInt16: KeyLabels] = [:]
        if let layoutData = unicodeLayoutData(source) {
            layoutData.withUnsafeBytes { raw in
                guard let base = raw.baseAddress else { return }
                let layout = base.assumingMemoryBound(to: UCKeyboardLayout.self)
                for code in KeyboardGeometry.allCharCodes {
                    labels[code] = KeyLabels(
                        base: translate(layout, code, modifiers: 0),
                        shift: translate(layout, code, modifiers: shiftState),
                        option: translate(layout, code, modifiers: optionState),
                        shiftOption: translate(layout, code, modifiers: shiftState | optionState)
                    )
                }
            }
        }

        return LayoutSnapshot(name: name, sourceID: id, physical: physical(physicalOverride), labels: labels)
    }

    // MARK: - Private

    private static let shiftState = UInt32((shiftKey >> 8) & 0xFF)
    private static let optionState = UInt32((optionKey >> 8) & 0xFF)

    private static func currentLayoutSource() -> TISInputSource {
        TISCopyCurrentKeyboardLayoutInputSource().takeRetainedValue()
    }

    /// The selected input source (may be an input method like Pinyin), used for the display name.
    private static func displaySource() -> TISInputSource? {
        TISCopyCurrentKeyboardInputSource()?.takeRetainedValue()
    }

    private static func inputSource(withID id: String) -> TISInputSource? {
        let filter = [kTISPropertyInputSourceID as String: id] as CFDictionary
        guard let list = TISCreateInputSourceList(filter, true)?.takeRetainedValue() as? [TISInputSource] else {
            return nil
        }
        return list.first
    }

    private static func stringProperty(_ source: TISInputSource, _ key: CFString) -> String? {
        guard let ptr = TISGetInputSourceProperty(source, key) else { return nil }
        return Unmanaged<CFString>.fromOpaque(ptr).takeUnretainedValue() as String
    }

    private static func unicodeLayoutData(_ source: TISInputSource) -> Data? {
        guard let ptr = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else { return nil }
        return Unmanaged<CFData>.fromOpaque(ptr).takeUnretainedValue() as Data
    }

    private static func translate(_ layout: UnsafePointer<UCKeyboardLayout>, _ code: UInt16, modifiers: UInt32) -> String {
        var deadKeyState: UInt32 = 0
        var length = 0
        var chars = [UniChar](repeating: 0, count: 8)
        let status = UCKeyTranslate(
            layout,
            code,
            UInt16(kUCKeyActionDisplay),
            modifiers,
            UInt32(LMGetKbdType()),
            OptionBits(kUCKeyTranslateNoDeadKeysMask),
            &deadKeyState,
            chars.count,
            &length,
            &chars
        )
        guard status == noErr, length > 0 else { return "" }
        let text = String(utf16CodeUnits: chars, count: length)
        // Drop control characters; keep visible glyphs only.
        if text.unicodeScalars.allSatisfy({ CharacterSet.controlCharacters.contains($0) }) { return "" }
        return text
    }

    private static func physical(_ override: Config.Physical) -> PhysicalLayout {
        switch override {
        case .ansi: return .ansi
        case .iso: return .iso
        case .auto:
            let type = KBGetLayoutType(Int16(LMGetKbdType()))
            if type == UInt32(kKeyboardISO) { return .iso }
            if type == UInt32(kKeyboardJIS) { return .jis }
            return .ansi
        }
    }

    /// All selectable keyboard layouts, for `--list-layouts`.
    static func installedLayouts() -> [(id: String, name: String)] {
        let filter = [kTISPropertyInputSourceType as String: kTISTypeKeyboardLayout as String] as CFDictionary
        guard let list = TISCreateInputSourceList(filter, true)?.takeRetainedValue() as? [TISInputSource] else {
            return []
        }
        return list.compactMap { src in
            guard let id = stringProperty(src, kTISPropertyInputSourceID),
                  let name = stringProperty(src, kTISPropertyLocalizedName) else { return nil }
            return (id, name)
        }
    }
}
