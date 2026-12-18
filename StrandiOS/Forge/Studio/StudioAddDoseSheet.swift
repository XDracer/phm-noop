#if os(iOS)
import SwiftUI
import StrandDesign
import StrandCore
import StrandTraining
import StrandAnalytics

// An AgeLess lever "Into my plan" (round-2 plan C.P2.3): the followed Studio plan with the lever's step added from
// next week, checked by the validator, shown as next week's sessions and stored only on "Add to my plan". Without a
// followed plan the button reads "Plan it in the Studio" and opens the builder with a health goal (S48).
//
// Analysis migration required: no.

/// The button beside "Set as goal" for the three training levers, shown only while a Studio plan is followed.
struct ForgeAgeLessPlanButton: View {
    let lever: HealthspanEngine.Lever
    @EnvironmentObject private var repo: Repository
    @State private var active: StudioPlan?
    @State private var loaded = false
    @State private var open = false
    @State private var building = false
    @StateObject private var studio = StudioController()

    private var component: StudioAddDose.Component? { StudioAddDoseLogic.component(lever.component) }

    var body: some View {
        Group {
            if let component, active != nil {
                Button { open = true } label: {
                    Label(String(localized: "Into my plan"), systemImage: "calendar.badge.plus")
                        .font(.system(.footnote, weight: .semibold))
                        .foregroundStyle(ForgeColor.chargeInk).padding(.horizontal, 10).frame(minHeight: 30)
                        .background(Capsule().fill(ForgeColor.charge.opacity(ForgeOpacity.wash)))
                }
                .buttonStyle(.plain)
                .sheet(isPresented: $open) {
                    NavigationStack { StudioAddDoseSheet(component: component) }
                    .tint(ForgeColor.trainingAccent)
                }
            } else if component != nil, loaded {
                Button {
                    // The builder reads the athlete profile and the Studio's state, so the controller loads first.
                    Task { await studio.load(repo: repo); building = true }
                } label: {
                    Label(String(localized: "Plan it in the Studio"), systemImage: "calendar.badge.plus")
                        .font(.system(.footnote, weight: .semibold))
                        .foregroundStyle(ForgeColor.chargeInk).padding(.horizontal, 10).frame(minHeight: 30)
                        .background(Capsule().fill(ForgeColor.charge.opacity(ForgeOpacity.wash)))
                }
                .buttonStyle(.plain)
                .sheet(isPresented: $building) {
                    StudioBuilderView(studio: studio, limits: PlanSafety.limits(
                        settingsJSON: UserDefaults.standard.string(forKey: TrainingSafety.settingsKey), age: studio.age),
                                      fromAgeLess: true)
                        .environmentObject(repo)
                }
            }
        }
        .task(id: component?.rawValue) {
            guard component != nil, let store = await repo.storeHandle() else { return }
            active = (try? await store.studioPlans())?.first { $0.status == .active }?.plan
            loaded = true
        }
    }
}

struct StudioAddDoseSheet: View {
    let component: StudioAddDose.Component
    @StateObject private var studio = StudioController()
    @EnvironmentObject private var repo: Repository
    @Environment(\.dismiss) private var dismiss
    @State private var saving = false

    /// The safety layer's limits from the stored record and the profile's age, as the coach's tools read them.
    private var limits: PlanLimits {
        PlanSafety.limits(settingsJSON: UserDefaults.standard.string(forKey: TrainingSafety.settingsKey), age: studio.age)
    }

    /// The followed plan with the step added from next week, after the validator's repairs; nil when nothing fits.
    private var added: (plan: StudioPlan, week: Int)? {
        StudioAddDoseLogic.added(component, studio: studio, limits: limits)
    }

    private var sentence: String {
        switch component {
        case .strength: return String(localized: "Adds 20 minutes of strength a week from next week.")
        case .zone13: return String(localized: "Adds about 30 easy minutes a week from next week.")
        case .zone45: return String(localized: "Adds 10 hard minutes a week from next week, as short intervals in one easy session.")
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if !studio.loaded {
                    ProgressView().frame(maxWidth: .infinity)
                } else if let added {
                    Text(sentence).font(ForgeFont.body).foregroundStyle(ForgeColor.text)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(String(localized: "Next week")).font(ForgeFont.section).proCaps().foregroundStyle(ForgeColor.text)
                    ForEach(added.plan.week(added.week)) { session in
                        StudioSessionCard(session: session, exerciseName: studio.exerciseName, compact: true)
                    }
                    NoopButton("Add to my plan", systemImage: "checkmark", kind: .primary,
                               fullWidth: true) {
                        guard !saving else { return }
                        saving = true
                        Task {
                            await studio.update(added.plan, repo: repo)
                            dismiss()
                        }
                    }
                    .disabled(saving)
                } else {
                    Text(String(localized: "No free day for it this week."))
                        .font(ForgeFont.body).foregroundStyle(ForgeColor.secondary)
                }
            }
            .padding(16)
        }
        .navigationTitle(String(localized: "Into my plan"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button(String(localized: "Cancel")) { dismiss() } }
        }
        .task { await studio.load(repo: repo) }
    }
}
#endif

#if os(iOS)
/// A new wearer's two AgeLess questions (round-2 plan C.P2.4): how much they train in a usual week and how much of it
/// leaves them out of breath. The plan's AgeLess line then starts from these instead of the typical start.
struct StudioAgeLessAnswersSheet: View {
    @ObservedObject var studio: StudioController
    @Environment(\.dismiss) private var dismiss
    @State private var minutes = 90
    @State private var breathless = StudioAgeLess.Answers.Breathless.some

    var body: some View {
        Form {
            Section(String(localized: "How much do you train in a usual week?")) {
                Stepper(value: $minutes, in: 0...900, step: 15) {
                    Text(String(localized: "\(minutes) min a week")).monospacedDigit()
                }
            }
            Section(String(localized: "How much of it leaves you out of breath?")) {
                Picker(String(localized: "Out of breath"), selection: $breathless) {
                    Text(String(localized: "Hardly any")).tag(StudioAgeLess.Answers.Breathless.none)
                    Text(String(localized: "Some")).tag(StudioAgeLess.Answers.Breathless.some)
                    Text(String(localized: "Much of it")).tag(StudioAgeLess.Answers.Breathless.much)
                }
                .pickerStyle(.segmented)
            }
            Section {
                Text(String(localized: "Your answers stay on this phone. Your own AgeLess replaces them once it has enough nights."))
                    .font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
            }
        }
        .navigationTitle(String(localized: "Your usual week"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button(String(localized: "Cancel")) { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button(String(localized: "Save")) {
                    studio.saveAgeLessAnswers(.init(trainingMinutesPerWeek: minutes, breathless: breathless))
                    dismiss()
                }
            }
        }
        .onAppear {
            if let a = studio.ageLessStart?.answers { minutes = a.trainingMinutesPerWeek; breathless = a.breathless }
        }
    }
}
#endif

#if os(iOS)
/// A weight-loss plan's weight card (round-2 plan C.P3.2 and C.P3.3): the plan from start to target, then the
/// benefits in stages, read from the weight page's own snapshot. Units follow the body unit, never kg only.
struct StudioWeightCard: View {
    let snapshot: WeightTracker.Snapshot
    let motives: [StudioMotive]
    /// When the target is reached, the slowing, the hold and training's share (C.P3.2, S49); nil without a pace.
    var picture: StudioWeightPicture? = nil
    @State private var settingTarget = false
    @EnvironmentObject private var repo: Repository

    private func mass(_ kg: Double) -> String { LongTermFormat.value(kg, .weight) }

    private var lines: [String] {
        guard let goal = snapshot.goal else { return [] }
        var out: [String] = []
        for b in StudioNutrition.benefits(startKg: goal.baseline, trendKg: snapshot.trendKg, motives: motives) {
            switch b {
            case .fivePercentAt(let kg):
                out.append(String(localized: "At \(mass(kg)) you reach 5 % less."))
            case .fivePercentReached:
                out.append(String(localized: "5 % less: blood pressure, blood sugar and blood fats usually improve measurably."))
            case .knees(let lost, let perStep):
                out.append(String(localized: "\(mass(lost)) less: about \(mass(perStep)) less load on your knees with each step."))
            case .breathingPauses:
                out.append(String(localized: "In one long study, 10 % less weight went with about 26 % fewer breathing pauses at night. An observation, not a promise."))
            }
        }
        return out
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label {
                Text(snapshot.goal.map { String(localized: "Your weight plan: \(mass($0.baseline)) → \(mass($0.target)).") }
                     ?? String(localized: "Set a target weight on the weight page."))
                    .font(ForgeFont.body).foregroundStyle(ForgeColor.text)
                    .fixedSize(horizontal: false, vertical: true)
            } icon: {
                Image(systemName: "scalemass").foregroundStyle(ForgeColor.chargeInk)
            }
            if snapshot.goal == nil {
                Button(String(localized: "Set a target weight")) { settingTarget = true }
                    .font(.system(.callout, weight: .semibold)).foregroundStyle(ForgeColor.chargeInk)
                    .frame(minHeight: 44)
            }
            ForEach(pictureLines + lines, id: \.self) { line in
                Text(line).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text(String(localized: "Two to three strength sessions a week protect muscle while you lose."))
                .font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .forgeCard()
        .sheet(isPresented: $settingTarget) {
            NavigationStack { LongTermGoalSetupView(onDone: { settingTarget = false }, dismissesItself: false) }
                .environmentObject(repo)
        }
    }

    /// The forecast's lines: how long, the slowing, training's share, the hold. Weeks are a range of the band.
    private var pictureLines: [String] {
        guard let picture else { return [] }
        var out: [String] = []
        if let w = picture.goalWeeks {
            out.append(w.lowerBound == w.upperBound
                ? String(localized: "About \(w.lowerBound) weeks at the pace you are going.")
                : String(localized: "About \(w.lowerBound) to \(w.upperBound) weeks at the pace you are going."))
        }
        if let share = picture.trainingShare {
            let (lo, hi) = StudioWeightCardLogic.sharePercents(share)
            out.append(String(localized: "Training's part: about \(lo) to \(hi) % of the weekly deficit, if you don't eat it back."))
        }
        out.append(String(localized: "Training alone moves weight little. It helps most with keeping weight off and with keeping your muscle."))
        if let week = picture.plateauWeek {
            out.append(String(localized: "Around week \(week) the loss slows. That is expected: a lighter body burns less."))
        }
        if picture.holdFromWeek != nil {
            out.append(String(localized: "After the goal, the plan holds: lots of everyday movement and a weigh-in each week."))
        }
        return out
    }
}
#endif
