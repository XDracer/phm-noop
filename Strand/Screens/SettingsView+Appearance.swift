// Units and the appearance cards of Settings (language, design, charts, motion, background, app icon), split out of SettingsView.swift.
// Members are internal so the rest of SettingsPageContent reaches them.


import SwiftUI
import StrandCore
#if os(macOS)
import AppKit
#endif
#if os(iOS)
import UIKit
#endif
import UniformTypeIdentifiers
import PhotosUI
import StrandDesign
import StrandAnalytics
import WhoopStore
import StrandTraining
import WhoopProtocol

extension SettingsPageContent {
    /// Independent body and exercise-distance unit choices plus temperature and Effort overrides.
    /// Display-only — nothing stored changes; NOOP keeps everything in SI.
    var unitsCard: some View {
        SettingsSection(
            icon: "ruler",
            title: "Units",
            blurb: "Only changes what you see. NOOP always stores the same values."
        ) {
            SettingsRowStack {
                SettingsChoiceRow(icon: SettingsIcon("ruler.fill"), title: "Body measurements", options: [
                    (UnitSystem.metric.rawValue, Text("Metric")),
                    (UnitSystem.imperial.rawValue, Text("Imperial"))],
                                  selection: $unitSystemRaw) {
                    FormRow(icon: SettingsIcon("ruler.fill"), label: "Body measurements") {
                        Picker("Body measurements", selection: $unitSystemRaw) {
                            Text("Metric").tag(UnitSystem.metric.rawValue)
                            Text("Imperial").tag(UnitSystem.imperial.rawValue)
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                        .appleInspiredTint("settings.controls")
                        .accessibilityLabel("Body measurement units")
                    }
                }
                rowDivider
                SettingsChoiceRow(icon: SettingsIcon("figure.run"), title: "Distance & pace", options: [
                    (UnitSystem.metric.rawValue, Text("Kilometres")),
                    (UnitSystem.imperial.rawValue, Text("Miles"))],
                                  selection: distanceSystemBinding) {
                    FormRow(icon: SettingsIcon("figure.run"), label: "Distance & pace") {
                        Picker("Distance & pace", selection: distanceSystemBinding) {
                            Text("Kilometres").tag(UnitSystem.metric.rawValue)
                            Text("Miles").tag(UnitSystem.imperial.rawValue)
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                        .appleInspiredTint("settings.controls")
                        .accessibilityLabel("Exercise distance and pace units")
                    }
                }
                rowDivider
                SettingsChoiceRow(icon: SettingsIcon("thermometer.medium"), title: "Temperature", options: [
                    ("", Text("Follow body")),
                    (TemperatureUnit.celsius.rawValue, Text("°C")),
                    (TemperatureUnit.fahrenheit.rawValue, Text("°F"))],
                                  selection: $temperatureRaw) {
                    FormRow(icon: SettingsIcon("thermometer.medium"), label: "Temperature") {
                        // Three-way: "Follow body" follows body measurements; °C / °F pin it explicitly.
                        Picker("Temperature", selection: $temperatureRaw) {
                            Text("Follow body").tag("")
                            Text("°C").tag(TemperatureUnit.celsius.rawValue)
                            Text("°F").tag(TemperatureUnit.fahrenheit.rawValue)
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                        .appleInspiredTint("settings.controls")
                        .accessibilityLabel("Temperature unit")
                    }
                }
                rowDivider
                SettingsChoiceRow(icon: SettingsIcon("hand.raised.fill"), title: "Skin temperature", options: [
                    ("", Text("Temperature")),
                    (SkinTempDisplay.Kind.deviation.rawValue, Text("vs baseline"))],
                                  selection: $skinTempDisplayRaw) {
                    FormRow(icon: SettingsIcon("hand.raised.fill"), label: "Skin temperature") {
                        // #1846: lead with a temperature ("33.5 °C") or with the move from your own baseline
                        // ("-0.1 Δ°C"). Only a PREFERENCE — a night that measured just one of the two still
                        // shows that one, so the choice can never blank a card.
                        Picker("Skin temperature", selection: $skinTempDisplayRaw) {
                            Text("Temperature").tag("")
                            Text("vs baseline").tag(SkinTempDisplay.Kind.deviation.rawValue)
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                        .tint(StrandPalette.accent)
                        .accessibilityLabel("Skin temperature display")
                    }
                }
                rowDivider
                // Effort scale (#268) — show NOOP's native 0–100 Effort or WHOOP's 0–21 Day Strain axis.
                // Display-only; the stored value never changes, so a flip just re-labels every Effort read-out.
                SettingsChoiceRow(icon: SettingsIcon("bolt.fill"), title: "Effort scale", options: [
                    (EffortScale.hundred.rawValue, Text("0-100")),
                    (EffortScale.whoop.rawValue, Text("0-21"))],
                                  selection: $effortScaleRaw) {
                    FormRow(icon: SettingsIcon("bolt.fill"), label: "Effort scale") {
                        Picker("Effort scale", selection: $effortScaleRaw) {
                            Text("0-100").tag(EffortScale.hundred.rawValue)
                            Text("0-21").tag(EffortScale.whoop.rawValue)
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                        .appleInspiredTint("settings.controls")
                        .accessibilityLabel("Effort scale")
                    }
                }

            }
        }
    }

    // MARK: - Appearance (Theme everywhere; alternate app icon iOS-only)

    /// Bridges the SwiftUI `ColorPicker` (a `Color`) to the persisted custom-accent hex string.
    var customAccentBinding: Binding<Color> {
        Binding(
            get: { Color(hex: accentCustomHex) },
            set: { accentCustomHex = $0.noopAccentHex ?? AccentColor.defaultCustomHex }
        )
    }

    /// The Theme PRESET is derived from the four coordinated prefs (no stored value): reads which preset
    /// the live combination matches (or `.custom`), and on pick writes accent + chart + backdrop + opacity.
    var themePresetBinding: Binding<ThemePreset> {
        Binding(
            get: {
                ThemePreset.matching(
                    accent: AccentColor.resolve(accentRaw),
                    chart: ChartStyle.resolve(chartStyleRaw),
                    backdrop: showDayCycleBackground,
                    cardOpacity: cardOpacityPercent)
            },
            set: { preset in
                guard let r = preset.recipe else { return }   // .custom → no-op
                accentRaw = r.accent.rawValue
                chartStyleRaw = r.chart.rawValue
                showDayCycleBackground = r.backdrop
                cardOpacityPercent = r.cardOpacity
            }
        )
    }

    // MARK: - Language & Units

    var languageCard: some View {
        SettingsSection(
            icon: "globe",
            title: "Language",
            blurb: "Language, clock and the first day of the week.",
            forgeBlurbHidden: true
        ) {
            SettingsRowStack {
                // App-owned copy language. Apple binds a bundle localization at process launch, so this
                // takes effect after the user reopens NOOP (the note below says so). Sits above the theme
                // controls because it re-words everything under it.
                FormRow(icon: SettingsIcon("globe"), label: "Language",
                        info: Text("Language changes take effect after you reopen NOOP.")) {
                    Picker("Language", selection: $appLanguageRaw) {
                        ForEach(AppLanguage.allCases) { language in
                            Text(language == .system ? String(localized: "System default") : language.autonym)
                                .tag(language.rawValue)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .settingsMenuTint(classic: StrandPalette.accent)
                    .accessibilityLabel("Language")
                    .onChangeCompat(of: appLanguageRaw) { AppLanguage.apply($0) }
                }
                // The three scores keep WHOOP's English names unless the wearer asks for the app language's
                // words (`ScoreNaming`). Applied by the bundle at launch, so it waits for a reopen like Language.
                // Offered where the language has them written.
                if ScoreNaming.translatedHere {
                    rowDivider
                    FormRow(icon: SettingsIcon("textformat"), label: "Score names in my language",
                            info: Text("Recovery, Strain and Sleep keep their English names in every language. Switch this on to name them in the app's language. Takes effect after you reopen NOOP.")) {
                        Toggle("Score names in my language", isOn: $scoreNamesInAppLanguage)
                            .labelsHidden()
                            .toggleStyle(.switch)
                            .tint(StrandPalette.accent)
                    }
                }
                if NoopVisualStyle.skin != .forge {
                    Text("Language changes take effect after you reopen NOOP.")
                        .font(StrandFont.footnote)
                        .foregroundStyle(StrandPalette.textTertiary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, NoopMetrics.space1)
                }
                rowDivider
                // #1821: sits with Language rather than in Units because it is an app-owned display
                // CONVENTION, not a unit of measurement — and like Language it offers "System default",
                // which here means the device's own 24-Hour Time switch rather than the region default.
                // Unlike Language this needs no relaunch: the formatter caches per resolved template.
                SettingsChoiceRow(icon: SettingsIcon("clock.fill"), title: "Clock", options: [
                    (ClockFormatPreference.system.rawValue, Text("System default")),
                    (ClockFormatPreference.twelveHour.rawValue, Text("12-hour")),
                    (ClockFormatPreference.twentyFourHour.rawValue, Text("24-hour"))],
                                  selection: $clockFormatRaw) {
                    FormRow(icon: SettingsIcon("clock.fill"), label: "Clock") {
                        Picker("Clock", selection: $clockFormatRaw) {
                            Text("System default").tag(ClockFormatPreference.system.rawValue)
                            Text("12-hour").tag(ClockFormatPreference.twelveHour.rawValue)
                            Text("24-hour").tag(ClockFormatPreference.twentyFourHour.rawValue)
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                        .tint(StrandPalette.accent)
                        .accessibilityLabel("Clock")
                    }
                }
                // #1829: the resolved clock is memoised, so the write has to drop the memo or the
                // picker would appear to do nothing until the app restarted.
                .onChangeCompat(of: clockFormatRaw) { _ in AppClock.invalidate() }
                rowDivider
                SettingsChoiceRow(icon: SettingsIcon("calendar"), title: "Week start",
                                  info: Text("Used by training, the weekly review, Trends and the goal calendar."), options: [
                    (TrainingWeekStart.monday.rawValue, Text("Monday")),
                    (TrainingWeekStart.sunday.rawValue, Text("Sunday"))],
                                  selection: $trainingWeekStartRaw) {
                    FormRow(label: "Week start") {
                        Picker("Week starts", selection: $trainingWeekStartRaw) {
                            Text("Monday").tag(TrainingWeekStart.monday.rawValue)
                            Text("Sunday").tag(TrainingWeekStart.sunday.rawValue)
                        }.labelsHidden().pickerStyle(.menu)
                    }
                }
                if NoopVisualStyle.skin != .forge {
                    Text("Used by training, the weekly review, Trends and the goal calendar.")
                        .settingsCaption()
                }
            }
        }
    }

    // MARK: - Appearance

    @ViewBuilder
    var designCard: some View {
        if NoopVisualStyle.skin == .forge {
            designGroups
        } else {
            designClassicCard
        }
    }

    /// The menus of the Style card (shared by both looks): preset, theme, colour profile, accent and app icon.
    @ViewBuilder
    var designMenuRows: some View {
            // Theme presets — one-tap bundles coordinating accent + chart world + backdrop + card
            // opacity. Derived (no stored value): tweaking any control below flips this to Custom.
            FormRow(icon: SettingsIcon("wand.and.stars"), label: "Preset") {
                Picker("Preset", selection: themePresetBinding) {
                    ForEach(ThemePreset.allCases) { p in
                        Text(p.label).tag(p)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .settingsMenuTint(classic: StrandPalette.accent)
                .accessibilityLabel("Theme preset")
            }
            rowDivider
            if NoopVisualStyle.skin == .forge {
                themeTiles
            } else {
                FormRow(label: "Theme") {
                    Picker("Theme", selection: $appearanceRaw) {
                        ForEach(AppearanceMode.allCases) { mode in
                            Text(mode.label).tag(mode.rawValue)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .appleInspiredTint("settings.controls")
                    .accessibilityLabel("Theme")
                }
            }
            rowDivider
            #if os(iOS)
            if NoopVisualStyle.skin == .forge {
                colorProfileTiles
                rowDivider
            }
            #endif
            // The score rings, a look choice since there are three: under the colour profile (owner, 2026-11-27).
            if NoopVisualStyle.skin == .forge {
                scoreRingTiles
            } else {
                scoreRingsRow
            }
            if NoopVisualStyle.skin != .forge { scoreRingsExplanation }
            // Accent controls links, buttons, focus, and selection. Chart colours controls health data
            // only (recovery, strain, sleep); it never changes chrome. Custom reveals a colour well.
            // A calm profile brings its own accent, so there is nothing to choose then.
            if NoopVisualStyle.skin != .forge || NoopVisualStyle.forgeProfile == .colorful {
            rowDivider
            FormRow(icon: SettingsIcon("paintpalette.fill"), label: "Accent") {
                Picker("Accent", selection: $accentRaw) {
                    ForEach(AccentColor.allCases) { c in
                        Text(c.label).tag(c.rawValue)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .settingsMenuTint(classic: StrandPalette.accent)
                .accessibilityLabel("Accent colour")
            }
            if AccentColor.resolve(accentRaw) == .custom {
                rowDivider
                FormRow(icon: SettingsIcon("eyedropper"), label: "Custom colour") {
                    ColorPicker("Custom colour", selection: customAccentBinding, supportsOpacity: false)
                        .labelsHidden()
                        .accessibilityLabel("Custom accent colour")
                }
            }
            }
            #if os(iOS)
            rowDivider   // #79: separator before App icon (inside #if so macOS keeps a single divider)
            if NoopVisualStyle.skin == .forge {
                SettingsPreviewTiles(title: "App icon", options: [(false, Text("Default")), (true, Text("Navy"))],
                                     selection: $useNavyIcon) { AppIconPreview(navy: $0) }
                    .onChangeCompat(of: useNavyIcon) { applyAppIcon($0) }
            } else {
                FormRow(label: "App icon") {
                    Picker("App icon", selection: $useNavyIcon) {
                        Text("Default").tag(false)
                        Text("Navy").tag(true)
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .appleInspiredTint("settings.controls")
                    .accessibilityLabel("App icon")
                    .onChangeCompat(of: useNavyIcon) { applyAppIcon($0) }
                }
            }
            #endif
    }

    var themeTiles: some View {
        SettingsPreviewTiles(title: "Theme", options: [
            (AppearanceMode.system.rawValue, Text("System")),
            (AppearanceMode.light.rawValue, Text("appearance.light")),
            (AppearanceMode.dark.rawValue, Text("Dark")),
        ], selection: $appearanceRaw) { raw in
            ThemePreview(mode: AppearanceMode(rawValue: raw) ?? .system)
        }
    }

    #if os(iOS)
    var colorProfileTiles: some View {
        SettingsPreviewTiles(title: "Color profile", options: [
            (NoopVisualStyle.ForgeColorProfile.colorful.rawValue, Text("Colorful")),
            (NoopVisualStyle.ForgeColorProfile.stone.rawValue, Text("Stone")),
            (NoopVisualStyle.ForgeColorProfile.slate.rawValue, Text("Slate")),
            (NoopVisualStyle.ForgeColorProfile.sage.rawValue, Text("Sage")),
            (NoopVisualStyle.ForgeColorProfile.ember.rawValue, Text("Ember")),
            (NoopVisualStyle.ForgeColorProfile.night.rawValue, Text("Night")),
        ], selection: $forgeProfileRaw) { raw in
            switch NoopVisualStyle.ForgeColorProfile.resolve(raw) {
            case .colorful: ProfilePreview(colors: [.pink, .green, .cyan])
            case .stone: ProfilePreview(colors: [Color(red: 0.91, green: 0.71, blue: 0.29), Color(red: 0.76, green: 0.46, blue: 0.20), Color(red: 0.60, green: 0.24, blue: 0.11)])
            case .slate: ProfilePreview(colors: [Color(red: 0.56, green: 0.70, blue: 0.86), Color(red: 0.40, green: 0.53, blue: 0.69), Color(red: 0.25, green: 0.37, blue: 0.52)])
            case .ember: ProfilePreview(colors: [Color(red: 0.94, green: 0.57, blue: 0.29), Color(red: 0.72, green: 0.31, blue: 0.10), Color(red: 0.36, green: 0.29, blue: 0.23)])
            case .night: ProfilePreview(colors: [Color(red: 0.24, green: 0.72, blue: 1.0), Color(red: 0.24, green: 0.86, blue: 0.59), Color(red: 0.07, green: 0.08, blue: 0.09)])
            case .sage: ProfilePreview(colors: [Color(red: 0.61, green: 0.78, blue: 0.66), Color(red: 0.45, green: 0.60, blue: 0.49), Color(red: 0.29, green: 0.42, blue: 0.32)])
            }
        }
        .onChangeCompat(of: forgeProfileRaw) { raw in
            // The profile brings its backdrop along; the switch stays the person's after that.
            showDayCycleBackground = NoopVisualStyle.ForgeColorProfile.resolve(raw) == .colorful
            NoopVisualStyle.forgeProfile = NoopVisualStyle.ForgeColorProfile.resolve(raw)
            ForgeDesignPrefs.mirrorToAppGroup()
        }
    }
    #endif

    var scoreRingTiles: some View {
        SettingsPreviewTiles(title: "Score rings", options: [
            (ScoreRingStyle.organic.rawValue, Text("Living")),
            (ScoreRingStyle.classic.rawValue, Text("Classic")),
            (ScoreRingStyle.colored.rawValue, Text("Colored")),
        ], selection: $scoreRingStyleRaw, height: 96) { raw in
            RingStylePreview(style: ScoreRingStyle.resolve(raw))
        }
    }

    /// The tab-bar switches of the Style card (shared by both looks); they carry no explanation of their own.
    @ViewBuilder
    var designTabRows: some View {
        #if os(iOS)
        // #1841: the same preference Android drives its own bar with, by name and meaning. Here
        // the SYSTEM owns the behaviour — iOS 26 minimises the tab bar to a pill on scroll rather
        // than sliding it away — so this asks for the platform's reading of the intent rather
        // than reproducing ours. Below iOS 26 the modifier is inert and the row simply does
        // nothing, which is why it is not offered there.
        if #available(iOS 26.0, *) {
            FormRow(icon: SettingsIcon("dock.rectangle"), label: "Hide tab bar") {
                Toggle("", isOn: $bottomBarAutoHide)
                    .labelsHidden()
                    .tint(StrandPalette.accent)
                    .accessibilityLabel("Hide tab bar when scrolling")
            }
            rowDivider
        }
        // Off by default: a sideways swipe inside routines, charts or a carousel also changed the
        // tab (tester report, 2026-11-25). For those who want it back, at the risk of that.
        FormRow(icon: SettingsIcon("hand.draw.fill"), label: "Swipe between tabs") {
            Toggle("", isOn: $tabSwipeEnabled)
                .labelsHidden()
                .tint(StrandPalette.accent)
                .accessibilityLabel("Swipe between tabs")
        }
        #endif
    }

    /// The new design's Style: the menus together on one card, then the coloured-icons switch as its own group
    /// with what it does as the footer under it.
    var designGroups: some View {
        SettingsListGroup(title: "Style",
                          info: Text("Light, dark or your system setting, plus accent, rings and icons.")) {
            designMenuRows
            #if os(iOS)
            designTabRows
            #endif
            SettingsToggleRow(icon: SettingsIcon("heart.square.fill"), title: "Coloured icons",
                              info: Text("Colours the icons in Settings, More, Coach and Goals like Apple Health. Charts and warnings keep their colours. Off keeps blue controls."),
                              isOn: $appleInspiredColors)
        }
    }

    /// The classic look's Style card (the new design draws `designGroups`).
    var designClassicCard: some View {
        SettingsSection(
            icon: "circle.lefthalf.filled",
            title: "Style",
            blurb: "Light, dark or your system setting, plus accent, rings and icons."
        ) {
            SettingsRowStack {
                designMenuRows
                rowDivider
                appIconColorSection
                #if os(iOS)
                rowDivider
                designTabRows
                #endif
            }
        }
    }

    @ViewBuilder
    var chartsCard: some View {
        if NoopVisualStyle.skin == .forge {
            chartGroups
        } else {
            chartsClassicCard
        }
    }

    /// The new design's charts: each choice as pictures of what it draws.
    var chartGroups: some View {
        SettingsListGroup(title: "Charts", info: Text("How charts look. The data stays the same.")) {
            SettingsPreviewTiles(title: "Chart colours",
                                 options: ChartStyle.allCases.map { ($0.rawValue, Text(verbatim: $0.label)) },
                                 selection: $chartStyleRaw, columns: 4, height: 64) { raw in
                ChartColorPreview(style: ChartStyle.resolve(raw))
            }
            SettingsPreviewTiles(title: "Sleep chart",
                                 options: SleepChartStyle.allCases.map { ($0.rawValue, Text(verbatim: $0.label)) },
                                 selection: $sleepChartStyleRaw, columns: 2) { raw in
                SleepChartPreview(style: SleepChartStyle(rawValue: raw) ?? .classic)
            }
            SettingsPreviewTiles(title: "Trend charts",
                                 options: TrendChartStyle.allCases.map { ($0.rawValue, Text(LocalizedStringKey($0.label))) },
                                 selection: $trendChartStyleRaw) { raw in
                TrendPreview(bars: raw == TrendChartStyle.bar.rawValue)
            }
        }
    }

    var chartsClassicCard: some View {
        SettingsSection(
            icon: "chart.xyaxis.line",
            title: "Charts",
            blurb: "How charts look. The data stays the same."
        ) {
            SettingsRowStack {
                FormRow(label: "Chart colours") {
                    // Default = NOOP's clean metric ramps; Classic = the throwback red→amber→green
                    // readiness scale (cool→hot zones, green→red stress); Apple Health = Apple's own
                    // system colours (systemRed/Green/Indigo/Pink). All three work in both schemes.
                    Picker("Chart colours", selection: $chartStyleRaw) {
                        ForEach(ChartStyle.allCases) { style in
                            Text(style.label).tag(style.rawValue)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .appleInspiredTint("settings.controls")
                    .accessibilityLabel("Chart colours")
                }
                rowDivider
                FormRow(label: "Sleep chart") {
                    // Classic = the per-stage timeline rows (default). Filled/Ribbon = the WHOOP-style
                    // single stepped hypnogram, filled to the baseline or as a slim band. Display-only —
                    // same stages either way; falls back to Classic on a night with no timestamped segments.
                    Picker("Sleep chart", selection: $sleepChartStyleRaw) {
                        ForEach(SleepChartStyle.allCases) { style in
                            Text(style.label).tag(style.rawValue)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .tint(StrandPalette.accent)
                    .accessibilityLabel("Sleep chart")
                }
                rowDivider
                // Trend chart style (line vs bar). Display-only: flips the Trends tab's charts between the
                // gradient line + area and value-ramp bars. The plotted data is identical either way.
                FormRow(label: "Trend charts") {
                    Picker("Trend charts", selection: $trendChartStyleRaw) {
                        ForEach(TrendChartStyle.allCases) { style in
                            Text(style.label).tag(style.rawValue)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .appleInspiredTint("settings.controls")
                    .accessibilityLabel("Trend chart style")
                }
            }
        }
    }

    @ViewBuilder
    var motionCard: some View {
        if NoopVisualStyle.skin == .forge {
            motionGroups
        } else {
            motionClassicCard
        }
    }

    /// The reduce-motion switch (shared by both looks): pose every looping animation still and stop the tilt
    /// sensor, WITHOUT requiring system Low Power Mode. Off by default; system Reduce Motion and Low Power
    /// Mode already force the same behaviour, this is the third, in-app signal.
    var reduceMotionToggle: some View {
        Toggle(isOn: $quietMotion) {
            Text("Reduce motion")
                .font(SettingsRowFont.value)
                .foregroundStyle(StrandPalette.textPrimary)
        }
        .toggleStyle(.switch)
        .tint(StrandPalette.accent)
    }

    /// The score-rings menu (shared by both looks): living organic rings, still classic arcs or flat coloured
    /// rings, for Today, the score pages, Sleep and the weekly report alike.
    var scoreRingsRow: some View {
        FormRow(label: "Score rings") {
            Picker("Score rings", selection: $scoreRingStyleRaw) {
                Text("Living").tag(ScoreRingStyle.organic.rawValue)
                Text("Classic").tag(ScoreRingStyle.classic.rawValue)
                Text("Colored").tag(ScoreRingStyle.colored.rawValue)
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .appleInspiredTint("settings.controls")
            .accessibilityLabel("Score rings")
        }
    }

    /// What the chosen ring style looks like, under the menu.
    @ViewBuilder
    var scoreRingsExplanation: some View {
        Group {
            switch ScoreRingStyle.resolve(scoreRingStyleRaw) {
            case .organic:
                Text("Living rings move and breathe.")
            case .classic:
                Text("Still rings with a soft shading. They use less battery.")
            case .colored:
                Text("Flat rings in clear colours: Charge red to green by its value, Effort blue, Rest light blue. They stand still and use less battery.")
            }
        }
        .settingsCaption()
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    #if os(iOS)
    /// The hero-movement switch (shared by both looks), display only. Off keeps the Today rings breathing on
    /// their own but stops them leaning with the phone; the global switch above still wins.
    var heroMovementToggle: some View {
        Toggle(isOn: $heroReactsToMovement) {
            Text("Motion effect")
                .font(SettingsRowFont.value)
                .foregroundStyle(StrandPalette.textPrimary)
        }
        .toggleStyle(.switch)
        .tint(StrandPalette.accent)
        .disabled(quietMotion || ScoreRingStyle.resolve(scoreRingStyleRaw).isStill)
    }
    #endif

    /// The breathing coach tile switch (shared by both looks): the one continuously animating element on
    /// Today. Subtle by design, but a permanently moving thing in peripheral vision genuinely bothers some
    /// people, so it gets its own switch (Reduce Motion suppresses it either way).
    var coachAnimationToggle: some View {
        Toggle(isOn: $coachTileBreathing) {
            Text("Coach animation")
                .font(SettingsRowFont.value)
                .foregroundStyle(StrandPalette.textPrimary)
        }
        .toggleStyle(.switch)
        .appleInspiredTint("settings.controls")
    }

    /// The new design's Motion: one group per setting, its control on the card and what it does as the footer
    /// under it. The first group carries the page's header, as the Style card does.
    var motionGroups: some View {
        SettingsListGroup(title: "Motion") {
            SettingsToggleRow(icon: SettingsIcon("tortoise.fill"), title: "Reduce motion",
                              info: Text("Holds the liquid gauges, the sky and the tilt response still, and turns off the motion sensor that drives them. Saves battery. Low Power Mode and the system Reduce Motion setting already do this."),
                              isOn: $quietMotion)
            #if os(iOS)
            SettingsToggleRow(icon: SettingsIcon("gyroscope"), title: "Motion effect",
                              info: Text("The Today rings lean and ripple as you move your phone. Off, they keep their own slow movement."),
                              isOn: $heroReactsToMovement)
                .disabled(quietMotion || ScoreRingStyle.resolve(scoreRingStyleRaw).isStill)
            #endif
            SettingsToggleRow(icon: SettingsIcon("sparkles"), title: "Coach animation",
                              info: Text("The coach tile on Today pulses gently. Off keeps it still."),
                              isOn: $coachTileBreathing)
        }
    }

    /// The classic look's Motion card (the new design draws `motionGroups`).
    var motionClassicCard: some View {
        SettingsSection(
            icon: "wind",
            title: "Motion",
            blurb: "Animations and movement on screen."
        ) {
            SettingsRowStack {
                reduceMotionToggle
                Text("Holds the liquid gauges, the sky and the tilt response still, and turns off the motion sensor that drives them. Saves battery. Low Power Mode and the system Reduce Motion setting already do this.")
                    .settingsCaption()
                    .frame(maxWidth: .infinity, alignment: .leading)

                #if os(iOS)
                rowDivider
                heroMovementToggle
                Text("The Today rings lean and ripple as you move your phone. Off, they keep their own slow movement.")
                    .settingsCaption()
                    .frame(maxWidth: .infinity, alignment: .leading)
                #endif

                rowDivider
                coachAnimationToggle
                Text("The coach tile on Today pulses gently. Off keeps it still.")
                    .settingsCaption()
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    @ViewBuilder
    var backgroundCard: some View {
        if NoopVisualStyle.skin == .forge {
            backgroundGroups
        } else {
            backgroundClassicCard
        }
    }

    /// The time-of-day sky switch of the background page (shared by both looks). On by default; off swaps the
    /// moving scene for the plain dark canvas for people who find it distracting (#698).
    var daySkyToggle: some View {
        Toggle(isOn: $showDayCycleBackground) {
            Text("Time-of-day sky")
                .font(SettingsRowFont.value)
                .foregroundStyle(StrandPalette.textPrimary)
        }
        .toggleStyle(.switch)
        .appleInspiredTint("settings.controls")
    }

    /// Which artwork the day-cycle scene shows (shared by both looks). Same ten times of day either way.
    @ViewBuilder
    var sceneMotifRow: some View {
        if NoopVisualStyle.skin == .forge {
            SettingsPreviewTiles(title: "Motif", options: [
                (SceneMotif.alps.rawValue, Text("Alps")),
                (SceneMotif.coast.rawValue, Text("Coast")),
                (SceneMotif.meadow.rawValue, Text("Meadow")),
            ], selection: $sceneMotifRaw) { raw in
                MotifPreview(motif: SceneMotif(rawValue: raw) ?? .alps)
            }
            .disabled(!showDayCycleBackground)
            .opacity(showDayCycleBackground ? 1 : 0.45)
        } else {
            sceneMotifMenuRow
        }
    }

    var sceneMotifMenuRow: some View {
        FormRow(label: "Motif") {
            Picker("Motif", selection: $sceneMotifRaw) {
                Text("Alps").tag(SceneMotif.alps.rawValue)
                Text("Coast").tag(SceneMotif.coast.rawValue)
                Text("Meadow").tag(SceneMotif.meadow.rawValue)
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .appleInspiredTint("settings.controls")
            .accessibilityLabel("Sky motif")
        }
        .disabled(!showDayCycleBackground)
    }

    /// The sky-behind-cards switch (shared by both looks): extends the sky behind the whole Today scroll so
    /// the card transparency reveals it under every card. Opt-in; pairs with the transparency below.
    var skyBehindCardsToggle: some View {
        Toggle(isOn: $skyBehindCards) {
            Text("Sky behind cards")
                .font(SettingsRowFont.value)
                // Greyed when day-cycle is off — the sky it extends isn't drawn then (Android parity).
                .foregroundStyle(showDayCycleBackground ? StrandPalette.textPrimary : StrandPalette.textTertiary)
        }
        .toggleStyle(.switch)
        .appleInspiredTint("settings.controls")
        .disabled(!showDayCycleBackground)
    }

    /// The transparent-cards switch (shared by both looks): a quick on/off over the SAME `cardOpacityPercent`
    /// as the slider, so it stays in lock-step with it. `isOn` is derived from the opacity.
    var transparentCardsToggle: some View {
        Toggle(isOn: Binding(
            get: { cardOpacityPercent < 100 },
            set: { on in cardOpacityPercent = on ? (cardOpacityPercent >= 100 ? 70 : cardOpacityPercent) : 100 }
        )) {
            Text("Transparent cards")
                .font(SettingsRowFont.value)
                .foregroundStyle(StrandPalette.textPrimary)
        }
        .toggleStyle(.switch)
        .tint(StrandPalette.accent)
    }

    /// The card-transparency slider (shared by both looks). It shows TRANSPARENCY (0 = solid, 100 = clear);
    /// the stored value is the OPACITY percent. Reactive `@AppStorage`, so every card updates live as you drag.
    var cardTransparencySlider: some View {
        VStack(alignment: .leading, spacing: NoopMetrics.space3) {
            HStack {
                Text("Card transparency")
                    .font(SettingsRowFont.value)
                    .foregroundStyle(StrandPalette.textPrimary)
                Spacer()
                Text("\(100 - cardOpacityPercent)%")
                    .font(StrandFont.subhead)
                    .foregroundStyle(StrandPalette.accent)
            }
            Slider(
                value: Binding(
                    get: { Double(100 - cardOpacityPercent) },
                    set: { cardOpacityPercent = 100 - Int($0.rounded()) }
                ),
                in: 0...100, step: 1
            )
            .appleInspiredTint("settings.controls")
        }
    }

    /// The new design's background page: one group per setting, its control on the card and what it does as
    /// the footer under it. A sub-option (the motif, the transparency slider) stays on its parent's card.
    var backgroundGroups: some View {
        VStack(alignment: .leading, spacing: NoopMetrics.sectionSpacing) {
            SettingsListGroup(title: "Background",
                              info: Text("A sky that follows the time of day, behind Today, Sleep and other screens. Off gives a plain dark background.")
                              + Text.paragraphBreak
                              + Text("Extends the sky behind every card, so transparent cards let it show through. Needs the time-of-day sky.")) {
                daySkyToggle
                sceneMotifRow
                skyBehindCardsToggle
                transparentCardsToggle
                cardTransparencySlider
            }
            SettingsList {
                backgroundImageControls
            }
        }
    }

    /// The classic look's background card (the new design draws `backgroundGroups`).
    var backgroundClassicCard: some View {
        SettingsSection(
            icon: "photo.on.rectangle",
            title: "Background",
            blurb: "What sits behind the cards."
        ) {
            SettingsRowStack {
                daySkyToggle
                Text("A sky that follows the time of day, behind Today, Sleep and other screens. Off gives a plain dark background.")
                    .settingsCaption()
                    .frame(maxWidth: .infinity, alignment: .leading)

                sceneMotifRow

                rowDivider
                skyBehindCardsToggle
                Text("Extends the sky behind every card, so transparent cards let it show through. Needs the time-of-day sky.")
                    .settingsCaption()
                    .frame(maxWidth: .infinity, alignment: .leading)

                rowDivider
                transparentCardsToggle
                Text("Let the background show through every card. Tune how much just below.")
                    .settingsCaption()
                    .frame(maxWidth: .infinity, alignment: .leading)

                cardTransparencySlider
                Text("How see-through the cards (Heart Rate, Key Metrics, Recovery Vitals, …) are. Left = solid, right = clear.")
                    .settingsCaption()
                    .frame(maxWidth: .infinity, alignment: .leading)

                rowDivider
                backgroundImageControls
            }
        }
    }

    var appIconColorToggle: some View {
        Toggle(isOn: $appleInspiredColors) {
            Text("Coloured icons")
                .font(SettingsRowFont.value)
                .foregroundStyle(StrandPalette.textPrimary)
        }
        .toggleStyle(.switch)
        .appleInspiredTint("settings.appearance")
    }

    var appIconColorSection: some View {
        VStack(alignment: .leading, spacing: 4) {
            appIconColorToggle
            Text("Colours the icons in Settings, More, Coach and Goals like Apple Health. Charts and warnings keep their colours. Off keeps blue controls.")
                .settingsCaption()
        }
    }

    #if os(iOS)
    /// Apply the alternate-icon choice. Runs on the main actor (UIKit requirement) and tolerates the
    /// no-op cases (already-set, unsupported); on failure it surfaces the error and reverts the toggle
    /// so the control never disagrees with what's actually on the Home Screen.
    func applyAppIcon(_ useNavy: Bool) {
        Task { @MainActor in
            let target = useNavy ? "AppIcon-Navy" : nil
            // No-op if iOS already shows the requested icon (avoids a needless system prompt).
            guard UIApplication.shared.supportsAlternateIcons,
                  UIApplication.shared.alternateIconName != target else { return }
            do {
                try await UIApplication.shared.setAlternateIconName(target)
            } catch {
                useNavyIcon = !useNavy
                backupAlertTitle = String(localized: "Couldn't change the app icon")
                backupAlertMessage = error.localizedDescription
                showBackupAlert = true
            }
        }
    }
    #endif
}

// MARK: - Custom accent colour bridge

private extension Color {
    /// sRGB hex (`#RRGGBB`) for persisting a `ColorPicker` selection into `AccentColor.customHexKey`.
    /// Falls back to nil if the colour can't resolve to sRGB (the caller then keeps the default).
    var noopAccentHex: String? {
        #if os(iOS)
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        guard UIColor(self).getRed(&r, green: &g, blue: &b, alpha: &a) else { return nil }
        #elseif os(macOS)
        guard let ns = NSColor(self).usingColorSpace(.sRGB) else { return nil }
        let r = ns.redComponent, g = ns.greenComponent, b = ns.blueComponent
        #endif
        return String(format: "#%02X%02X%02X",
                      Int((r * 255).rounded()), Int((g * 255).rounded()), Int((b * 255).rounded()))
    }
}
