#if os(iOS)
import SwiftUI
import StrandDesign
import StrandTraining

// Strength for experienced lifters on the phone (round-2 plan D): the builder's "Your strength sessions" card, the
// reason chip under each exercise with its "Why this exercise" sheet, the swap sheet and the sheet that adds an
// exercise. The engine reads what the card sets (`StudioStrengthPrefs`); the chips read `StudioExerciseWhy`, the one
// reader of an exercise's reasons.
//
// Analysis migration required: no.

// MARK: - Builder card

struct StudioStrengthPrefsCard: View {
    @Binding var prefs: StudioStrengthPrefs
    let recommended: StudioStrengthPrefs
    let detailed: Bool

    private let regions = StudioStrengthPrefsEdit.regions

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            header
            group(String(localized: "How you like to train"), caption: StudioStrengthText.styleCaption(style)) {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                    ForEach(StudioStrengthStyle.allCases, id: \.self) { s in
                        chip(StudioStrengthText.style(s), picked: style == s) { prefs.style = s }
                    }
                }
            }
            group(String(localized: "Session length"),
                  caption: String(localized: "About \(length.minutes) minutes")) {
                Picker(String(localized: "Session length"), selection: Binding(get: { length }, set: { prefs.length = $0 })) {
                    ForEach(StudioSessionLength.allCases, id: \.self) { Text(StudioStrengthText.length($0)).tag($0) }
                }
                .pickerStyle(.segmented)
            }
            if detailed {
                group(String(localized: "Supersets"),
                      caption: String(localized: "Two exercises that do not compete, done back to back. It saves time; the hard sets stay the same.")) {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 8) { supersetChips }
                        VStack(spacing: 8) { supersetChips }
                    }
                }
                group(String(localized: "Exercises between blocks"),
                      caption: String(localized: "Main lifts stay, so you can see them grow.")) {
                    VStack(spacing: 8) {
                        ForEach(StudioRotation.allCases, id: \.self) { r in
                            chip(StudioStrengthText.rotation(r), picked: rotation == r) { prefs.rotation = r }
                        }
                    }
                }
            }
            group(String(localized: "Extra work for"),
                  caption: String(localized: "Adds one exercise for each region on the days that train it.")) {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 8)], spacing: 8) {
                    ForEach(regions, id: \.self) { r in
                        chip(StudioRegionText.name(r), picked: StudioStrengthPrefsEdit.focused(prefs, r)) {
                            StudioStrengthPrefsEdit.toggleFocus(r, in: &prefs)
                        }
                    }
                }
            }
            if detailed { progressionAndProgramme }
        }
        .forgeCard()
        .animation(.snappy, value: prefs)
        .sensoryFeedback(.selection, trigger: prefs)
    }

    private var style: StudioStrengthStyle { StudioStrengthPrefsEdit.style(prefs, recommended) }
    private var length: StudioSessionLength { StudioStrengthPrefsEdit.length(prefs, recommended) }
    private var rotation: StudioRotation { StudioStrengthPrefsEdit.rotation(prefs, recommended) }
    private var supersets: StudioSupersetUse { StudioStrengthPrefsEdit.supersets(prefs, recommended) }

    private var header: some View {
        HStack(alignment: .top, spacing: 12) {
            ForgeSymbolTile(symbol: "dumbbell.fill", tint: StudioKind.tint(.strength).color, size: 34)
            VStack(alignment: .leading, spacing: 4) {
                Text(String(localized: "Your strength sessions")).font(ForgeFont.section).proCaps()
                Text(String(localized: "The coach suggests these. Change anything you like."))
                    .font(ForgeFont.caption)
                    .foregroundStyle(ForgeColor.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if !matchesRecommendation {
                    Button(String(localized: "Recommended for you")) {
                        prefs = StudioStrengthPrefsEdit.reset(prefs, to: recommended)
                    }
                    .font(.system(.footnote, weight: .semibold))
                    .tint(ForgeColor.trainingAccent)
                    .padding(.top, 4)
                }
            }
        }
    }

    private var matchesRecommendation: Bool { StudioStrengthPrefsEdit.matchesRecommendation(prefs, recommended) }

    @ViewBuilder private var supersetChips: some View {
        ForEach(StudioSupersetUse.allCases, id: \.self) { u in
            chip(StudioStrengthText.supersets(u), picked: supersets == u) { prefs.supersets = u }
        }
    }

    @ViewBuilder private var progressionAndProgramme: some View {
        group(String(localized: "How weights go up"), caption: nil) {
            Picker(String(localized: "How weights go up"), selection: $prefs.progression) {
                Text(String(localized: "Automatic")).tag(ProgressionPolicy?.none)
                Text(String(localized: "Add weight each session")).tag(ProgressionPolicy?.some(.linear))
                Text(String(localized: "More repetitions, then more weight")).tag(ProgressionPolicy?.some(.doubleProgression))
                Text(String(localized: "By hand")).tag(ProgressionPolicy?.some(.off))
            }
            .pickerStyle(.menu)
            .tint(ForgeColor.trainingAccent)
        }
        group(String(localized: "Run a published programme"),
              caption: prefs.programme.flatMap(StudioProgrammes.programme).map {
                  String(localized: "By \($0.attribution). Its sessions take turns, as published.")
              }) {
            Picker(String(localized: "Run a published programme"), selection: $prefs.programme) {
                Text(String(localized: "None")).tag(String?.none)
                ForEach(StudioProgrammes.ids, id: \.self) { id in
                    Text(verbatim: StudioProgrammes.programme(id)?.name ?? id).tag(String?.some(id))
                }
            }
            .pickerStyle(.menu)
            .tint(ForgeColor.trainingAccent)
        }
    }

    private func group<Content: View>(_ title: String, caption: String?,
                                      @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.system(.callout, weight: .semibold)).foregroundStyle(ForgeColor.text)
            content()
            if let caption {
                Text(caption)
                    .font(ForgeFont.caption)
                    .foregroundStyle(ForgeColor.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func chip(_ title: String, picked: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(.footnote, weight: .semibold))
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, minHeight: 44)
                .padding(.horizontal, 8)
                .foregroundStyle(picked ? ForgeColor.onTrainingAccent : ForgeColor.text)
                .background(Capsule().fill(picked ? ForgeColor.trainingAccent : ForgeColor.fill))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(picked ? .isSelected : [])
    }
}

// MARK: - Words

// MARK: - Why

/// The reason chip under an exercise's name: its first reason, a tap opens the rest.
struct StudioReasonChip: View {
    let exercise: StudioExercise
    let action: () -> Void

    var body: some View {
        let reasons = StudioExerciseWhy.reasons(exercise)
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: "info.circle").imageScale(.small)
                Text(StudioStrengthText.reason(reasons[0]))
                if reasons.count > 1 { Text(verbatim: "+" + String(reasons.count - 1)).monospacedDigit() }
            }
            .font(.system(.caption, weight: .semibold))
            .foregroundStyle(StudioKind.tint(.strength).color)
            .padding(.horizontal, 8).padding(.vertical, 4)
            .background(Capsule().fill(StudioKind.tint(.strength).color.opacity(0.12)))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(String(localized: "Why this exercise"))
        .accessibilityValue(reasons.map(StudioStrengthText.reason).joined(separator: ", "))
    }
}

struct StudioWhySheet: View {
    let exercise: StudioExercise
    let name: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(Array(StudioExerciseWhy.reasons(exercise).enumerated()), id: \.offset) { _, r in
                        Label(StudioStrengthText.reason(r), systemImage: symbol(r))
                    }
                    if let v = exercise.variant {
                        Label(StudioStrengthText.variant(v), systemImage: "metronome")
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(ForgeColor.canvas.ignoresSafeArea())
            .navigationTitle(String(localized: "Why this exercise"))
            .navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .top) {
                Text(name).font(ForgeFont.section).proCaps().frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 20).padding(.top, 8)
            }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button(String(localized: "Done")) { dismiss() } }
            }
        }
        .tint(ForgeColor.trainingAccent)
        .presentationDetents([.medium])
    }

    private func symbol(_ r: StudioExerciseReason) -> String { StudioWhySymbol.symbol(r) }
}

// MARK: - Swap

struct StudioSwapSheet: View {
    let exercise: StudioExercise
    let session: StudioSession
    let setup: StudioSetup
    let catalogue: [TrainingExercise]
    let held: Set<String>
    let canChangeWholePlan: Bool
    /// Opened from "Don't like it": every week of the plan and never again, both still changeable.
    var dislikes = false
    let onPick: (StudioSwapChoice) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var scope: StudioSwap.Scope = .thisWeek
    @State private var neverAgain = false
    @State private var browsing = false

    var body: some View {
        content.onAppear {
            guard dislikes else { return }
            neverAgain = true
            if canChangeWholePlan { scope = .wholePlan }
        }
    }

    private var content: some View {
        NavigationStack {
            List {
                if canChangeWholePlan {
                    Section(String(localized: "Change it where?")) {
                        Picker(String(localized: "Change it where?"), selection: $scope) {
                            Text(String(localized: "Only this week")).tag(StudioSwap.Scope.thisWeek)
                            Text(String(localized: "Every week of the plan")).tag(StudioSwap.Scope.wholePlan)
                        }
                        .pickerStyle(.segmented)
                        Toggle(String(localized: "Never plan this exercise again"), isOn: $neverAgain)
                    }
                }
                Section(String(localized: "Same movement")) {
                    ForEach(options, id: \.id) { e in
                        Button { pick(e.id) } label: {
                            HStack {
                                Text(ExerciseNameText.title(e)).foregroundStyle(ForgeColor.text)
                                Spacer()
                                Image(systemName: "arrow.left.arrow.right").foregroundStyle(StudioKind.tint(.strength).color)
                            }
                        }
                    }
                    Button { browsing = true } label: {
                        Label(String(localized: "Browse all exercises"), systemImage: "books.vertical")
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(ForgeColor.canvas.ignoresSafeArea())
            .navigationTitle(String(localized: "Swap exercise"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(String(localized: "Cancel")) { dismiss() } }
            }
            .sheet(isPresented: $browsing) {
                NavigationStack {
                    TrainingExerciseLibraryView(exercises: catalogue, mode: .replace, onPick: { e in
                        browsing = false
                        pick(e.id)
                    })
                }
            }
        }
        .tint(ForgeColor.trainingAccent)
    }

    private var options: [TrainingExercise] {
        StudioSwap.options(for: exercise.exerciseId, session: session, setup: setup, catalogue: catalogue, held: held)
    }

    private func pick(_ id: String) {
        onPick(StudioSwapChoice(exerciseId: id, scope: canChangeWholePlan ? scope : .thisWeek, neverAgain: neverAgain))
        dismiss()
    }
}
#endif
