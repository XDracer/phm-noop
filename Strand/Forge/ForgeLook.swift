import Foundation

/// The four ready looks (owner 2026-11-08, onboarding concept round 2): the default look without a picture reads
/// plain, the nice one has some card transparency and the picture that changes with the time of day. A look writes
/// the existing appearance settings in one go (colour profile, sky, its motif, sky behind the cards, card
/// transparency, ring style); "Customize" in Settings keeps every one of them adjustable. Shared with the Android
/// core, which writes the same keys into its own settings.
///
/// Analysis migration required: no. Appearance only.
enum ForgeLook: String, CaseIterable, Codable, Sendable {
    case night, daylight, coast, calm, clear

    /// One setting a look writes: the key both apps store it under and its value.
    struct Setting: Equatable, Encodable, Sendable {
        let key: String
        var string: String? = nil
        var bool: Bool? = nil
        var int: Int? = nil
    }

    var title: String {
        switch self {
        case .night: return String(localized: "Night")
        case .daylight: return String(localized: "Daylight")
        case .coast: return String(localized: "Coast")
        case .calm: return String(localized: "Calm")
        case .clear: return String(localized: "Plain")
        }
    }

    var blurb: String {
        switch self {
        case .night: return String(localized: "Slate and bold, like a sports tracker: banded recovery, blue effort, DIN figures.")
        case .daylight: return String(localized: "Colourful, with the mountain sky changing through the day behind light cards.")
        case .coast: return String(localized: "Cool slate colours by the sea, with firmer cards.")
        case .calm: return String(localized: "Warm stone colours, a meadow and classic rings.")
        case .clear: return String(localized: "Colourful on a plain background, nothing behind the cards.")
        }
    }

    var symbol: String {
        switch self {
        case .night: return "moon.stars.fill"
        case .daylight: return "sun.max.fill"
        case .coast: return "water.waves"
        case .calm: return "leaf.fill"
        case .clear: return "circle.lefthalf.filled"
        }
    }

    var colorRole: String {
        switch self {
        case .night: return "indigo"
        case .daylight: return "orange"
        case .coast: return "teal"
        case .calm: return "brown"
        case .clear: return "blue"
        }
    }

    var settings: [Setting] {
        func s(_ key: String, _ v: String) -> Setting { Setting(key: key, string: v) }
        func b(_ key: String, _ v: Bool) -> Setting { Setting(key: key, bool: v) }
        func i(_ key: String, _ v: Int) -> Setting { Setting(key: key, int: v) }
        let profile = "noop.forgeDesign.colorProfile", sky = "noop.showDayCycleBackground", motif = "noop.sceneMotif"
        let behind = "noop.skyBehindCards", cards = "noop.cardOpacityPercent", rings = "noop.scoreRingStyle"
        switch self {
        case .night:
            return [s(profile, "night"), b(sky, false), b(behind, false), i(cards, 100), s(rings, "colored"),
                    s("chart.style", "pro")]
        case .daylight:
            return [s(profile, "colorful"), b(sky, true), s(motif, "alps"), b(behind, true), i(cards, 75), s(rings, "organic")]
        case .coast:
            return [s(profile, "slate"), b(sky, true), s(motif, "coast"), b(behind, false), i(cards, 90), s(rings, "organic")]
        case .calm:
            return [s(profile, "stone"), b(sky, true), s(motif, "meadow"), b(behind, false), i(cards, 96), s(rings, "classic")]
        case .clear:
            return [s(profile, "colorful"), b(sky, false), b(behind, false), i(cards, 100), s(rings, "organic")]
        }
    }

    /// Writes the look's settings (Apple; Android writes them into its own settings from `looks.list`).
    func apply(defaults: UserDefaults = .standard) {
        for setting in settings {
            if let v = setting.string { defaults.set(v, forKey: setting.key) }
            if let v = setting.bool { defaults.set(v, forKey: setting.key) }
            if let v = setting.int { defaults.set(v, forKey: setting.key) }
        }
    }

    /// The look whose settings are all in place, or nil for a look of the wearer's own.
    static func current(defaults: UserDefaults = .standard) -> ForgeLook? {
        allCases.first { look in
            look.settings.allSatisfy { setting in
                if let v = setting.string { return defaults.string(forKey: setting.key) == v }
                if let v = setting.bool { return defaults.object(forKey: setting.key) as? Bool == v }
                if let v = setting.int { return defaults.object(forKey: setting.key) as? Int == v }
                return true
            }
        }
    }
}
