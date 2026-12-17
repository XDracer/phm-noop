import SwiftUI
import UniformTypeIdentifiers
import StrandDesign
import WhoopStore
import UserNotifications

// MARK: - OnboardingWizard
//
// A full-screen, paged onboarding + pairing flow for NOOP. Cinematic and calm:
// a dark surfaceBase substrate with a slow ambient glow, a bottom progress "thread"
// that fills as you advance, Back always available, and a forward CTA per step.
//
// Steps:
//  1 Welcome           — NOOP + "Forge your form, day by day."
//  2 What it does      — 3 calm value slides
//  3 Bluetooth priming — explain BEFORE the OS prompt
//  4 Wear & wake       — put your strap on, make sure it's charged
//  5 Scan              — radar sweep; auto-scans, Scan retries via model.scan()
//  6 Bonding           — celebration when live.bonded (a RecoveryRing blooms in)
//  7 Profile           — age / sex / weight / height bound to ProfileStore
//  8 Import (optional)  — WHOOP / Apple Health import from the wizard
//  9 Done              — "Your thread starts here." → onFinished()
//
// Presentation is wired centrally; this view only calls onFinished() when complete.

public struct OnboardingWizard: View {

    /// Called when the user finishes (or skips to the end of) onboarding.
    public var onFinished: () -> Void

    public init(onFinished: @escaping () -> Void) {
        self.onFinished = onFinished
    }

    // NOTE: the root deliberately does NOT observe the fast-updating model/live/profile
    // env objects — doing so re-rendered the whole animated wizard on every HR tick and
    // caused flicker. Child steps observe what they need; a hidden BondWatcher (below)
    // handles the bond→celebration transition without re-rendering the root.

    private enum Step: Int, CaseIterable {
        case welcome, what, expectations, bluetooth, wear, scan, bonded, profile, priorities, tiles, importData, backup,
             memory, notifications, appearance, done

        var isFirst: Bool { self == .welcome }
        var isLast: Bool { self == .done }

        /// The steps this platform walks. What matters to the wearer, the tiles it proposes and the backup are the
        /// phone's (onboarding round 7): the Mac has no Forge Today and keeps its backup in its own pane.
        static var flow: [Step] {
            #if os(iOS)
            return allCases
            #else
            return allCases.filter { ![.priorities, .tiles, .backup, .memory].contains($0) }
            #endif
        }

        var index: Int { Self.flow.firstIndex(of: self) ?? 0 }
    }

    /// The packages picked on the priorities step, in the order they were tapped (onboarding round 7).
    @State private var picked: [OnboardingPackage] = []
    /// Tiles the wearer took off the proposal on the tiles step.
    @State private var droppedTiles: Set<OnboardingTile> = []

    @State private var step: Step = Self.initialStep
    @ObservedObject private var ambience = OnboardingAmbience.shared
    @Environment(\.scenePhase) private var scenePhase

    /// `--onboarding-step <name>` in a DEBUG build opens the wizard on that step, for simulator checks.
    private static var initialStep: Step {
        #if DEBUG
        let args = CommandLine.arguments
        if let i = args.firstIndex(of: "--onboarding-step"), i + 1 < args.count,
           let match = Step.allCases.first(where: { "\($0)" == args[i + 1] }) {
            return match
        }
        #endif
        return .welcome
    }
    @State private var glow = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Low Power Mode / "Reduce motion in NOOP" pose these looping glows still too. Onboarding is
    /// first-run only, but a `repeatForever` is a `repeatForever` wherever it lives.
    @ObservedObject private var motion = NoopMotionState.shared
    private var poseStill: Bool { motion.poseStill(reduceMotion) }

    public var body: some View {
        ZStack {
            background
            #if os(iOS)
            // The day the steps walk through (onboarding round 7): first light on the first page, the summit at the end.
            OnboardingDayPicture(progress: progress, still: poseStill, hero: step == .welcome || step == .done)
            #endif

            VStack(spacing: 0) {
                // Top chrome: a small back affordance + a step counter.
                topBar
                    .padding(.horizontal, 36)
                    .padding(.top, 42)

                // The paged content.
                ZStack {
                    switch step {
                    case .welcome:    WelcomeStep()
                    case .what:       WhatItDoesStep()
                    case .expectations: ExpectationsStep()
                    case .bluetooth:  BluetoothStep()
                    case .wear:       WearStep()
                    case .scan:       ScanStep(advance: advance)
                    case .bonded:     BondedStep()
                    case .profile:    ProfileStep()
                    case .priorities: PrioritiesStep(picked: $picked)
                    case .tiles:      TilesStep(tiles: OnboardingPackage.tiles(for: picked), dropped: $droppedTiles)
                    case .importData: ImportStep()
                    case .backup:     BackupStep()
                    case .memory:     MemoryStep()
                    case .notifications: NotificationsStep()
                    case .appearance: AppearanceStep()
                    case .done:       DoneStep()
                    }
                }
                .frame(maxWidth: 620, maxHeight: .infinity)
                .transition(stepTransition)
                .id(step)                       // re-runs the transition per step
                .padding(.horizontal, 40)

                // Bottom: the thread (progress) + the forward CTA.
                bottomBar
                    .padding(.horizontal, 40)
                    .padding(.top, 24)
                    .padding(.bottom, 36)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(StrandPalette.surfaceBase.ignoresSafeArea())
        // Reduce Motion: leave the ambient bloom at its resting frame (no breathing).
        .onAppear {
            if !poseStill { glow = true }
            ambience.follow(progress: progress)
            ambience.resumeIfWanted()
        }
        // The sound walks through the day with the steps.
        .onChangeCompat(of: step) { _ in ambience.follow(progress: progress) }
        // The sound belongs to the onboarding on screen: quiet in the background, gone once the wizard is.
        .onChangeCompat(of: scenePhase) { phase in
            if phase == .active { ambience.resumeIfWanted() } else { ambience.pause() }
        }
        .onDisappear { ambience.finish() }
        // Isolated live observation — a hidden watcher slides Scan → celebration on bond
        // without subscribing the whole wizard to per-tick updates.
        .background(BondWatcher(onBonded: handleBond))
    }

    private func handleBond() {
        if step == .scan { withAnimation(StrandMotion.hero) { step = .bonded } }
    }

    // MARK: Backgrounds

    private var background: some View {
        ZStack {
            StrandPalette.surfaceBase
            // A slow ambient bloom that breathes — the substrate feels alive. Kept subtle
            // (≈⅓ the old gold opacity) so it's a minimal gold hint, not a wash.
            RadialGradient(
                colors: [StrandPalette.glowAmbient.opacity(0.18), .clear],
                center: .center,
                startRadius: 40,
                endRadius: glow ? 620 : 480
            )
            .blendMode(.plusLighter)
            .opacity(glow ? 0.4 : 0.28)
            .animation(StrandMotion.breathe(reduced: poseStill), value: glow)
            .ignoresSafeArea()

            // A faint indigo wash from the top — instrument-grade depth.
            LinearGradient(
                colors: [StrandPalette.accentMuted.opacity(0.20), .clear],
                startPoint: .top,
                endPoint: .center
            )
            .ignoresSafeArea()
        }
    }

    // MARK: Top bar

    private var topBar: some View {
        HStack {
            if step.isFirst {
                Color.clear.frame(width: 64, height: 44)
            } else {
                Button(action: back) {
                    HStack(spacing: 6) {
                        Image(systemName: "chevron.left")
                        Text("Back")
                    }
                    .font(StrandFont.subhead)
                    .foregroundStyle(StrandPalette.textSecondary)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Back")
            }

            Spacer()

            // The calm sound, always one tap away (onboarding round 7); on from the start, switching it off is
            // remembered. A full 44-point target.
            Button { ambience.toggle(); ambience.follow(progress: progress) } label: {
                Image(systemName: ambience.enabled ? "speaker.wave.2.fill" : "speaker.slash.fill")
                    .font(StrandFont.subhead)
                    .foregroundStyle(ambience.enabled ? StrandPalette.forgeEmber : StrandPalette.textTertiary)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(ambience.enabled ? "Sound off" : "Calm sound"))

            Text("\(step.index + 1) / \(Step.flow.count)")
                .font(StrandFont.captionNumber)
                .foregroundStyle(StrandPalette.textTertiary)
        }
    }

    // MARK: Bottom bar (the thread + CTA)

    @ViewBuilder
    private var bottomBar: some View {
        VStack(spacing: 28) {
            ThreadProgress(progress: progress)
                .frame(height: 3)
                .frame(maxWidth: 620)

            HStack(spacing: 14) {
                PrimaryButton(title: ctaTitle, systemImage: ctaIcon, action: primaryAction)
                    .frame(maxWidth: .infinity)
            }
            .frame(maxWidth: 620)
        }
    }

    private var progress: Double {
        guard Step.flow.count > 1 else { return 1 }
        return Double(step.index) / Double(Step.flow.count - 1)
    }

    private var ctaTitle: String {
        switch step {
        case .welcome:    return String(localized: "Get Started")
        case .what:       return String(localized: "Continue")
        case .expectations: return String(localized: "I understand")
        case .bluetooth:  return String(localized: "Continue")
        case .wear:       return String(localized: "I'm wearing it")
        case .scan:       return String(localized: "Continue")
        case .bonded:     return String(localized: "Continue")
        case .profile:    return String(localized: "Save & Continue")
        case .priorities: return picked.isEmpty ? String(localized: "Skip for now") : String(localized: "Continue")
        case .tiles:      return String(localized: "Set up my Today")
        case .importData: return String(localized: "Continue")
        case .backup:     return String(localized: "Continue")
        case .memory:     return String(localized: "Continue")
        case .notifications: return String(localized: "Continue")
        case .appearance: return String(localized: "Continue")
        case .done:       return String(localized: "Enter NOOP Forge")
        }
    }

    private var ctaIcon: String? {
        switch step {
        case .done:    return "arrow.right"
        case .bonded:  return "checkmark"
        default:       return nil
        }
    }

    private func primaryAction() {
        if step.isLast {
            ambience.finish()
            #if os(iOS)
            // The tour on Today starts as the onboarding ends (round 7): four things to do once, by hand.
            HelpTour.start()
            // Someone who chose no look gets Night, the PHM build's own look.
            if UserDefaults.standard.object(forKey: NoopVisualStyle.ForgeColorProfile.storageKey) == nil {
                ForgeLook.night.apply()
                ForgeDesignPrefs.applyStoredProfile()
            }
            #endif
            onFinished()
        } else {
            advance()
        }
    }

    // MARK: Navigation

    /// Leaving the Notifications step is the one point in onboarding where we actually ask the OS for
    /// notification permission — everything before this only explained why (the `NotificationsStep`
    /// card). Without this, NOOP never showed up under Settings → Notifications at all unless a user
    /// later found and enabled one of the opt-in automations (wind-down, battery, illness) buried in
    /// More → Alarms/Automations, each of which lazily requests on its own toggle. Mirrors the Android
    /// onboarding's `OnboardingPage.Notifications` step (`OnboardingScreen.kt`): request only if not
    /// already determined (so a re-run/upgrade doesn't re-prompt), and advance once the OS dialog is
    /// dismissed either way — the per-feature toggles still handle a later denial on their own.
    private func advance() {
        guard step != .notifications else {
            UNUserNotificationCenter.current().getNotificationSettings { settings in
                guard settings.authorizationStatus == .notDetermined else {
                    Task { @MainActor in advanceStep() }
                    return
                }
                UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in
                    Task { @MainActor in advanceStep() }
                }
            }
            return
        }
        advanceStep()
    }

    private func advanceStep() {
        if step == .tiles { applyTiles() }
        let flow = Step.flow
        guard step.index + 1 < flow.count else { ambience.finish(); onFinished(); return }
        withAnimation(StrandMotion.gentle) { step = flow[step.index + 1] }
    }

    private func back() {
        guard step.index > 0 else { return }
        withAnimation(StrandMotion.gentle) { step = Step.flow[step.index - 1] }
    }

    /// Leaving the tiles step sets Today up: the kept tiles in their proposed order replace the first set, and
    /// the picks are kept so the app knows what matters to the wearer.
    private func applyTiles() {
        OnboardingPriorities.save(picked)
        #if os(iOS)
        let kept = OnboardingPackage.tiles(for: picked).filter { !droppedTiles.contains($0) }
        // Every tile dropped leaves Today's default layout rather than an empty page.
        let widgets = kept.compactMap(ForgeTodayWidget.init(onboarding:))
        if !widgets.isEmpty { ForgeTodayWidgetStore.shared.replace(with: widgets) }
        #endif
    }

    private var stepTransition: AnyTransition {
        .asymmetric(
            insertion: .move(edge: .trailing).combined(with: .opacity),
            removal: .move(edge: .leading).combined(with: .opacity)
        )
    }
}

/// Hidden, isolated observer — re-renders on live updates (it's just Color.clear, so no
/// visible cost) and fires `onBonded` when the strap bonds, keeping the main wizard body
/// out of the per-tick re-render path that caused flicker.
private struct BondWatcher: View {
    @EnvironmentObject private var live: LiveState
    let onBonded: () -> Void
    var body: some View {
        Color.clear.onChangeCompat(of: live.bonded) { newValue in if newValue { onBonded() } }
    }
}

// MARK: - Step 1 · Welcome

/// The NOOP Forge mark the onboarding opens and closes with (owner 2026-11-28): the app icon itself, as it sits on
/// the home screen, in its light or dark form.
private struct ForgeWelcomeMark: View {
    var size: CGFloat = 120
    var body: some View {
        #if os(iOS)
        let shape = RoundedRectangle(cornerRadius: size * 0.225, style: .continuous)
        Image("forge-welcome-icon")
            .resizable()
            .interpolation(.high)
            .frame(width: size, height: size)
            .clipShape(shape)
            .overlay(shape.strokeBorder(.white.opacity(0.12), lineWidth: 0.5))
            .shadow(color: StrandPalette.forgeEmber.opacity(0.35), radius: 16, y: 6)
            .accessibilityHidden(true)
        #else
        ForgeMark(size: size * 0.8)
        #endif
    }
}

private struct WelcomeStep: View {
    @State private var appear = false
    private var welcomeMark: some View { ForgeWelcomeMark() }

    var body: some View {
        StepShell {
            VStack(spacing: 24) {
                Spacer()
                // The NOOP Forge mark (owner 2026-11-28): the app icon itself, as it sits on the home screen, in its
                // light or dark form. It draws in with a calm scale and fade.
                welcomeMark
                    .scaleEffect(appear ? 1 : 0.92)
                    .opacity(appear ? 1 : 0)
                // The Forge line (owner 2026-11-28: "einen motivierenden Satz"): the promise of the name, said once
                // and big, with the privacy promise in the sentence under it.
                Text("Forge your form, day by day.")
                    .font(StrandFont.title1)
                    .foregroundStyle(StrandPalette.textPrimary)
                    .multilineTextAlignment(.center)
                    .opacity(appear ? 1 : 0)
                Text("Your strap measures, NOOP Forge shows what to do with it. Everything stays on \(Platform.deviceNounPhrase).")
                    .font(StrandFont.body)
                    .foregroundStyle(StrandPalette.textSecondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 420)
                    .opacity(appear ? 1 : 0)
                // The calm sound plays from the start; this says so and turns it off with one tap.
                WelcomeSoundInvite()
                    .opacity(appear ? 1 : 0)
                Spacer()
            }
        }
        .onAppear { withAnimation(StrandMotion.hero) { appear = true } }
    }
}

// MARK: - Step 2 · What it does

private struct WhatItDoesStep: View {
    private struct Slide: Identifiable {
        let id = UUID()
        let icon: String
        /// Its colour as an `AppleInspiredColorRole`, drawn as the onboarding's own symbol tile.
        let role: String
        let title: String
        let body: String
    }

    private let slides: [Slide] = [
        .init(icon: "circle.dashed.inset.filled",
              role: "green",
              title: String(localized: "Your day in three numbers"),
              body: String(localized: "Charge, Effort and Rest show how ready you are, how much you did and how well you slept.")),
        .init(icon: "waveform.path.ecg",
              role: "red",
              title: String(localized: "Your pulse, live"),
              body: String(localized: "Connect a WHOOP, a chest strap or a gym machine and see every beat as it happens. Your history from WHOOP, Apple Health, Oura, Fitbit or Garmin comes along.")),
        .init(icon: "lock.shield",
              role: "blue",
              title: String(localized: "Your data stays with you"),
              body: String(localized: "Everything is stored on \(Platform.deviceNounPhrase). No account, no cloud, nobody reading along.")),
    ]

    var body: some View {
        StepShell(title: String(localized: "What NOOP does"), subtitle: String(localized: "Three things up front.")) {
            VStack(spacing: 14) {
                ForEach(Array(slides.enumerated()), id: \.element.id) { index, slide in
                    SlideRow(slide: slide, index: index)
                }
            }
        }
    }

    private struct SlideRow: View {
        let slide: Slide
        let index: Int
        @State private var shown = false
        var body: some View {
            StrandCard {
                HStack(spacing: 16) {
                    OnboardingIcon(symbol: slide.icon, role: slide.role, size: 44)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(slide.title)
                            .font(StrandFont.headline)
                            .foregroundStyle(StrandPalette.textPrimary)
                        Text(slide.body)
                            .font(StrandFont.subhead)
                            .foregroundStyle(StrandPalette.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }
            }
            .opacity(shown ? 1 : 0)
            .offset(y: shown ? 0 : 14)
            .onAppear {
                withAnimation(StrandMotion.gentle.delay(Double(index) * 0.10)) { shown = true }
            }
        }
    }
}

// MARK: - Step 2.5 · What to expect (independent / experimental / 5-MG framing)

private struct ExpectationsStep: View {
    @State private var shown = false
    /// The rows' colours in turn, so each reads as its own point, as the choices later in the flow do.
    static let roles = ["purple", "blue", "orange", "teal", "pink"]
    var body: some View {
        StepShell(title: String(localized: "What to expect"),
                  subtitle: String(localized: "So nothing surprises you later.")) {
            VStack(spacing: 12) {
                ForEach(Array(AppChangelog.expectations.enumerated()), id: \.element.id) { index, e in
                    HStack(alignment: .top, spacing: 14) {
                        OnboardingIcon(symbol: e.icon, role: Self.roles[index % Self.roles.count], size: 32)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(e.title).font(StrandFont.headline)
                                .foregroundStyle(StrandPalette.textPrimary)
                            Text(e.body).font(StrandFont.subhead)
                                .foregroundStyle(StrandPalette.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(14)
                    .frame(maxWidth: 520, alignment: .leading)
                    .background(NoopPanelSurface(cornerRadius: 14))
                    .opacity(shown ? 1 : 0)
                    .offset(y: shown ? 0 : 8)
                    .animation(StrandMotion.gentle.delay(Double(index) * 0.08), value: shown)
                }

                #if os(iOS)
                // The iPhone-only reality: this is a sideloaded build, so set the re-sign + unlock
                // expectation up front rather than letting it surprise people later (#222 / cert expiry).
                expectationRow(
                    icon: "iphone.gen3",
                    title: String(localized: "Installed outside the App Store"),
                    body: String(localized: "On iPhone this is a sideloaded build. Re-sign it about every 7 days on a free Apple ID (longer on a paid account). After your phone reboots, unlock it once so NOOP can read and sync its data.")
                )
                .opacity(shown ? 1 : 0)
                .offset(y: shown ? 0 : 8)
                .animation(StrandMotion.gentle.delay(Double(AppChangelog.expectations.count) * 0.08), value: shown)
                #endif
            }
        }
        .onAppear { shown = true }
    }

    /// One expectation callout, matching the data-driven rows above so the iOS-only addition is visually
    /// identical to the rest of the list.
    private func expectationRow(icon: String, title: String, body: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            OnboardingIcon(symbol: icon, role: "indigo", size: 32)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(StrandFont.headline)
                    .foregroundStyle(StrandPalette.textPrimary)
                Text(body).font(StrandFont.subhead)
                    .foregroundStyle(StrandPalette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .frame(maxWidth: 520, alignment: .leading)
        .background(NoopPanelSurface(cornerRadius: 14))
    }
}

// MARK: - Step 3 · Bluetooth priming

private struct BluetoothStep: View {
    @State private var pulse = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Low Power Mode / "Reduce motion in NOOP" pose these looping glows still too. Onboarding is
    /// first-run only, but a `repeatForever` is a `repeatForever` wherever it lives.
    @ObservedObject private var motion = NoopMotionState.shared
    private var poseStill: Bool { motion.poseStill(reduceMotion) }
    var body: some View {
        StepShell(title: String(localized: "Before we connect"),
                  subtitle: String(localized: "\(Platform.deviceNoun) will ask for Bluetooth in a moment.")) {
            VStack(spacing: 24) {
                ZStack {
                    Circle()
                        .stroke(StrandPalette.accent.opacity(0.25), lineWidth: 2)
                        .frame(width: 120, height: 120)
                        .scaleEffect(pulse ? 1.25 : 0.9)
                        .opacity(pulse ? 0 : 0.8)
                    Circle()
                        .fill(StrandPalette.accentMuted.opacity(0.5))
                        .frame(width: 86, height: 86)
                    Image(systemName: "wave.3.right")
                        .font(.system(size: 34, weight: .semibold))
                        .foregroundStyle(StrandPalette.accent)
                }
                .frame(height: 130)

                InfoCard(
                    icon: "lock.fill",
                    role: "green",
                    title: String(localized: "Nothing leaves your \(Platform.deviceNoun)"),
                    message: String(localized: "NOOP talks to your strap directly over Bluetooth. No server in between: every reading stays on this device.")
                )

                Text("When the system prompt appears, choose Allow so NOOP can find your strap.")
                    .font(StrandFont.subhead)
                    .foregroundStyle(StrandPalette.textSecondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 460)
            }
        }
        .onAppear { if !poseStill { withAnimation(StrandMotion.breathe) { pulse = true } } }
    }
}

// MARK: - Step 4 · Wear & wake

private struct WearStep: View {
    var body: some View {
        StepShell(title: String(localized: "Put your strap on"),
                  subtitle: String(localized: "And make sure it's charged.")) {
            VStack(spacing: 22) {
                ZStack {
                    Circle()
                        .fill(StrandPalette.accent.opacity(0.16))
                        .frame(width: 130, height: 130)
                        .blur(radius: 24)
                    Image(systemName: "applewatch.side.right")
                        .font(.system(size: 58, weight: .regular))
                        .foregroundStyle(StrandPalette.textPrimary)
                }
                .frame(height: 140)

                VStack(spacing: 12) {
                    Checkline(text: String(localized: "Wear it snug on your wrist or bicep, sensor against skin."))
                    Checkline(text: String(localized: "Give it a few minutes of charge if the battery is low."))
                    Checkline(text: String(localized: "Keep it within about a metre of \(Platform.deviceNounPhrase)."))
                }
                .frame(maxWidth: 440)
            }
        }
    }
}

// MARK: - Step 5 · Scan (radar sweep + reassurance)

private struct ScanStep: View {
    let advance: () -> Void
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var live: LiveState

    @State private var scanning = false
    @State private var showHelp = false

    /// Which strap to look for — shared with the Live screen via the same key.
    @AppStorage("selectedWhoopModel") private var selectedModelRaw = WhoopModel.whoop4.rawValue
    private var selectedModel: WhoopModel { WhoopModel(rawValue: selectedModelRaw) ?? .whoop4 }

    var body: some View {
        StepShell(title: String(localized: "Find your strap"),
                  subtitle: live.bonded ? String(localized: "Connected. Let's go.") : String(localized: "Pick your strap below, then tap Scan. NOOP will find it.")) {
            VStack(spacing: 24) {
                RadarSweep(active: scanning && !live.bonded, bonded: live.bonded)
                    .frame(width: 220, height: 220)

                statusLine

                if !live.bonded {
                    VStack(spacing: 8) {
                        Text("Which strap are you pairing?").font(StrandFont.caption)
                            .foregroundStyle(StrandPalette.textSecondary)
                        SegmentedPillControl(
                            WhoopModel.allCases,
                            selection: Binding(
                                get: { selectedModel },
                                set: { restartScan(for: $0) }
                            ),
                            label: { $0.displayName }
                        )
                    }

                    // Proactive 5/MG guidance (#130): the strap bonds to one host at a time, so a scan
                    // here finds nothing while it's still paired in the official WHOOP app.
                    if selectedModel == .whoop5mg {
                        Text("WHOOP 5.0/MG pairs with one app at a time. If nothing is found, make sure no other phone or app is connected to it, then Scan. Keep the strap away from the official WHOOP app: it can install firmware that locks the strap for NOOP.")
                            .font(StrandFont.footnote)
                            .foregroundStyle(StrandPalette.textSecondary)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: 360)
                    }

                    Button(action: { startScan() }) {
                        Label(scanning ? "Scanning…" : "Scan", systemImage: "dot.radiowaves.left.and.right")
                    }
                    .buttonStyle(SecondaryButtonStyle())
                    .disabled(scanning)

                    DisclosureToggle(open: $showHelp, label: String(localized: "Don't see it?"))

                    if showHelp { reassurance }

                    // WHOOP is NOOP's primary band, so onboarding leads with it — but it isn't required.
                    // Make that obvious so a non-WHOOP user doesn't feel stuck here: they can continue now
                    // and pair a heart-rate strap or import data afterwards (in Devices / Data Sources).
                    Text("No WHOOP? You can still continue. Pair a heart-rate strap (Polar, Wahoo, Coospo, Garmin HRM…) or a gym machine under Devices, or import from WHOOP, Apple Health, Oura, Fitbit, Garmin and more under Data Sources. You can do either any time.")
                        .font(StrandFont.footnote)
                        .foregroundStyle(StrandPalette.textSecondary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: 360)
                }
            }
        }
        .onDisappear { scanning = false }
    }

    private var statusLine: some View {
        Group {
            if live.bonded {
                StatePill("Connected", tone: .positive)
            } else if live.connected {
                StatePill("Connecting…", tone: .warning, pulsing: true)
            } else if scanning {
                StatePill("Searching", tone: .accent, pulsing: true)
            } else {
                StatePill("Ready to scan", tone: .neutral, showsDot: false)
            }
        }
    }

    private func startScan(model scanModel: WhoopModel? = nil) {
        let modelToScan = scanModel ?? selectedModel
        scanning = true
        showHelp = false
        model.scan(model: modelToScan)
        // Surface the reassurance card if we haven't bonded after a calm beat.
        DispatchQueue.main.asyncAfter(deadline: .now() + 12) {
            if !live.bonded {
                scanning = false
                withAnimation(StrandMotion.gentle) { showHelp = true }
            }
        }
    }

    private func restartScan(for newModel: WhoopModel) {
        selectedModelRaw = newModel.rawValue
        guard !live.bonded else { return }
        model.disconnect()
        startScan(model: newModel)
    }

    // The calm, never-alarmist "can't find it" card.
    private var reassurance: some View {
        StrandCard {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 10) {
                    Image(systemName: "info.circle.fill")
                        .foregroundStyle(StrandPalette.statusWarningForeground)
                    Text("Don't see it? That's normal.")
                        .font(StrandFont.headline)
                        .foregroundStyle(StrandPalette.textPrimary)
                }

                Text("WHOOP straps don't appear in your \(Platform.deviceNoun)'s Bluetooth settings. They advertise on a custom profile that only apps like NOOP can find, so there's nothing to pair there, and you shouldn't try.")
                    .font(StrandFont.subhead)
                    .foregroundStyle(StrandPalette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)

                Divider().overlay(StrandPalette.hairline)

                VStack(alignment: .leading, spacing: 10) {
                    Checkline(text: String(localized: "It's charged and worn. The sensor needs skin contact to wake."))
                    Checkline(text: String(localized: "It isn't held by the WHOOP phone app. Only one host at a time: close the app or turn off its Bluetooth."))
                    Checkline(text: String(localized: "It's within about a metre of \(Platform.deviceNounPhrase)."))
                }

                Button(action: retry) {
                    Label("Try again", systemImage: "arrow.clockwise")
                }
                .buttonStyle(SecondaryButtonStyle())
                .padding(.top, 2)
            }
        }
        .frame(maxWidth: 480)
        .transition(.opacity.combined(with: .move(edge: .bottom)))
    }

    private func retry() {
        withAnimation(StrandMotion.gentle) { showHelp = false }
        startScan()
    }
}

// MARK: - Step 6 · Bonding celebration

private struct BondedStep: View {
    @EnvironmentObject private var live: LiveState
    @State private var bloom = false
    var body: some View {
        StepShell {
            VStack(spacing: 26) {
                Spacer()
                ZStack {
                    Circle()
                        .fill(StrandPalette.statusPositive)
                        .frame(width: 160, height: 160)
                        .blur(radius: 70)
                        .opacity(bloom ? 0.5 : 0.0)
                        .blendMode(.plusLighter)
                    // A ring materialises — a taste of the signature component.
                    RecoveryRing(score: 100, supporting: nil, diameter: 200, lineWidth: 14, showsLabel: false)
                        .scaleEffect(bloom ? 1 : 0.7)
                        .opacity(bloom ? 1 : 0)
                    Image(systemName: "checkmark")
                        .font(.system(size: 44, weight: .bold))
                        .foregroundStyle(StrandPalette.statusPositive)
                        .scaleEffect(bloom ? 1 : 0.4)
                        .opacity(bloom ? 1 : 0)
                }
                .frame(height: 210)

                VStack(spacing: 8) {
                    Text("You're connected.")
                        .font(StrandFont.title1)
                        .foregroundStyle(StrandPalette.textPrimary)
                    Text(batteryLine)
                        .font(StrandFont.body)
                        .foregroundStyle(StrandPalette.textSecondary)
                    // The first real moment (onboarding round 7): the wearer's own heart, live, before anything else.
                    if let bpm = live.heartRate {
                        Label(String(localized: "Your heart right now: \(bpm) beats a minute."), systemImage: "heart.fill")
                            .font(StrandFont.headline)
                            .foregroundStyle(StrandPalette.statusPositive)
                            .contentTransition(.numericText())
                            .padding(.top, 6)
                    }
                }
                .opacity(bloom ? 1 : 0)
                Spacer()
            }
        }
        .onAppear { withAnimation(StrandMotion.hero) { bloom = true } }
    }

    private var batteryLine: String {
        // Rounded through the shared seam so onboarding and the Devices card agree on one charge.
        if let pct = LiveConsoleReadout.batteryPercent(activeIsWhoop: true, whoopPct: live.batteryPct, ringPct: nil) {
            return String(localized: "Your strap is bonded · \(pct)% battery.")
        }
        return String(localized: "Your strap is bonded and ready to stream.")
    }
}

// MARK: - Step 7 · Profile

private struct ProfileStep: View {
    @EnvironmentObject private var profile: ProfileStore

    // The stored profile is always SI. Body measurements and exercise distance can follow the regional
    // conventions independently; an unset distance choice follows the body choice for compatibility.
    @AppStorage(UnitPrefs.systemKey) private var unitSystemRaw = UnitSystem.metric.rawValue
    @AppStorage(UnitPrefs.distanceSystemKey) private var distanceSystemRaw = ""
    private var unitSystem: UnitSystem { UnitSystem(rawValue: unitSystemRaw) ?? .metric }
    private var distanceUnitSystem: UnitSystem {
        UnitPrefs.resolveDistance(system: unitSystem, override: distanceSystemRaw)
    }
    private var distanceSystemBinding: Binding<String> {
        Binding(get: { distanceUnitSystem.rawValue }, set: { distanceSystemRaw = $0 })
    }

    private let sexes: [(String, String)] = [
        ("male", String(localized: "Male")), ("female", String(localized: "Female")),
        ("nonbinary", String(localized: "Other"))
    ]

    var body: some View {
        StepShell(title: String(localized: "About you"),
                  subtitle: String(localized: "So zones, calories and your usual values fit you.")) {
            VStack(spacing: 16) {
                StrandCard {
                    VStack(spacing: 18) {
                        // The name the app and the coach call the wearer by (owner 2026-12-13), as Android's setup.
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Your name").strandOverline()
                            TextField("Your name", text: $profile.name)
                                .textFieldStyle(.roundedBorder)
                                .autocorrectionDisabled()
                        }

                        Divider().overlay(StrandPalette.hairline)

                        // #146: capture a date of birth so age advances on its own instead of going stale.
                        DatePicker(selection: $profile.dateOfBirth,
                                   in: ProfileStore.dateOfBirthRange,
                                   displayedComponents: .date) {
                            FieldRow(label: String(localized: "Date of birth"),
                                     value: String(localized: "\(profile.age) yrs"))
                        }
                        .appleInspiredTint("health")

                        Divider().overlay(StrandPalette.hairline)

                        VStack(alignment: .leading, spacing: 8) {
                            Text("Sex").strandOverline()
                            Picker("Sex", selection: $profile.sex) {
                                ForEach(sexes, id: \.0) { key, label in
                                    Text(label).tag(key)
                                }
                            }
                            .pickerStyle(.segmented)
                            .labelsHidden()
                        }

                        Divider().overlay(StrandPalette.hairline)

                        // Keep the two choices explicit here: "Metric/Imperial" alone cannot describe
                        // common mixed conventions such as Canadian pounds with kilometres.
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Body measurements").strandOverline()
                            Picker("Body measurements", selection: $unitSystemRaw) {
                                Text("Metric").tag(UnitSystem.metric.rawValue)
                                Text("Imperial").tag(UnitSystem.imperial.rawValue)
                            }
                            .pickerStyle(.segmented)
                            .labelsHidden()
                        }

                        Divider().overlay(StrandPalette.hairline)

                        VStack(alignment: .leading, spacing: 8) {
                            Text("Exercise distance & pace").strandOverline()
                            Picker("Exercise distance & pace", selection: distanceSystemBinding) {
                                Text("Kilometres").tag(UnitSystem.metric.rawValue)
                                Text("Miles").tag(UnitSystem.imperial.rawValue)
                            }
                            .pickerStyle(.segmented)
                            .labelsHidden()
                        }

                        Divider().overlay(StrandPalette.hairline)

                        // Steppers, not sliders — matches the Age row above and the macOS Settings
                        // profile editor (same ranges/steps), so every numeric profile field is
                        // consistent across onboarding and Settings on both platforms.
                        Stepper(value: $profile.weightKg, in: 30...250, step: 0.5) {
                            FieldRow(label: String(localized: "Weight"),
                                     value: UnitFormatter.massFromKilograms(profile.weightKg, system: unitSystem))
                        }

                        Divider().overlay(StrandPalette.hairline)

                        Stepper(value: $profile.heightCm, in: 120...230, step: 1) {
                            FieldRow(label: String(localized: "Height"),
                                     value: UnitFormatter.heightFromCentimeters(profile.heightCm, system: unitSystem))
                        }
                    }
                }

                HStack(spacing: 8) {
                    Image(systemName: "bolt.heart")
                        .foregroundStyle(StrandPalette.accent)
                    Text("Estimated max heart rate · \(profile.hrMax) bpm")
                        .font(StrandFont.footnote)
                        .foregroundStyle(StrandPalette.textTertiary)
                }
            }
        }
    }
}

// MARK: - Step 8 · Import (optional)

private struct ImportStep: View {
    @EnvironmentObject private var model: AppModel
    @State private var showingImporter = false
    @State private var importTarget: ImportTarget = .whoop

    var body: some View {
        StepShell(title: String(localized: "Bring your history"),
                  subtitle: String(localized: "Optional: import now, or continue and return to Data Sources later.")) {
            VStack(spacing: 18) {
                ZStack {
                    Circle()
                        .fill(StrandPalette.accentMuted.opacity(0.45))
                        .frame(width: 96, height: 96)
                    Image(systemName: "square.and.arrow.down")
                        .font(.system(size: 40, weight: .regular))
                        .foregroundStyle(StrandPalette.accent)
                }

                InfoCard(
                    icon: "clock.arrow.circlepath",
                    role: "blue",
                    title: String(localized: "Your history shows up right away"),
                    message: String(localized: "A WHOOP export backfills recovery, strain, sleep and workouts. Apple Health can add HR, HRV, sleep, SpO₂, steps, workouts and weight.")
                )

                #if os(iOS)
                OnboardingAppleHealthConnect()
                    .frame(maxWidth: 480)
                #endif

                StrandCard {
                    VStack(spacing: 10) {
                        ImportActionButton(
                            title: model.isImporting(.whoop) ? String(localized: "Importing…") : String(localized: "Import WHOOP export"),
                            systemImage: "tray.and.arrow.down",
                            disabled: model.hasActiveImport
                        ) {
                            presentImporter(.whoop)
                        }
                        ImportActionButton(
                            title: model.isImporting(.appleHealth) ? String(localized: "Working…") : String(localized: "Import Apple Health export"),
                            systemImage: "heart.fill",
                            disabled: model.hasActiveImport
                        ) {
                            presentImporter(.appleHealth)
                        }
                    }
                }
                .frame(maxWidth: 480)

                if model.hasActiveImport {
                    ProgressView()
                        .controlSize(.small)
                        .appleInspiredTint("health")
                }

                // Show the summary for the source the user last imported, styled off the typed
                // failure flag (not a substring match) so real errors read as warnings.
                if let summary = lastSummary {
                    Text(summary)
                        .font(StrandFont.subhead)
                        .foregroundStyle(model.importFailed(importKind) ? StrandPalette.statusWarningForeground : StrandPalette.statusPositive)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 460)
                }
            }
        }
        .fileImporter(
            isPresented: $showingImporter,
            allowedContentTypes: importTarget.allowedContentTypes,
            allowsMultipleSelection: false
        ) { result in
            handleImportResult(result, for: importTarget)
        }
    }

    /// The AppModel source kind matching the last-chosen import target.
    private var importKind: DataSourceImportKind {
        switch importTarget {
        case .whoop: return .whoop
        case .appleHealth: return .appleHealth
        }
    }

    /// The summary for the source the user last imported in this step.
    private var lastSummary: String? {
        switch importTarget {
        case .whoop: return model.whoopImportSummary
        case .appleHealth: return model.appleHealthImportSummary
        }
    }

    private func presentImporter(_ target: ImportTarget) {
        importTarget = target
        showingImporter = true
    }

    private func handleImportResult(_ result: Result<[URL], Error>, for target: ImportTarget) {
        guard case .success(let urls) = result, let url = urls.first else { return }
        switch target {
        case .whoop:
            model.importWhoop(url: url)
        case .appleHealth:
            model.importAppleHealth(url: url)
        }
    }

    private enum ImportTarget {
        case whoop
        case appleHealth

        var allowedContentTypes: [UTType] {
            // See DataSourcesView: `.folder` is a macOS-only affordance (pick an unzipped export
            // directory). On iOS it greys out the .zip in the Files picker (issue #179), so iOS
            // offers only the concrete file types.
            switch self {
            case .whoop:
                #if os(macOS)
                return [.zip, .folder]
                #else
                return [.zip]
                #endif
            case .appleHealth:
                #if os(macOS)
                return [.zip, .xml, .folder]
                #else
                return [.zip, .xml]
                #endif
            }
        }
    }
}

// MARK: - Step 9 · Notifications (wrist alerts priming)

private struct NotificationsStep: View {
    @State private var pulse = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Low Power Mode / "Reduce motion in NOOP" pose these looping glows still too. Onboarding is
    /// first-run only, but a `repeatForever` is a `repeatForever` wherever it lives.
    @ObservedObject private var motion = NoopMotionState.shared
    private var poseStill: Bool { motion.poseStill(reduceMotion) }
    var body: some View {
        StepShell(title: String(localized: "Stay in the loop"),
                  subtitle: String(localized: "NOOP can tap your wrist when your \(Platform.deviceNoun) needs you. No glance at the screen required.")) {
            VStack(spacing: 24) {
                ZStack {
                    Circle()
                        .stroke(StrandPalette.accent.opacity(0.25), lineWidth: 2)
                        .frame(width: 120, height: 120)
                        .scaleEffect(pulse ? 1.2 : 0.9)
                        .opacity(pulse ? 0 : 0.8)
                    Circle()
                        .fill(StrandPalette.accentMuted.opacity(0.5))
                        .frame(width: 86, height: 86)
                    Image(systemName: "bell.badge")
                        .font(.system(size: 32, weight: .semibold))
                        .foregroundStyle(StrandPalette.accent)
                }
                .frame(height: 130)

                #if os(iOS)
                // iOS gives an app no way to observe *other* apps' notifications, and the per-app picker
                // behind it is NSWorkspace-based (macOS-only). So drop the cross-app relay claim here and
                // keep only what iOS genuinely does: NOOP's own strain nudges + smart alarm buzz the strap
                // directly over BLE.
                InfoCard(
                    icon: "applewatch.radiowaves.left.and.right",
                    role: "green",
                    title: String(localized: "A buzz, not a banner"),
                    message: String(localized: "NOOP taps your strap so an alert lands on your wrist instead of your screen. No need to reach for it. Everything stays on \(Platform.deviceNounPhrase).")
                )

                VStack(spacing: 12) {
                    Checkline(text: String(localized: "Strain nudges and your smart alarm tap your wrist the moment they fire."))
                    Checkline(text: String(localized: "It all stays on your strap and \(Platform.deviceNounPhrase): no account, no cloud."))
                }
                .frame(maxWidth: 460)
                #else
                InfoCard(
                    icon: "applewatch.radiowaves.left.and.right",
                    role: "green",
                    title: String(localized: "A buzz, not a banner"),
                    message: String(localized: "When the \(Platform.deviceNoun) apps you choose send a notification, NOOP taps your strap: Slack, Calendar, Messages, whatever matters. Everything stays on \(Platform.deviceNounPhrase).")
                )

                VStack(spacing: 12) {
                    Checkline(text: String(localized: "Pick which apps reach your wrist in Settings → Notifications."))
                    Checkline(text: String(localized: "Strain nudges and your smart alarm tap your wrist the same way."))
                }
                .frame(maxWidth: 460)
                #endif
            }
        }
        .onAppear { if !poseStill { withAnimation(StrandMotion.breathe) { pulse = true } } }
    }
}

// MARK: - Step 10 · Done

private struct DoneStep: View {
    @State private var appear = false
    var body: some View {
        StepShell {
            VStack(spacing: 22) {
                Spacer()
                // The flow closes on the mark it opened with (owner 2026-11-28: "Forge wie der Anfang"), over the
                // evening picture of the day it walked through.
                ForgeWelcomeMark(size: 104)
                    .scaleEffect(appear ? 1 : 0.92)
                    .opacity(appear ? 1 : 0)

                VStack(spacing: 10) {
                    Text("Welcome to NOOP Forge")
                        .font(StrandFont.title1)
                        .foregroundStyle(StrandPalette.textPrimary)
                        .multilineTextAlignment(.center)
                    Text("From now on NOOP Forge learns what is normal for you. Your first week builds the baseline.")
                        .font(StrandFont.body)
                        .foregroundStyle(StrandPalette.textSecondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 420)
                }
                .opacity(appear ? 1 : 0)
                Spacer()
            }
        }
        .onAppear { withAnimation(StrandMotion.hero) { appear = true } }
    }
}

// MARK: - Step shell (shared layout for each page)

/// Lets a brand-new user pick the app's look up front (and learn it's changeable) — the same
/// System / Light / Dark setting that lives in Settings → Appearance. Selecting re-themes the whole
/// app live (the shared `@AppStorage(AppearanceMode.storageKey)` drives `preferredColorScheme`), so
/// the wizard itself IS the preview.
private struct AppearanceStep: View {
    @AppStorage(AppearanceMode.storageKey) private var appearanceRaw = AppearanceMode.system.rawValue
    private var binding: Binding<AppearanceMode> {
        Binding(get: { AppearanceMode(rawValue: appearanceRaw) ?? .system },
                set: { appearanceRaw = $0.rawValue })
    }
    /// The colour profile, observed so a look's new colours redraw this page at once.
    @AppStorage(NoopVisualStyle.ForgeColorProfile.storageKey) private var profileRaw = ""
    @State private var look = ForgeLook.current()

    var body: some View {
        StepShell(title: String(localized: "Make it yours"),
                  subtitle: String(localized: "Choose how NOOP looks. The whole app updates as you tap. You can change this any time in Settings → Appearance.")) {
            VStack(spacing: 28) {
                #if os(iOS)
                // Four ready looks (onboarding round 7); light or dark below, every detail later in Settings.
                VStack(spacing: 10) {
                    ForEach(ForgeLook.allCases, id: \.self) { option in
                        Button {
                            option.apply()
                            ForgeDesignPrefs.applyStoredProfile()
                            profileRaw = UserDefaults.standard.string(forKey: NoopVisualStyle.ForgeColorProfile.storageKey) ?? ""
                            withAnimation(StrandMotion.gentle) { look = option }
                        } label: {
                            HStack(spacing: 12) {
                                OnboardingIcon(symbol: option.symbol, role: option.colorRole, size: 40)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(option.title).font(StrandFont.headline).foregroundStyle(StrandPalette.textPrimary)
                                    Text(option.blurb).font(StrandFont.footnote).foregroundStyle(StrandPalette.textSecondary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                Spacer(minLength: 0)
                                OnboardingCheck(on: look == option, color: OnboardingIcon.color(option.colorRole),
                                                tick: OnboardingIcon.glyph(option.colorRole))
                            }
                            .padding(12)
                            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(StrandPalette.surfaceRaised))
                            .overlay {
                                RoundedRectangle(cornerRadius: 16, style: .continuous)
                                    .strokeBorder(look == option ? OnboardingIcon.color(option.colorRole) : .clear, lineWidth: 2)
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(look == option ? .isSelected : [])
                    }
                }
                .frame(maxWidth: 460)
                #else
                Image(systemName: "circle.lefthalf.filled")
                    .font(.system(size: 56, weight: .light))
                    .foregroundStyle(StrandPalette.accent)
                    .frame(height: 96)
                #endif
                SegmentedPillControl(AppearanceMode.allCases, selection: binding) { $0.label }
                    .frame(maxWidth: 320)
                Text("System follows your \(Platform.deviceNoun)'s light or dark setting.")
                    .font(StrandFont.footnote)
                    .foregroundStyle(StrandPalette.textSecondary)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: 460)
        }
    }
}

private struct StepShell<Content: View>: View {
    var title: String? = nil
    var subtitle: String? = nil
    @ViewBuilder var content: () -> Content

    var body: some View {
        ScrollView(.vertical) {
            VStack(spacing: 20) {
                if title != nil || subtitle != nil {
                    VStack(spacing: 8) {
                        if let title {
                            Text(title)
                                .font(StrandFont.title1)
                                .foregroundStyle(StrandPalette.textPrimary)
                                .multilineTextAlignment(.center)
                        }
                        if let subtitle {
                            Text(subtitle)
                                .font(StrandFont.body)
                                .foregroundStyle(StrandPalette.textSecondary)
                                .multilineTextAlignment(.center)
                        }
                    }
                    .padding(.top, 8)
                }
                content()
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 24)
        }
        .scrollIndicators(.hidden)
        #if os(iOS)
        // #697/#horizontal-swipe parity, see ScreenScaffold. First-run wizard, every step routes
        // through this one shell, so a single fix here covers the whole onboarding flow.
        .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
        #endif
    }
}

// MARK: - Radar sweep

private struct RadarSweep: View {
    var active: Bool
    var bonded: Bool
    @State private var angle: Double = 0
    @State private var ping = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Low Power Mode / "Reduce motion in NOOP" pose these looping glows still too. Onboarding is
    /// first-run only, but a `repeatForever` is a `repeatForever` wherever it lives.
    @ObservedObject private var motion = NoopMotionState.shared
    private var poseStill: Bool { motion.poseStill(reduceMotion) }

    var body: some View {
        GeometryReader { geo in
            let size = min(geo.size.width, geo.size.height)
            ZStack {
                // Concentric rings.
                ForEach(1...3, id: \.self) { i in
                    Circle()
                        .stroke(StrandPalette.hairline.opacity(0.7), lineWidth: 1)
                        .frame(width: size * Double(i) / 3, height: size * Double(i) / 3)
                }
                // Cross hairs.
                Path { p in
                    p.move(to: CGPoint(x: size / 2, y: 0)); p.addLine(to: CGPoint(x: size / 2, y: size))
                    p.move(to: CGPoint(x: 0, y: size / 2)); p.addLine(to: CGPoint(x: size, y: size / 2))
                }
                .stroke(StrandPalette.hairline.opacity(0.5), lineWidth: 1)

                // The sweeping wedge.
                if active {
                    sweepWedge(size: size)
                        .rotationEffect(.degrees(angle))
                }

                // Center node — accent while searching, mint when bonded.
                Circle()
                    .fill(bonded ? StrandPalette.recovery100 : StrandPalette.accent)
                    .frame(width: 14, height: 14)
                    .shadow(color: (bonded ? StrandPalette.recovery100 : StrandPalette.accent).opacity(0.8),
                            radius: ping ? 10 : 4)

                // A discovered "blip" once bonded.
                if bonded {
                    Circle()
                        .fill(StrandPalette.statusPositive)
                        .frame(width: 12, height: 12)
                        .shadow(color: StrandPalette.statusPositive.opacity(0.9), radius: 8)
                        .position(x: size * 0.70, y: size * 0.36)
                        .transition(.scale.combined(with: .opacity))
                }
            }
            .frame(width: size, height: size)
        }
        .onAppear {
            if active { startSweep() }
            ping = true
        }
        .onChangeCompat(of: active) { isActive in
            if isActive { startSweep() }
        }
        .animation(StrandMotion.breathe(reduced: poseStill), value: ping)
    }

    private func sweepWedge(size: CGFloat) -> some View {
        let radius = size / 2
        return AngularGradient(
            gradient: Gradient(colors: [StrandPalette.accent.opacity(0.0),
                                        StrandPalette.accent.opacity(0.45)]),
            center: .center,
            startAngle: .degrees(-50),
            endAngle: .degrees(0)
        )
        .mask(
            Path { p in
                let c = CGPoint(x: radius, y: radius)
                p.move(to: c)
                p.addArc(center: c, radius: radius,
                         startAngle: .degrees(-50), endAngle: .degrees(0), clockwise: false)
                p.closeSubpath()
            }
        )
        .frame(width: size, height: size)
        .blendMode(.plusLighter)
    }

    private func startSweep() {
        // Reduce Motion: keep the wedge still (the static rings/crosshairs/blip
        // still convey "searching" / "found") instead of spinning forever.
        guard !poseStill else { return }
        angle = 0
        withAnimation(.linear(duration: 2.4).repeatForever(autoreverses: false)) {
            angle = 360
        }
    }
}

// MARK: - The bottom "thread" progress

private struct ThreadProgress: View {
    var progress: Double           // 0...1
    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(StrandPalette.hairline)
                // One colour, the Forge ember of the mark the flow opens with (owner 2026-11-28: no rainbow).
                Capsule()
                    .fill(StrandPalette.forgeEmber)
                    .frame(width: max(6, geo.size.width * progress))
                    .shadow(color: StrandPalette.forgeEmber.opacity(0.45), radius: 6)
                    .animation(StrandMotion.gentle, value: progress)
            }
        }
    }
}

// MARK: - Reusable pieces

private struct InfoCard: View {
    let icon: String
    /// The symbol tile's colour, an `AppleInspiredColorRole`, as every other choice in the onboarding.
    let role: String
    let title: String
    let message: String
    var body: some View {
        StrandCard {
            HStack(alignment: .top, spacing: 14) {
                OnboardingIcon(symbol: icon, role: role, size: 40)
                VStack(alignment: .leading, spacing: 5) {
                    Text(title)
                        .font(StrandFont.headline)
                        .foregroundStyle(StrandPalette.textPrimary)
                    Text(message)
                        .font(StrandFont.subhead)
                        .foregroundStyle(StrandPalette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
        }
        .frame(maxWidth: 480)
    }
}

private struct Checkline: View {
    let text: String
    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 14))
                .foregroundStyle(StrandPalette.statusPositive)
                .padding(.top, 1)
            Text(text)
                .font(StrandFont.subhead)
                .foregroundStyle(StrandPalette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
    }
}

private struct FieldRow: View {
    let label: String
    let value: String
    var body: some View {
        HStack {
            Text(label).strandOverline()
            Spacer()
            Text(value)
                .font(StrandFont.bodyNumber)
                .foregroundStyle(StrandPalette.textPrimary)
        }
    }
}

private struct DisclosureToggle: View {
    @Binding var open: Bool
    let label: String
    var body: some View {
        Button {
            withAnimation(StrandMotion.gentle) { open.toggle() }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: open ? "chevron.up" : "chevron.down")
                Text(label)
            }
            .font(StrandFont.subhead)
            .foregroundStyle(StrandPalette.accent)
        }
        .buttonStyle(.plain)
    }
}

#if os(iOS)
/// Connects Apple Health during setup. Without it the permission is only asked for on the Apple Health page, and
/// until then the phone's Health settings do not list NOOP at all. Hidden where Health cannot be reached.
private struct OnboardingAppleHealthConnect: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var health: HealthKitBridge

    var body: some View {
        // Nothing to connect on a build Apple Health refuses: the card is left out.
        card.task { await health.checkSignatureAllowsHealth() }
    }

    @ViewBuilder
    private var card: some View {
        switch health.auth {
        case .unavailable, .entitlementMissing:
            EmptyView()
        case .unknown, .denied:
            StrandCard {
                VStack(alignment: .leading, spacing: 10) {
                    ImportActionButton(title: String(localized: "Connect Apple Health"), systemImage: "heart.fill",
                                       disabled: health.syncing) {
                        Task { await connect() }
                    }
                    if health.auth == .denied {
                        Text("If you don't see the prompt, enable NOOP under Settings › Health › Data Access & Devices.")
                            .font(StrandFont.footnote)
                            .foregroundStyle(StrandPalette.textTertiary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        case .authorized:
            StrandCard {
                Label {
                    HStack {
                        Text(verbatim: "Apple Health")
                        Spacer(minLength: 8)
                        Text("Connected").foregroundStyle(StrandPalette.textSecondary)
                    }
                } icon: {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(StrandPalette.statusPositive)
                }
                .font(StrandFont.subhead.weight(.semibold))
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private func connect() async {
        await health.requestAuthorization()
        guard health.auth == .authorized else { return }
        // The first read takes a while and setup must not wait for it.
        Task {
            await HealthSyncRefreshCoordinator.run(
                sync: { await health.sync() },
                refresh: { await model.refreshAfterAppleHealthSync(authorized: health.auth == .authorized) })
        }
    }
}
#endif

private struct ImportActionButton: View {
    let title: String
    let systemImage: String
    var disabled = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: systemImage)
                    .font(.system(size: 14, weight: .semibold))
                    .frame(width: 18)
                Text(title)
                    .font(StrandFont.subhead.weight(.semibold))
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(StrandPalette.textTertiary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(SecondaryButtonStyle())
        .disabled(disabled)
        .opacity(disabled ? 0.55 : 1)
    }
}

// MARK: - Button styles

private struct PrimaryButton: View {
    let title: String
    var systemImage: String? = nil
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Text(title).font(StrandFont.headline)
                if let systemImage {
                    Image(systemName: systemImage).font(.system(size: 14, weight: .semibold))
                }
            }
        }
        .buttonStyle(PrimaryButtonStyle())
    }
}

private struct PrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .frame(maxWidth: .infinity)
            // The Forge ember (owner 2026-11-28), with its own text colour so the label holds 3:1 in both looks.
            .foregroundStyle(StrandPalette.forgeOnEmber)
            .padding(.vertical, 14)
            .padding(.horizontal, 20)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(StrandPalette.forgeEmber.opacity(configuration.isPressed ? 0.85 : 1))
            )
            .shadow(color: StrandPalette.forgeEmber.opacity(0.35), radius: 12, y: 4)
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
            .animation(StrandMotion.interactive, value: configuration.isPressed)
    }
}

private struct SecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(StrandFont.subhead.weight(.semibold))
            .foregroundStyle(StrandPalette.textPrimary)
            .padding(.vertical, 11)
            .padding(.horizontal, 18)
            .background(NoopPanelSurface(cornerRadius: 12))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(configuration.isPressed ? StrandPalette.hairlineStrong : StrandPalette.hairline, lineWidth: 1)
            )
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
            .animation(StrandMotion.interactive, value: configuration.isPressed)
    }
}

// MARK: - Preview

#if DEBUG
private struct OnboardingPreview: View {
    @StateObject private var model = AppModel()
    var body: some View {
        OnboardingWizard(onFinished: {})
            .environmentObject(model)
            .environmentObject(model.live)
            .environmentObject(model.profile)
            .frame(width: 1100, height: 780)
    }
}

#Preview("Onboarding") { OnboardingPreview() }
#endif

// MARK: - What matters to you (onboarding round 7)

/// Up to three packages, ranked by the order they are tapped. Each proposes the tiles the next step lists.
private struct PrioritiesStep: View {
    @Binding var picked: [OnboardingPackage]
    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    var body: some View {
        StepShell(title: String(localized: "What matters to you?"),
                  subtitle: String(localized: "Pick up to three, the most important first. Today is set up around them, and everything can be changed later.")) {
            LazyVGrid(columns: columns, spacing: 12) {
                ForEach(OnboardingPackage.allCases, id: \.self) { package in
                    PackageTile(package: package, rank: picked.firstIndex(of: package).map { $0 + 1 }) {
                        toggle(package)
                    }
                }
            }
            .frame(maxWidth: 520)
        }
    }

    private func toggle(_ package: OnboardingPackage) {
        withAnimation(StrandMotion.gentle) {
            if let i = picked.firstIndex(of: package) {
                picked.remove(at: i)
            } else if picked.count < OnboardingPackage.maxPicked {
                picked.append(package)
            }
        }
    }
}

private struct PackageTile: View {
    let package: OnboardingPackage
    let rank: Int?
    let action: () -> Void

    private var color: Color { OnboardingIcon.color(package.colorRole) }

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top) {
                    OnboardingIcon(symbol: package.symbol, role: package.colorRole, size: 44)
                    Spacer()
                    if let rank {
                        Text("\(rank)")
                            .font(.system(.subheadline, design: .rounded, weight: .bold))
                            .foregroundStyle(OnboardingIcon.glyph(package.colorRole))
                            .frame(width: 28, height: 28)
                            .background(Circle().fill(color.gradient))
                            .transition(.scale.combined(with: .opacity))
                    }
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(package.title)
                        .font(StrandFont.headline)
                        .foregroundStyle(StrandPalette.textPrimary)
                    Text(package.blurb)
                        .font(StrandFont.footnote)
                        .foregroundStyle(StrandPalette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .padding(16)
            .frame(maxWidth: .infinity, minHeight: 156, alignment: .topLeading)
            .background {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(StrandPalette.surfaceRaised)
                    .overlay {
                        // A wash of the package's own colour once it is picked.
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(color.opacity(rank == nil ? 0 : 0.12))
                    }
            }
            .overlay {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(rank == nil ? Color.clear : color, lineWidth: 2)
            }
        }
        .buttonStyle(.plain)
        .onboardingSelectionFeedback(trigger: rank)
        .accessibilityAddTraits(rank == nil ? [] : .isSelected)
        .accessibilityValue(rank.map { Text("Priority \($0)") } ?? Text(verbatim: ""))
    }
}

/// The round check beside a choice: a white tick on a solid colour when chosen, an empty ring when not.
struct OnboardingCheck: View {
    let on: Bool
    let color: Color
    /// The tick on `color`: white, or ink where the colour is too bright for white.
    var tick: Color = .white

    var body: some View {
        Image(systemName: on ? "checkmark.circle.fill" : "circle")
            .font(.system(size: 24))
            .symbolRenderingMode(on ? .palette : .monochrome)
            .foregroundStyle(on ? tick : StrandPalette.textTertiary, color)
            .accessibilityHidden(true)
    }
}

/// A coloured symbol tile for the onboarding's choices (owner 2026-11-28): the system colour of the choice as a
/// soft gradient, a white symbol drawn in hierarchical layers, a hairline and a shadow in the same colour, so each
/// choice reads by its colour before its words.
struct OnboardingIcon: View {
    let symbol: String
    let role: String
    var size: CGFloat = 40

    static func color(_ role: String) -> Color {
        AppleInspiredColorRole(rawValue: role)?.color ?? StrandPalette.accent
    }

    /// The symbol or number on that colour: ink on the bright ones (mint, yellow, cyan), where white stays under 3:1.
    static func glyph(_ role: String) -> Color {
        ["mint", "yellow", "cyan"].contains(role) ? StrandPalette.inkOnBright : .white
    }

    var body: some View {
        let color = Self.color(role)
        let shape = RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
        Image(systemName: symbol)
            .symbolRenderingMode(.hierarchical)
            .font(.system(size: size * 0.46, weight: .semibold))
            .foregroundStyle(Self.glyph(role))
            .frame(width: size, height: size)
            .background(shape.fill(color.gradient))
            .overlay(shape.strokeBorder(.white.opacity(0.2), lineWidth: 0.5))
            .shadow(color: color.opacity(0.35), radius: 6, y: 3)
            .accessibilityHidden(true)
    }
}

/// The tiles the picks propose, each with what it tells you. Tapping one keeps or drops it.
private struct TilesStep: View {
    let tiles: [OnboardingTile]
    @Binding var dropped: Set<OnboardingTile>

    var body: some View {
        StepShell(title: String(localized: "Your Today"),
                  subtitle: String(localized: "These tiles fit what you picked. Keep the ones you want. Later you hold any tile on Today to move, resize or remove it.")) {
            VStack(spacing: 0) {
                ForEach(Array(tiles.enumerated()), id: \.element) { index, tile in
                    if index > 0 { Divider().padding(.leading, 60) }
                    Button { toggle(tile) } label: {
                        HStack(alignment: .center, spacing: 12) {
                            OnboardingIcon(symbol: tile.symbol, role: tile.colorRole, size: 36)
                                .opacity(dropped.contains(tile) ? 0.4 : 1)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(tile.title)
                                    .font(StrandFont.headline)
                                    .foregroundStyle(StrandPalette.textPrimary)
                                Text(tile.sentence)
                                    .font(StrandFont.footnote)
                                    .foregroundStyle(StrandPalette.textSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            Spacer(minLength: 8)
                            OnboardingCheck(on: !dropped.contains(tile), color: StrandPalette.forgeAccent, tick: StrandPalette.forgeOnAccent)
                        }
                        .padding(.vertical, 12)
                        .padding(.horizontal, 12)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .onboardingSelectionFeedback(trigger: dropped.contains(tile))
                    .accessibilityAddTraits(dropped.contains(tile) ? [] : .isSelected)
                }
            }
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(StrandPalette.surfaceRaised))
            .frame(maxWidth: 520)
        }
    }

    private func toggle(_ tile: OnboardingTile) {
        if dropped.contains(tile) { dropped.remove(tile) } else { dropped.insert(tile) }
    }
}

/// Everything stays on this phone, so a backup folder early is what keeps a lost phone from losing the data.
private struct BackupStep: View {
    @State private var open = false

    var body: some View {
        StepShell(title: String(localized: "Keep a backup"),
                  subtitle: String(localized: "NOOP keeps everything on this phone and nowhere else. A backup folder makes sure a lost or new phone does not mean lost data.")) {
            VStack(spacing: 18) {
                InfoCard(icon: "externaldrive.fill.badge.icloud", role: "blue",
                         title: String(localized: "A folder you choose"),
                         message: String(localized: "iCloud Drive, a cloud folder or one on this phone. NOOP writes a backup there each day and keeps the last few."))
                Button { open = true } label: {
                    Label(String(localized: "Choose a backup folder"), systemImage: "folder.badge.plus")
                        .font(StrandFont.headline)
                }
                .buttonStyle(.bordered)
                Text("You can also do this later in Settings under Data & Backup.")
                    .font(StrandFont.footnote)
                    .foregroundStyle(StrandPalette.textTertiary)
                    .multilineTextAlignment(.center)
            }
        }
        .sheet(isPresented: $open) {
            NavigationStack {
                BackupSyncView()
                    .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { open = false } } }
            }
        }
    }
}

/// The coach's memory model (owner, 2026-12-12): a download of its own, offered here once so the coach can find
/// related things the wearer wrote from the first day. Skipping it is fine; the coach settings offer it again.
private struct MemoryStep: View {
    var body: some View {
        StepShell(title: String(localized: "Give the coach a memory"),
                  subtitle: String(localized: "With its memory model the coach finds what you wrote before, even in other words. It runs on this phone only.")) {
            VStack(spacing: 18) {
                InfoCard(icon: "brain.head.profile", role: "purple",
                         title: String(localized: "A download of its own"),
                         message: String(localized: "About 330 MB, once. Updates of NOOP keep it."))
                #if os(iOS)
                CoachMemoryModelRow(allowsDelete: false)
                #endif
                Text("You can also do this later in the coach's settings under Memory.")
                    .font(StrandFont.footnote)
                    .foregroundStyle(StrandPalette.textTertiary)
                    .multilineTextAlignment(.center)
            }
        }
    }
}

private extension View {
    /// A light tick when a choice changes, where the system has it (iOS 17, macOS 14).
    @ViewBuilder func onboardingSelectionFeedback<T: Equatable>(trigger: T) -> some View {
        if #available(iOS 17, macOS 14, *) {
            sensoryFeedback(.selection, trigger: trigger)
        } else {
            self
        }
    }
}

/// The calm sound on the first page: it plays from the start (owner 2026-11-28), and this turns it off or on again.
private struct WelcomeSoundInvite: View {
    @ObservedObject private var ambience = OnboardingAmbience.shared

    var body: some View {
        Button { ambience.toggle() } label: {
            Label(ambience.enabled ? String(localized: "Calm sound is on") : String(localized: "With a calm sound"),
                  systemImage: ambience.enabled ? "speaker.wave.2.fill" : "speaker.wave.2")
                .font(StrandFont.subhead)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(Capsule().fill(StrandPalette.surfaceRaised))
        }
        .buttonStyle(.plain)
        .foregroundStyle(ambience.enabled ? StrandPalette.forgeEmber : StrandPalette.textSecondary)
        .padding(.top, 8)
    }
}

#if os(iOS)
/// Six photos through a day of movement and recovery, chosen by onboarding progress. The images crossfade
/// and drift slowly unless motion is reduced. A veil keeps the content legible against the photos.
private struct OnboardingDayPicture: View {
    let progress: Double
    let still: Bool
    /// The welcome and finish pages let more of the photo show.
    let hero: Bool
    @State private var drift = false

    private var stops: [Gradient.Stop] {
        let base = StrandPalette.surfaceBase
        return hero
            ? [.init(color: base.opacity(0.0), location: 0), .init(color: base.opacity(0.38), location: 0.32),
               .init(color: base.opacity(0.55), location: 0.55), .init(color: base.opacity(0.8), location: 0.82),
               .init(color: base.opacity(0.9), location: 1)]
            : [.init(color: base.opacity(0.1), location: 0), .init(color: base.opacity(0.35), location: 0.22),
               .init(color: base.opacity(0.86), location: 0.42), .init(color: base.opacity(0.96), location: 1)]
    }

    private var index: Int { min(6, max(1, Int((progress * 5).rounded()) + 1)) }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Image("onboarding-day\(index)")
                    .resizable()
                    .scaledToFill()
                    .frame(width: geo.size.width, height: geo.size.height, alignment: .top)
                    .scaleEffect(drift ? 1.05 : 1.0, anchor: .top)
                    .clipped()
                    .id(index)
                    .transition(.opacity)
                LinearGradient(stops: stops, startPoint: .top, endPoint: .bottom)
            }
            .animation(.easeInOut(duration: 0.9), value: index)
            .animation(.easeInOut(duration: 0.6), value: hero)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear {
            guard !still else { return }
            withAnimation(.easeInOut(duration: 30).repeatForever(autoreverses: true)) { drift = true }
        }
    }
}
#endif
