import Foundation

/// Settings passed from the Raycast extension as a JSON string (`--config '{...}'`).
/// Every field is optional in the JSON so older/newer extension versions stay compatible.
struct Config: Decodable {
    enum Dismiss: String, Decodable { case fade, toggle }
    enum Position: String, Decodable { case center, bottom, top }
    enum Size: String, Decodable { case small, medium, large }
    enum ModifierMode: String, Decodable { case live, corners, off }
    enum Physical: String, Decodable { case auto, ansi, iso }

    var dismiss: Dismiss = .fade
    var delay: Double = 5
    var position: Position = .center
    var size: Size = .medium
    var opacity: Double = 1
    var theme: String = "glass"
    var modifiers: ModifierMode = .live
    var ghost: Bool = true
    var fingers: Bool = true
    var homeRow: Bool = true
    var physical: Physical = .auto
    var clickThrough: Bool = true
    /// Practice mode: focused window with a text field and live key highlighting.
    var practice: Bool = false
    /// The raw Typing Pad setting, saved with the switch state so a changed setting can take over.
    var padPref: Bool? = nil
    /// Minutes to stay running (hidden, idle) after the overlay hides, so the next show is instant.
    /// 0 quits right away; negative stays ready forever.
    var keepWarm: Double = 60
    /// Optional input source ID (e.g. "com.apple.keylayout.Colemak") to preview instead of the active one.
    var layoutId: String? = nil

    init() {}

    private enum CodingKeys: String, CodingKey {
        case dismiss, delay, position, size, opacity, theme, modifiers, ghost, fingers, homeRow, physical, clickThrough, practice, padPref, keepWarm, layoutId
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        dismiss = (try? c.decodeIfPresent(Dismiss.self, forKey: .dismiss)) ?? dismiss
        delay = (try? c.decodeIfPresent(Double.self, forKey: .delay)) ?? delay
        position = (try? c.decodeIfPresent(Position.self, forKey: .position)) ?? position
        size = (try? c.decodeIfPresent(Size.self, forKey: .size)) ?? size
        opacity = (try? c.decodeIfPresent(Double.self, forKey: .opacity)) ?? opacity
        theme = (try? c.decodeIfPresent(String.self, forKey: .theme)) ?? theme
        modifiers = (try? c.decodeIfPresent(ModifierMode.self, forKey: .modifiers)) ?? modifiers
        ghost = (try? c.decodeIfPresent(Bool.self, forKey: .ghost)) ?? ghost
        fingers = (try? c.decodeIfPresent(Bool.self, forKey: .fingers)) ?? fingers
        homeRow = (try? c.decodeIfPresent(Bool.self, forKey: .homeRow)) ?? homeRow
        physical = (try? c.decodeIfPresent(Physical.self, forKey: .physical)) ?? physical
        clickThrough = (try? c.decodeIfPresent(Bool.self, forKey: .clickThrough)) ?? clickThrough
        practice = (try? c.decodeIfPresent(Bool.self, forKey: .practice)) ?? practice
        padPref = try? c.decodeIfPresent(Bool.self, forKey: .padPref)
        keepWarm = (try? c.decodeIfPresent(Double.self, forKey: .keepWarm)) ?? keepWarm
        layoutId = try? c.decodeIfPresent(String.self, forKey: .layoutId)

        delay = min(max(delay, 0.5), 120)
        opacity = min(max(opacity, 0.3), 1)
    }

    var unit: CGFloat {
        switch size {
        case .small: return 40
        case .medium: return 50
        case .large: return 62
        }
    }

    static func parse(_ args: [String]) -> Config {
        guard let i = args.firstIndex(of: "--config"), i + 1 < args.count else { return Config() }
        return (try? JSONDecoder().decode(Config.self, from: Data(args[i + 1].utf8))) ?? Config()
    }
}
