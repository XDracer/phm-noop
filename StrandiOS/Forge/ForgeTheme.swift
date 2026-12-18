#if os(iOS)
import SwiftUI
import UIKit
import StrandDesign
import StrandAnalytics

/// Tokens for the redesigned iPhone UI (2026-11, "New design (preview)"). A separate set on purpose: the
/// shipped design keeps reading `StrandPalette` untouched while both run side by side. Light is the warm
/// "Schmiede" world (stone, copper), dark is "Nacht" (slate, gold). Charge, Effort and Rest keep their
/// meaning (green, orange, violet) in both.
enum ForgeColor {
    static func dyn(_ light: UInt32, _ dark: UInt32, light la: CGFloat = 1, dark da: CGFloat = 1) -> Color {
        Color(UIColor { trait in
            let hex = trait.userInterfaceStyle == .dark ? dark : light
            let alpha = trait.userInterfaceStyle == .dark ? da : la
            return UIColor(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                           blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
        })
    }

    static let canvas = NoopVisualStyle.canvas
    /// A warm brown for light-mode shadows, so depth on sand is not grey.
    static let shadowTint = NoopVisualStyle.shadowTint
    static let card = NoopVisualStyle.surface
    static let raised = NoopVisualStyle.inset
    static let text = dyn(0x000000, 0xFFFFFF)
    static let secondary = dyn(0x3C3C43, 0xEBEBF5, light: 0.62, dark: 0.62)
    /// Secondary text on a see-through surface: the picture behind it takes contrast the plain tone cannot spare.
    static let secondaryOnPicture = dyn(0x000000, 0xFFFFFF, light: 0.72, dark: 0.78)
    /// Text over a photo that is dark in both appearances (the Food score's still life).
    static let onDarkPhoto = Color.white
    static let onDarkPhotoSecondary = Color.white.opacity(0.78)
    static let tertiary = dyn(0x3C3C43, 0xEBEBF5, light: 0.42, dark: 0.42)
    /// The guided session's stage: black in both appearances, so the step and the pulse read from a distance.
    static let guidedStage = Color.black
    static let fill = dyn(0x767680, 0x767680, light: 0.13, dark: 0.26)
    static let separator = dyn(0x3C3C43, 0x545458, light: 0.18, dark: 0.55)
    static let hairline = dyn(0xFFFFFF, 0xFFFFFF, light: 0.9, dark: 0.12)
    static var accent: Color { StrandPalette.forgeAccent }
    static var onAccent: Color { StrandPalette.forgeOnAccent }
    /// The Training area's one accent, a strong orange (#F05A00 light, #FF7A00 dark; trial 2026-12-05, was OpenGym's
    /// green #248A3D / #30D158): everything to press in Training wears it, on neutral cards. It matches the tab's own
    /// colour, and it is more saturated than Effort's orange so the two are not mistaken.
    static let trainingAccent = dyn(0xF05A00, 0xFF7A00)
    /// Text on the training accent: white on the light-mode orange, black on the bright dark-mode one.
    static let onTrainingAccent = dyn(0xFFFFFF, 0x000000)
    /// A destructive action's word or symbol (remove, delete): Apple's accessible system red, never a fill.
    static let destructive = dyn(0xD70015, 0xFF6961)
    /// Nutrition's action colour, a warm sand like the oats and almonds of its picture: the app's blue read as
    /// foreign on the page, and yellow is the fat ring's (owner, 2026-11-28). Text on it is dark in both
    /// appearances. Android's Forge palette (`FoodInk.actionSand`) carries the same values.
    static let nutritionAccent = dyn(0xE6D5B8, 0xE3CFA8)
    static let onNutritionAccent = dyn(0x3A2A14, 0x2A1E0C)
    /// The same sand as text or tint on a card, dark enough to read on white.
    static let nutritionInk = dyn(0x7A5A2A, 0xE3CFA8)
    /// Training's data colour beside the orange: graphite for strength (volume, muscles, routines).
    /// Controls stay orange; data and pictures take their own matched colours, Effort and energy orange.
    static let trainingData = dyn(0x3A3A3F, 0xC7C7CC)

    static let charge = dyn(0x13896B, 0x3DDC97)
    static let effort = dyn(0xD45F28, 0xFF8A3D)
    static let rest = dyn(0x5B4DBF, 0xA996FF)
    static let chargeInk = dyn(0x0E5C4A, 0x7FE3B4)
    static let effortInk = dyn(0x8C3911, 0xFFB07A)
    static let restInk = dyn(0x3F3398, 0xC2B5FB)

    /// Cycle phases. The luteal half reads in Rest violet; the others have their own hues so a phase is
    /// never mistaken for a score.
    static let cyclePeriod = dyn(0xC94A63, 0xFF7A93)
    static let cycleFollicular = dyn(0x21877B, 0x5FD3C4)
    static let cycleShift = dyn(0xB07A0C, 0xE8B64A)
    static let cycleFertile = dyn(0x4E9F2E, 0x9BDB6B)

    /// Food: calories in ember red, the three macronutrients in their own luminous hues (magenta, azure, yellow), so
    /// the four rings of the Food page never blur into each other and a ring is never mistaken for a score. Android's `ForgePalette` carries the same values.
    static let food = dyn(0xD42A1C, 0xFF4B33)
    static let protein = dyn(0x7C3AED, 0xB173FF)
    static let carbs = dyn(0x0A6FD1, 0x3DB8FF)
    static let fat = dyn(0xB58900, 0xFFD60A)

    /// Nutrient marks: each nutrient its own hue, chosen by what it is found in or known for (fish in sea
    /// blue, iron in red, vitamin D in sun yellow), so a long list can be read by colour. Android's
    /// `ForgePalette` carries the same values.
    static let nutrientSea = dyn(0x0E7490, 0x22D3EE)
    static let nutrientOlive = dyn(0x4D7C0F, 0xA3E635)
    static let nutrientLeaf = dyn(0x15803D, 0x4ADE80)
    static let nutrientRed = dyn(0xB91C1C, 0xF87171)
    static let nutrientSun = dyn(0xA16207, 0xFDE047)
    static let nutrientCitrus = dyn(0xC2410C, 0xFB923C)
    static let nutrientSlate = dyn(0x475569, 0xA5B4C8)
    static let nutrientSky = dyn(0x0369A1, 0x7DD3FC)
    static let nutrientIndigo = dyn(0x4338CA, 0xA5B4FC)
    static let nutrientRose = dyn(0xBE185D, 0xFB7185)
    static let nutrientCopper = dyn(0x9A3412, 0xF0A07A)

    /// The per-tab wash at the top of a plain screen. Colorful gives each area its own colour; the calm
    /// profiles stay close to their canvas and differ only slightly from tab to tab.
    static func wash(_ tab: ForgeTab) -> Color {
        let table: [ForgeTab: (UInt32, UInt32)]
        switch NoopVisualStyle.forgeProfile {
        case .colorful:
            // Each tab in the colour of what it holds: Sleep is Rest, Health is Charge. Training takes
            // OpenGym's plain look, Apple's grouped grey and black, its green the only colour to press.
            table = [.today: (0xCFE4FF, 0x12335F), .training: (0xF2F2F7, 0x000000),
                     .sleep: (0xE0DAFF, 0x2A2270), .health: (0xCDEFDC, 0x0D4A2F), .nutrition: (0xFFE0D6, 0x4A1810)]
        case .stone:
            table = [.today: (0xC9D6E8, 0x22314A), .training: (0xF0D2BC, 0x3A2418),
                     .sleep: (0xDCD4F0, 0x241F44), .health: (0xCFE2E0, 0x173040), .nutrition: (0xEBD3C8, 0x3A2219)]
        case .slate:
            table = [.today: (0xD3DBE6, 0x1E2835), .training: (0xD6DEE4, 0x1F2A32),
                     .sleep: (0xD8D9E8, 0x20233A), .health: (0xD4E0E3, 0x1C2C33), .nutrition: (0xE3D8D4, 0x2E2422)]
        case .ember:
            table = [.today: (0xEBD2B0, 0x3D2410), .training: (0xE9D3B8, 0x33200F),
                     .sleep: (0xE2D2C4, 0x2E1F1A), .health: (0xE6D8B8, 0x30270F), .nutrition: (0xF0D2BC, 0x3F2013)]
        // Night: every page fades from slate (#29363E) at the top into the blue-black canvas, the sports-tracker
        // backdrop, so the figures and rings carry the colour.
        case .night:
            table = [.today: (0xCFE4FF, 0x29363E), .training: (0xF2F2F7, 0x29363E),
                     .sleep: (0xE0DAFF, 0x29363E), .health: (0xCDEFDC, 0x29363E), .nutrition: (0xFFE0D6, 0x29363E)]
        case .sage:
            table = [.today: (0xD6E0D2, 0x1F2C25), .training: (0xDCE3CE, 0x262D1E),
                     .sleep: (0xD6DDD8, 0x20292A), .health: (0xCFE0D4, 0x1A2E25), .nutrition: (0xE2DCCF, 0x2C2820)]
        }
        let colors = table[tab] ?? (0xE5E5EA, 0x1C1C1E)
        return dyn(colors.0, colors.1)
    }

    /// The Energy page's wash: a warm amber glow in Colorful, the Health wash in the calm profiles.
    static var energyWash: Color {
        NoopVisualStyle.forgeProfile == .colorful ? dyn(0xFFE4C2, 0x4A2509) : wash(.health)
    }

    /// The tab bar's colour for the open tab. Colorful gives each area its own, as Apple's apps do.
    static func tabTint(_ tab: ForgeTab?) -> Color {
        guard NoopVisualStyle.forgeProfile == .colorful || NoopVisualStyle.forgeProfile == .night else { return accent }
        switch tab {
        case .today: return dyn(0x007AFF, 0x0A84FF)
        // The page's own orange (calm-chrome round, 2026-12-14): the bar was green while the page spoke orange.
        case .training: return trainingAccent
        case .sleep: return dyn(0x5856D6, 0x7D7AFF)
        case .health: return dyn(0x13896B, 0x3DDC97)
        case .nutrition: return food
        case nil: return dyn(0x0071A4, 0x64D2FF)
        }
    }
}

/// The primary areas of the redesign; Nutrition joined on 2026-11-21 (owner).
enum ForgeTab: Int, CaseIterable {
    case today, training, sleep, health, nutrition
}

enum ForgeFont {
    /// SF Rounded at `size`, grown with the reader's text size. Figures under 34 points follow Dynamic Type
    /// up to half again their size; larger ones sit inside rings of a fixed diameter and keep their size.
    static func rounded(_ size: CGFloat, _ weight: Font.Weight = .semibold) -> Font {
        // Night look (PHM): figures in D-DIN, through the same helper the rings use.
        if ProLook.isOn { return StrandFont.rounded(scaled(size), weight: weight) }
        return .system(size: scaled(size), weight: weight, design: .rounded)
    }

    /// The point size for the current text size. Read per body evaluation, so a change of text size reaches
    /// every figure the next time its view draws.
    static func scaled(_ size: CGFloat, category: UIContentSizeCategory = UIApplication.shared.preferredContentSizeCategory) -> CGFloat {
        guard size < 34 else { return size }
        let traits = UITraitCollection(preferredContentSizeCategory: category)
        let grown = UIFontMetrics(forTextStyle: .body).scaledValue(for: size, compatibleWith: traits)
        return min(grown, size * 1.5)
    }
    /// Titles in SF Rounded, the face of the ring figures, so the words and the numbers belong together.
    static let largeTitle = StrandFont.title1
    /// A tab's title in its one-row header: small, the picture and the rings are the page.
    static let headerTitle = Font.system(.title3, design: .rounded, weight: .bold)
    static let section = Font.system(.title3, weight: .bold)
    static let cardTitle = Font.system(.headline)
    /// A value in a card: SF Rounded at medium weight, so the figure is large without shouting; its unit
    /// sits beside it in footnote grey.
    /// The large head figures (40 pt and up) are light: a big thin number reads calmer than a heavy one.
    static func figure(_ size: CGFloat) -> Font {
        rounded(size, size >= 40 ? .light : size >= 24 ? .regular : .medium).monospacedDigit()
    }
    static let body = Font.system(.subheadline)
    /// A row's name and figures in a card (a stage, its share and length): body size at semibold.
    static let rowLabel = Font.system(.subheadline, weight: .semibold)
    /// The clock marks under a timeline.
    static let axis = Font.system(.caption2, weight: .medium)
    static let caption = Font.system(.footnote)
    static let overDate = Font.system(.footnote, weight: .semibold)
}

// MARK: - Background

/// The header's way to the coach. Any two are equal: a bare closure in the environment never compares equal, so
/// each pass of the tab shell redrew every page that reads it.
struct ForgeCoachOpener: Equatable {
    let open: (CoachEntryPage) -> Void
    static func == (lhs: Self, rhs: Self) -> Bool { true }
    func callAsFunction(_ page: CoachEntryPage) { open(page) }
}

extension EnvironmentValues {
    /// The tab a page was pushed from, so a shared screen takes its tab's wash under the new design.
    @Entry var forgeTab: ForgeTab = .today
    /// Opens the coach from a main page's header (`ForgeCoachButton`); nil while the coach is off, which hides
    /// the button. Set once by the tab shell.
    @Entry var forgeOpenCoach: ForgeCoachOpener? = nil
    /// Today sets how solid its surfaces are over the picture; nil leaves a card to Card transparency.
    @Entry var forgeSurfaceOpacity: Double? = nil
}

/// `ForgeBackground` for shared screens: the tab comes from the environment.
struct ForgeSharedScreenBackground: View {
    @Environment(\.forgeTab) private var tab
    var body: some View { ForgeBackground(tab: tab) }
}

/// `ForgeStatusBarScrim` in the colour of the area a shared screen was opened from.
struct ForgeSharedStatusBarScrim: View {
    @Environment(\.forgeTab) private var tab
    var body: some View { ForgeStatusBarScrim(tab: tab) }
}

/// The page backdrop. Precedence follows the shipped app: the custom photo, then the day-cycle sky, then
/// the plain canvas with a faint per-tab wash. The sky reads the SAME switch the shipped design uses, but
/// defaults it off here (see `ForgeDesignPrefs.skyDefaultInNewDesign`).
struct ForgeBackground: View {
    let tab: ForgeTab
    /// A page's own wash in place of its tab's (Energy's amber).
    var wash: Color? = nil
    /// Only Today's own page carries the motif; everything pushed from it takes the area's colour.
    var showsMotif = false
    @AppStorage(SceneBackgroundPrefs.enabledKey) private var sky = ForgeDesignPrefs.skyDefaultInNewDesign
    @AppStorage(SkyBehindCardsPrefs.enabledKey) private var behindCards = false
    @ObservedObject private var photo = BackgroundImageStore.shared
    @AppStorage(NoopVisualStyle.ForgeColorProfile.storageKey) private var profileRaw = NoopVisualStyle.ForgeColorProfile.colorful.rawValue

    var body: some View {
        ZStack(alignment: .top) {
            ForgeColor.canvas
            // Ember's sand is not one flat tone: morning light from the top, a deeper sand toward the bottom.
            if NoopVisualStyle.ForgeColorProfile.resolve(profileRaw) == .ember && !photo.isActive {
                ForgeEmberAtmosphere()
            }
            if photo.isActive {
                // Today's own page keeps the photo clear; every other page veils it for its text.
                BackgroundImageBackdrop(veil: !showsMotif)
            } else if sky && showsMotif && behindCards {
                // Behind every card the scene stays put; at its default height it scrolls with the page
                // instead (`ForgeScrollingMotif`), so the timeline below the rings sits on the quiet canvas.
                ForgeTodayMotif()
            }
            // Otherwise the plain system canvas, Apple's grouped grey or black: the colour belongs to the
            // content, not to a wash behind every page. A photo or the sky is the opt-in backdrop.
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Depth for the Ember look: a soft warm glow at the top edge and a slow fade to a deeper sand at the bottom.
/// It carries no information and stays quiet behind every card.
struct ForgeEmberAtmosphere: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [.clear, Color(red: 0.86, green: 0.74, blue: 0.56).opacity(0.38)],
                           startPoint: .center, endPoint: .bottom)
            RadialGradient(colors: [Color(red: 1.0, green: 0.78, blue: 0.48).opacity(0.34), .clear],
                           center: UnitPoint(x: 0.5, y: 0.0), startRadius: 0, endRadius: 420)
        }
    }
}

/// The band under the status bar on a tab's own page: the page's own backdrop again, shown over the status
/// bar's height and fading out just under it, so cards scrolled up stop under the clock instead of running
/// through it. Today keeps its own edges (`ForgeTodayEdges`), drawn the same way.
struct ForgeStatusBarScrim: View {
    let tab: ForgeTab
    /// How far below the status bar the backdrop fades out.
    private static let fade: CGFloat = 10

    var body: some View {
        // The status bar's height comes from the window: a view that ignores the safe area, as this one must
        // to reach the top edge, is told an inset of zero.
        let top = Self.statusBarHeight
        ForgeBackground(tab: tab)
            .mask(alignment: .top) {
                LinearGradient(stops: [.init(color: .black, location: 0),
                                       .init(color: .black, location: top / max(top + Self.fade, 1)),
                                       .init(color: .clear, location: 1)],
                               startPoint: .top, endPoint: .bottom)
                    .frame(height: top + Self.fade)
                    .frame(maxHeight: .infinity, alignment: .top)
            }
            .ignoresSafeArea()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    static var statusBarHeight: CGFloat {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let window = scenes.flatMap(\.windows).first(where: \.isKeyWindow) ?? scenes.first?.windows.first
        return window?.safeAreaInsets.top ?? 0
    }
}

/// Today's day-cycle picture, whole: no fade and no veil, the day's sheet ends it. A light page takes no night
/// sky, which would leave the status bar's dark clock unreadable, so its evening stays at sunset and its small
/// hours at dawn. On a dark page the night keeps its moon, raised past the title.
/// Today's scene as part of the page: drawn at the top of the scroll content, so it leaves with the rings and
/// the timeline below never reads over clouds. Nothing when a photo is the backdrop, the sky is off, or the
/// scene is set to stand behind every card (then `ForgeBackground` keeps it fixed).
struct ForgeScrollingMotif: View {
    @AppStorage(SceneBackgroundPrefs.enabledKey) private var sky = ForgeDesignPrefs.skyDefaultInNewDesign
    @AppStorage(SkyBehindCardsPrefs.enabledKey) private var behindCards = false
    @ObservedObject private var photo = BackgroundImageStore.shared

    var body: some View {
        if sky && !behindCards && !photo.isActive {
            // Scroll content starts under the status bar and `ignoresSafeArea` does not carry a background of
            // it above that, so the picture is raised over the bar itself; without that a black band stood
            // under the clock wherever the scene was not already raised (every hour but the night's).
            ForgeTodayMotif(raise: ForgeStatusBarScrim.statusBarHeight)
                .ignoresSafeArea(edges: .top)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}

private struct ForgeTodayMotif: View {
    @Environment(\.colorScheme) private var colorScheme
    /// On: the scene fills the page behind every card. Off: as in the shipped design, it stands behind the
    /// rings and fades into the canvas, so the cards below rest on a quiet ground.
    @AppStorage(SkyBehindCardsPrefs.enabledKey) private var behindCards = false
    /// How far above its frame the picture must reach: the status bar's height when the frame starts below it
    /// (the scroll content), zero when the frame already covers the whole screen (`ForgeBackground`).
    var raise: CGFloat = 0

    var body: some View {
        scene
            // Calmer than the painting itself (calm-chrome round, owner 2026-12-14): the rings are the colour on
            // this page, the morning behind them is atmosphere.
            .saturation(Self.saturation)
    }

    @ViewBuilder private var scene: some View {
        let hour = Calendar.current.component(.hour, from: Date())
        let height = behindCards ? Self.height : Self.heroHeight
        let fades = !behindCards
        if colorScheme == .light {
            SceneScreenBackground(hour: ForgeToday.lightPageSceneHour(hour), height: height + raise, fades: fades)
                .offset(y: -raise)
        } else if hour >= 21 || hour <= 4 {
            // The night is raised past the title already, further than any status bar is tall.
            let lift = max(110, raise)
            SceneScreenBackground(hour: hour, height: height + lift, fades: fades).offset(y: -lift)
        } else {
            SceneScreenBackground(hour: hour, height: height + raise, fades: fades).offset(y: -raise)
        }
    }

    /// Taller than any iPhone, so the picture always reaches the sheet.
    private static let height: CGFloat = 960
    /// Down to just under the rings card, where the scene has faded out.
    private static let heroHeight: CGFloat = 384
    /// How much of the painting's colour the page keeps.
    private static let saturation: Double = 0.7
}

// MARK: - Glass cards

/// A card's plain surface for content laid out by hand (routines, focus areas, a night's figures): the same
/// fill and the same transparency as `forgeCard` (Today's own over its picture, Card transparency elsewhere), so a
/// fully clear setting leaves no stray box behind.
struct ForgeCardSurface: View {
    var radius: CGFloat = ForgeRadius.inner
    /// The card's own tone, or the warm inset for a block laid inside a card (a note's factors).
    var tone: Color = ForgeColor.card
    @AppStorage(CardAppearancePrefs.opacityKey) private var opacityPercent = ForgeCardModifier.defaultGlassPercent
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.forgeSurfaceOpacity) private var surfaceOpacity

    var body: some View {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
            .fill(tone.opacity(reduceTransparency ? 1 : surfaceOpacity ?? Double(opacityPercent) / 100))
    }
}


/// A redesign card: a clear, unblurred fill that follows the existing Card transparency setting, with a soft
/// shadow in light mode. When the person never set a transparency, the redesign uses its
/// own glass default (the prototype's look) instead of the shipped design's solid 100 %.
struct ForgeCardModifier: ViewModifier {
    var radius: CGFloat = 26
    var padding: CGFloat = 16
    /// A wash of this colour from the top edge, drawn in the card's own shape so it reaches every edge and follows
    /// the corners (the Today card's advice colour, owner 2026-11-28).
    var wash: Color? = nil
    /// Whether card washes are drawn at all (off since the calm-chrome round).
    static let drawsWash = false
    /// The redesign's glass when no Card transparency was ever chosen.
    static let defaultGlassPercent = CardAppearancePrefs.forgeDefaultPercent
    @AppStorage(CardAppearancePrefs.opacityKey) private var opacityPercent = ForgeCardModifier.defaultGlassPercent
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.forgeSurfaceOpacity) private var surfaceOpacity

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let opacity = reduceTransparency ? 1 : surfaceOpacity ?? Double(opacityPercent) / 100
        let light = colorScheme == .light
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .clipShape(shape)
            .background {
                ZStack {
                    shape.fill(ForgeColor.card.opacity(opacity))
                    // The wash is no longer drawn (calm-chrome round, owner 2026-12-14): a colour per card spread the
                    // colour over the frame. Callers keep passing it so a later profile can bring it back in one place.
                    if let wash, ForgeCardModifier.drawsWash {
                        shape.fill(LinearGradient(colors: [wash.opacity(0.22), wash.opacity(0)],
                                                  startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.6)))
                    }
                }
                // Depth: the card catches light from above, and rests on two shadows, a tight one that
                // seats it and a wide one that lifts it.
                .overlay {
                    shape.strokeBorder(
                        LinearGradient(colors: [.white.opacity(light ? 0.9 : 0.10), .white.opacity(0)],
                                       startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.35)),
                        lineWidth: 1)
                }
                .shadow(color: ForgeColor.shadowTint.opacity(light ? 0.10 : 0), radius: 3, x: 0, y: 1)
                .shadow(color: ForgeColor.shadowTint.opacity(light ? 0.12 : 0), radius: 18, x: 0, y: 8)
            }
    }
}

/// Corner radii of the redesign: one for every card, one for a filled block inside a card. Small marks (bars,
/// ticks) keep their own few-point rounding.
enum ForgeRadius {
    // Apple's grouped cards are tight: 14 and 10, where 22 and 16 read as soft and bubbly.
    static let card: CGFloat = 14
    static let inner: CGFloat = 10
}

/// Opacities of the redesign, by role, instead of a dozen near-equal literals.
enum ForgeOpacity {
    /// A domain colour washed behind an icon or a small figure.
    static let wash: Double = 0.16
    /// A band or range drawn behind marks (a target, a zone).
    static let band: Double = 0.24
    /// A kind colour laid faintly over a whole surface (a session card), so a week reads by colour without shouting.
    static let veil: Double = 0.08
}

extension View {
    func forgeCard(radius: CGFloat = ForgeRadius.card, padding: CGFloat = 16, wash: Color? = nil) -> some View {
        modifier(ForgeCardModifier(radius: radius, padding: padding, wash: wash))
    }

    /// Small round or capsule glass control (header buttons, chips over a sky).
    func forgeGlassCapsule() -> some View {
        self.liquidGlass(in: Capsule())
    }
}

// MARK: - Header

/// The strap's ring in a page header, on the same glass as its neighbours, and only while it needs attention or charges (owner
/// 2026-11-28 and 2026-12-03: `StrapBatteryDisplayState.needsAttention`). Otherwise it takes no room at all.
struct ForgeHeaderBattery: View {
    @EnvironmentObject private var live: LiveState

    var body: some View {
        if DashboardBatteryButton.state(live).needsAttention(hoursRemaining: live.batteryEstimate?.hoursRemaining) {
            DashboardBatteryButton(size: 36, plainGround: true, showsPercent: false, percentInside: true)
                .forgeGlassCapsule()
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
    }
}

/// The round control of a page header (owner 2026-11-28: one style for all of them): a symbol on the glass circle the
/// other controls use, or on the accent for the one control that leads (the coach). 36 points inside a 44-point target.
/// Something new behind it (the bell with unread notifications) shows as a small dot on the circle: the calm-chrome round
/// (owner 2026-12-14) took away the amber fill, the glow and the pulse it had before.
struct ForgeHeaderIcon: View {
    let symbol: String
    var prominent = false
    /// Marks the control while there is something new behind it.
    var glowing = false

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(prominent ? ForgeColor.onAccent : ForgeColor.text)
            .frame(width: 36, height: 36)
            .background { if prominent { Circle().fill(ForgeColor.accent) } }
            .modifier(ForgeHeaderGlass(enabled: !prominent))
            .overlay(alignment: .topTrailing) {
                if glowing {
                    Circle().fill(Self.glow)
                        .frame(width: 9, height: 9)
                        .overlay(Circle().strokeBorder(ForgeColor.canvas, lineWidth: 1.5))
                        .offset(x: 1, y: -1)
                        .accessibilityHidden(true)
                }
            }
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
    }

    /// The colour of the new-items dot.
    static let glow = StrandPalette.metricAmber
}

private struct ForgeHeaderGlass: ViewModifier {
    let enabled: Bool
    func body(content: Content) -> some View {
        if enabled { content.forgeGlassCapsule() } else { content }
    }
}

/// A tab's header in one row: the title with the date beside it, the strap's ring, optional extra buttons and
/// the gear that opens the You page. One row leaves the height to the page. The date gives way first when space runs out.
struct ForgeLargeHeader<Trailing: View>: View {
    let title: LocalizedStringKey
    var subtitle: String? = nil
    /// Today's header (owner 2026-11-28): the date and the wearer's status on a line of their own under the title,
    /// the status tappable (`ForgeStatusChip`).
    var showsStatus = false
    /// The date opens something (Today's timeline with the days before); nil leaves it plain text.
    var onDate: (() -> Void)? = nil
    let onProfile: () -> Void
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            topRow
            // Today's date and status take a row of their own, so the chip keeps its words when the
            // header carries four buttons beside the title.
            if showsStatus { statusRow }
        }
    }

    private var topRow: some View {
        HStack(alignment: .center, spacing: 0) {
            if showsStatus {
                titleText.legibleOnPhoto()
            } else {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        titleText
                        dateText
                    }
                    titleText
                }
                .legibleOnPhoto()
            }
            Spacer(minLength: 8)
            // Only while it needs attention (owner 2026-11-28): a strap that is not connected or will not last the
            // night. The level inside the ring, the size of the other controls.
            ForgeHeaderBattery()
            trailing()
            // A gear rather than the wearer's picture (owner 2026-12-06): the page it opens holds the settings, and
            // a gear is where people look for them.
            Button(action: onProfile) {
                ForgeHeaderIcon(symbol: "gearshape")
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("Profile and settings"))
        }
        .padding(.leading, 20)
        .padding(.trailing, 12)
    }

    private var statusRow: some View {
        HStack(spacing: 8) {
            if let onDate {
                Button(action: onDate) {
                    HStack(spacing: 3) {
                        dateText
                        Image(systemName: "chevron.down").font(.system(size: 8, weight: .bold))
                            .foregroundStyle(ForgeColor.text.opacity(0.6))
                    }
                    .frame(minHeight: 32)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .legibleOnPhoto()
            } else {
                dateText.legibleOnPhoto()
            }
            ForgeStatusChip()
            Spacer(minLength: 0)
        }
        .padding(.leading, 20)
        .padding(.trailing, 12)
        .padding(.top, -6)
    }

    private var dateText: some View {
        Text(subtitle ?? Date().formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).locale(AppLanguage.activeLocale)))
            .font(.system(.footnote, design: .rounded, weight: .medium))
            .foregroundStyle(ForgeColor.text.opacity(0.75))
            .lineLimit(1)
    }

    private var titleText: some View {
        Text(title)
            .font(ForgeFont.headerTitle)
            .foregroundStyle(ForgeColor.text)
            .lineLimit(1)
            .accessibilityAddTraits(.isHeader)
    }
}

extension ForgeLargeHeader where Trailing == EmptyView {
    init(title: LocalizedStringKey, subtitle: String? = nil, onProfile: @escaping () -> Void) {
        self.init(title: title, subtitle: subtitle, showsStatus: false, onDate: nil, onProfile: onProfile, trailing: { EmptyView() })
    }
}

/// A section title in the redesign: bold, with an optional trailing link in the accent colour.
struct ForgeSectionTitle: View {
    let title: LocalizedStringKey
    var action: (label: LocalizedStringKey, run: () -> Void)? = nil

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Group {
                if ProLook.isOn {
                    // PHM: section names in tracked capitals.
                    Text(title).font(.system(size: 15, weight: .bold)).tracking(1.6).textCase(.uppercase)
                } else {
                    Text(title).font(ForgeFont.section).proCaps()
                }
            }
            .foregroundStyle(ForgeColor.text).legibleOnPhoto()
            .accessibilityAddTraits(.isHeader)
            Spacer()
            if let action {
                Button(action: action.run) {
                    Text(action.label).font(.system(.subheadline)).foregroundStyle(ForgeColor.accent)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 4)
        .padding(.top, 12)
        .legibleOnPhoto()
    }
}

/// Capsule chip in the redesign (reply chips, quick actions).
struct ForgeChip: View {
    let title: String
    var systemImage: String? = nil
    var prominent = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let systemImage { Image(systemName: systemImage).font(.system(.subheadline, weight: .semibold)) }
                Text(title).font(.system(.subheadline, weight: .medium)).lineLimit(1)
            }
            .foregroundStyle(prominent ? ForgeColor.accent : ForgeColor.text)
            .padding(.horizontal, 14)
            .frame(minHeight: 36)
            .background(Capsule().fill(ForgeColor.fill))
        }
        .buttonStyle(.plain)
    }
}
#endif

#if os(iOS)
extension ForgeDesignPrefs {
    /// System lists (`List`, `Form`) paint their own grouped grey, which reads cool against the redesign's
    /// warm canvas. Under the redesign they draw clear, so the canvas behind every pushed screen shows
    /// through and their rows keep the system card fill. The standard design never sets the proxy, so its
    /// lists are untouched; turning the redesign off takes full effect at the next launch.
    static func applyListChrome() {
        guard NoopVisualStyle.skin == .forge else { return }
        UICollectionView.appearance().backgroundColor = .clear
    }
}
#endif

extension View {
    /// `--demo-anchor <0…1>` in a DEBUG build opens a Forge tab scrolled to that height of its page, for screenshots of
    /// the lower page without driving the simulator. Analysis migration required: no; nothing outside DEBUG changes.
    func forgeDemoScrollAnchor() -> some View {
        #if DEBUG
        let args = CommandLine.arguments
        if let i = args.firstIndex(of: "--demo-anchor"), i + 1 < args.count, let y = Double(args[i + 1]) {
            return AnyView(self.defaultScrollAnchor(UnitPoint(x: 0.5, y: min(max(y, 0), 1))))
        }
        #endif
        return AnyView(self)
    }
}
