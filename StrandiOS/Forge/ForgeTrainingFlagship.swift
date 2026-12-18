#if os(iOS)
import SwiftUI
import StrandDesign
import StrandAnalytics
import StrandCore
import StrandTraining
import WhoopStore

/// The flagship training parts on the Training tab (Training Load plan §9.7), as two calm sections instead of loose
/// pieces (design critique 2026-11-30):
///   - "Your plan": the safety notes, then today's session of each walking or running plan as one card with its picture and the one answer a
///     wearer gives most (done). The rest of a plan is a tap away on its own page; a plan not started is a quiet row.
///   - "Your body": the spared body parts, "Go easy on a body part" and "Not feeling well?" as rows of one group.
/// The one offer of Detailed sits at the end as a quiet line. Everything comes from the guidance read and the one
/// plan; the words are `TrainingFlagshipText`, as on Android.
struct ForgeTrainingFlagship: View {
    let guidance: TrainingGuidanceReader.Snapshot?
    /// The strength side of "Your plans": the followed plan and today's open routines (design round 2026-12-02).
    @ObservedObject var hub: TrainingHubModel
    var onStartRoutine: (TrainingRoutine) -> Void = { _ in }
    /// The same start from a sheet that closes itself first (the Studio plan page's session sheet).
    var onStartRoutineFromSheet: ((TrainingRoutine) -> Void)? = nil
    var onAsk: ((String) -> Void)? = nil
    @EnvironmentObject private var repo: Repository
    @EnvironmentObject private var profileStore: ProfileStore
    @State private var walk: TrainingLadderState?
    @State private var run: TrainingLadderState?
    @State private var setup: LadderPlan.Kind?
    @State private var editingLadder: LadderPlan.Kind?
    @State private var choosingPlan = false
    @State private var picked: StudioStartChoice?
    /// The proven system the Studio builder starts from, when one was picked.
    @State private var buildingStrength = false
    @State private var openProgram: OpenedProgram?
    /// The Training Studio: the one plan for every kind of training, shown first while one is followed.
    @StateObject private var studio = StudioController()
    /// The Studio builder to open, with the system it starts from. An item, not a flag: a flag's sheet can read the
    /// system from before it was set.
    @State private var buildingStudio: StudioBuildRequest?
    #if DEBUG
    @State private var demoPage: StudioDemoPage?
    #endif
    private var limits: PlanLimits { PlanSafety.limits(guidance?.safety ?? TrainingSafety.Constraints()) }

    private var stopped: Bool { guidance?.safety.stop ?? false }
    private var todayRoutines: [TrainingRoutine] { hub.loaded ? hub.openRoutines(on: Date()) : [] }
    /// The followed strength programme, unless it is the holder of a Studio plan's routines: the Studio card shows
    /// those sessions, so they never appear twice.
    private var strengthProgram: TrainingProgram? {
        hub.activeStrengthProgram.flatMap { StudioPlanSync.isCarrier($0) ? nil : $0 }
    }
    private var hasStrength: Bool { strengthProgram != nil || (!todayRoutines.isEmpty && studio.active == nil) }

    /// The next strength session after today's open ones: the first day of the coming week with a routine, today
    /// counted only while something is still open, so a routine already done today is never shown as "next".
    private var nextStrength: (day: String, routine: TrainingRoutine)? {
        guard hub.loaded, todayRoutines.isEmpty else { return nil }
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        for offset in 1..<8 {
            guard let day = cal.date(byAdding: .day, value: offset, to: today),
                  let routine = hub.routines(on: day).first else { continue }
            return (Repository.localDayKey(day), routine)
        }
        return nil
    }

    /// Whether any plan still has a session open today.
    private var anythingToday: Bool {
        let today = Repository.localDayKey(Date())
        let ladderOpen = [walk, run].compactMap { $0 }.contains { state in
            state.week.contains { $0.day == today && ($0.status == .planned || $0.status == .moved) }
        }
        return !todayRoutines.isEmpty || ladderOpen
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let guidance { TrainingSafetyNotes(constraints: guidance.safety) }
            // "Your plans": every plan in one place, strength beside walking and running, today's session first in
            // each, and one clear way to a new plan (owner 2026-12-02: the strength assistant was five taps deep).
            // The week's plan, day by day, opens from the heading; it was a second "plan" row under Tools.
            HStack(alignment: .firstTextBaseline) {
                sectionTitle(TrainingFlagshipText.yourPlans)
                Spacer()
                NavigationLink(value: ForgeRoute.weekPlan) {
                    Text("Week").font(.system(.subheadline)).foregroundStyle(ForgeColor.trainingAccent)
                }
                .padding(.horizontal, 4).padding(.top, 12)
            }
            if let plan = studio.active {
                StudioActiveCard(studio: studio, plan: plan, limits: limits, todayRoutines: todayRoutines,
                                 onStartRoutine: onStartRoutine, onStartRoutineFromSheet: onStartRoutineFromSheet,
                                 advice: guidance?.advice)
            }
            ForEach(studio.drafts) { draft in
                NavigationLink {
                    StudioDraftReview(studio: studio, plan: draft, limits: limits, onAsk: onAsk)
                } label: {
                    HStack(spacing: 12) {
                        ForgeSymbolTile(symbol: draft.origin == .coach || draft.origin == .imported ? "sparkles" : "doc.text",
                                        tint: ForgeColor.tabTint(.training), size: 32)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(StudioPlanText.title(draft)).font(.system(.callout, weight: .semibold)).foregroundStyle(ForgeColor.text)
                            Text(StudioOriginText.line(draft.origin)).font(ForgeFont.caption)
                                .foregroundStyle(ForgeColor.secondary)
                        }
                        Spacer(minLength: 8)
                        Image(systemName: "chevron.right").font(.system(.footnote, weight: .semibold))
                            .foregroundStyle(ForgeColor.tertiary).accessibilityHidden(true)
                    }
                    .padding(.horizontal, 16).frame(minHeight: 56)
                    .background(ForgeCardSurface(radius: ForgeRadius.card))
                }
                .buttonStyle(.plain)
            }
            if hasStrength {
                ForgeStrengthPlanCard(program: strengthProgram, todayRoutines: todayRoutines, next: nextStrength,
                                      muscles: (todayRoutines.first ?? nextStrength?.routine).map {
                                          TrainingMuscleProjection.routine($0, exercises: hub.exerciseById)
                                      },
                                      onStart: onStartRoutine, onAsk: onAsk,
                                      onSkip: { routine, reason in
                                          Task { await hub.skipToday(routine, reason: reason, repo: repo) }
                                      }) {
                    if let id = strengthProgram?.id { openProgram = OpenedProgram(id: id) }
                }
            }
            if let walk { ForgePlanTodayCard(state: walk, onSettings: { editingLadder = .walk }) { reload() } }
            if let run { ForgePlanTodayCard(state: run, onSettings: { editingLadder = .run }) { reload() } }
            newPlanButton
            // Asking the coach for today belongs to every kind of training, so it sits under the plans, and only
            // while no plan has a session left today (design check 2026-12-02: it sat inside the strength card).
            if let onAsk, !anythingToday {
                ForgeChip(title: String(localized: "Plan today with the coach"), systemImage: "sparkles") {
                    onAsk(String(localized: "Look at my Charge, this week's training and my routines, and suggest what I should train today."))
                }
            }
            if guidance?.offerDetailedMode == true { ForgeModeOfferLine() }
        }
        .task(id: "\(repo.refreshSeq)|\(guidance?.today ?? "")|\(guidance?.safety.noProgression ?? false)") { await load() }
        .sheet(item: $setup) { kind in
            // A new walking or running plan takes over from a followed Studio plan, which rests (its done days stay).
            TrainingLadderSetupSheet(kind: kind) { restStudioThenReload() }
        }
        .sheet(item: $editingLadder) { kind in
            TrainingLadderSetupSheet(kind: kind, existing: kind == .walk ? walk?.plan : run?.plan) { reload() }
                .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $choosingPlan, onDismiss: openPicked) {
            // The Studio's start (four ways in, then single-kind plans) unless the safety layer has stopped training,
            // where only the strength plan stays on offer.
            if stopped {
                ForgeNewPlanSheet(offerStudio: false, offerWalk: false, offerRun: false) { choice in
                    picked = choice == .strength ? .strength : nil
                    choosingPlan = false
                }
                .presentationDetents([.medium])
            } else {
                StudioStartSheet(hasCoach: onAsk != nil, offerWalk: walk == nil, offerRun: run == nil) { choice in
                    picked = choice
                    choosingPlan = false
                }
            }
        }
        #if DEBUG
        .fullScreenCover(item: $demoPage) { page in
            StudioDemoPageView(page: page, studio: studio, limits: limits)
        }
        #endif
        .sheet(item: $buildingStudio) { request in
            StudioBuilderView(studio: studio, limits: limits, system: request.system, onFinished: { reload() },
                              quick: request.quick)
                .environmentObject(repo)
        }
        .sheet(isPresented: $buildingStrength) {
            NavigationStack {
                TrainingPlanBuilderView(model: hub) { saved in
                    buildingStrength = false
                    restStudioThenReload()
                    openProgram = OpenedProgram(id: saved.id)
                }
                .environmentObject(repo)
            }
        }
        .sheet(item: $openProgram) { opened in
            NavigationStack {
                if let program = hub.program(opened.id) {
                    TrainingProgramDetailView(program: program, model: hub, presentedAsSheet: true)
                        .environmentObject(repo)
                }
            }
        }
    }

    /// The chooser closes first, then the chosen plan's own sheet opens: two sheets never stack.
    private func openPicked() {
        guard let choice = picked else { return }
        picked = nil
        switch choice {
        case .compose:
            buildingStudio = StudioBuildRequest(system: nil)
        case .quick:
            buildingStudio = StudioBuildRequest(system: nil, quick: true)
        case .system(let system):
            buildingStudio = StudioBuildRequest(system: system)
        case .coach:
            onAsk?(String(localized: "Let us build a new training plan in the Training Studio together. Look at my data first and only ask me what you cannot find there."))
        case .importText(let text):
            onAsk?(String(localized: "Import this training plan into the Training Studio as a draft:") + "\n\n" + text)
        case .strength: buildingStrength = true
        case .walk: setup = .walk
        case .run: setup = .run
        }
    }

    /// One plain, clearly placed way to a new plan, under the plans there are.
    private var newPlanButton: some View {
        Button { choosingPlan = true } label: {
            HStack(spacing: 12) {
                Image(systemName: "plus").font(.system(size: 15, weight: .bold))
                    .foregroundStyle(ForgeColor.trainingAccent)
                    .frame(width: 32, height: 32)
                    .background(Circle().fill(ForgeColor.trainingAccent.opacity(0.16)))
                    .accessibilityHidden(true)
                Text(TrainingFlagshipText.newPlan).font(.system(.callout, weight: .semibold))
                    .foregroundStyle(ForgeColor.text)
                Spacer(minLength: 8)
                Image(systemName: "chevron.right").font(.system(.footnote, weight: .semibold))
                    .foregroundStyle(ForgeColor.tertiary).accessibilityHidden(true)
            }
            .padding(.horizontal, 16).frame(minHeight: 56)
            .background(ForgeCardSurface(radius: ForgeRadius.card))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func reload() { Task { await load() } }

    private func restStudioThenReload() {
        Task {
            if let plan = studio.active { await studio.rest(plan, repo: repo) }
            await load()
        }
    }

    private func load() async {
        let hold = guidance?.safety.noProgression ?? false
        walk = await TrainingLadderState.read(repo: repo, kind: .walk, hold: hold)
        run = await TrainingLadderState.read(repo: repo, kind: .run, hold: hold)
        await studio.load(repo: repo)
        await studio.loadAgeLess(repo: repo, age: profileStore.exactAge, sexValue: profileStore.sex)
        #if DEBUG
        if let page = StudioDemoPage.requested {
            if page == .builder { buildingStudio = StudioBuildRequest(system: nil) } else { demoPage = page }
        }
        #endif
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title).font(ForgeFont.section).proCaps().foregroundStyle(ForgeColor.text).legibleOnPhoto()
            .accessibilityAddTraits(.isHeader)
            .padding(.horizontal, 4).padding(.top, 12)
    }
}

/// "Your body" (§9.7): going easy on a body part and "Not feeling well?", always in reach on the Training tab but
/// below the week, since they are needed rarely (design check 2026-12-02: they sat between the plans and the week).
struct ForgeTrainingBodySection: View {
    let guidance: TrainingGuidanceReader.Snapshot?
    /// Today's page keeps only what is urgent: the marks being spared and "Not feeling well?"; the rest sits in More.
    var onlyUrgent = false
    /// More keeps going easy on a body part only; "Not feeling well?" lives on Today's page.
    var showUnwell = true
    @EnvironmentObject private var repo: Repository
    @State private var unwell = false
    @State private var caring = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if !onlyUrgent {
                Text(TrainingFlagshipText.yourBody).font(ForgeFont.section).proCaps().foregroundStyle(ForgeColor.text).legibleOnPhoto()
                    .accessibilityAddTraits(.isHeader)
                    .padding(.horizontal, 4).padding(.top, 12)
            }
            bodyGroup
        }
        .sheet(isPresented: $unwell) { TrainingUnwellSheet() }
        .sheet(isPresented: $caring) { BodyCareSheet() }
    }

    private var bodyGroup: some View {
        ForgeGroup {
            ForEach(guidance?.bodyCare ?? [], id: \.part) { mark in
                HStack(spacing: 12) {
                    Image(systemName: "bandage.fill").font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(ForgeColor.effort).frame(width: 28).accessibilityHidden(true)
                    Text(TrainingFlagshipText.sparing(mark)).font(.system(.callout, weight: .semibold))
                        .foregroundStyle(ForgeColor.text).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 8)
                    Button(TrainingFlagshipText.remove) {
                        BodyCarePrefs.change(repo: repo) { $0.filter { $0.part != mark.part } }
                    }
                    .font(.system(.subheadline, weight: .semibold))
                    .foregroundStyle(ForgeColor.trainingAccent)
                    .frame(minHeight: 44)
                }
                .padding(.horizontal, 16).padding(.vertical, 6)
                ForgeRowDivider(inset: 56)
            }
            if !onlyUrgent {
                Button { caring = true } label: {
                    ForgeRow(systemImage: "bandage", tint: ForgeColor.effort, title: TrainingFlagshipText.goEasyOn,
                             subtitle: TrainingFlagshipText.goEasyRowCaption, plainMark: true)
                }
                if showUnwell { ForgeRowDivider(inset: 56) }
            }
            if showUnwell {
                Button { unwell = true } label: {
                    ForgeRow(systemImage: "cross.case.fill", tint: ForgeColor.cyclePeriod,
                             title: TrainingFlagshipText.unwellTitle, subtitle: TrainingFlagshipText.unwellRowCaption,
                             plainMark: true)
                }
            }
        }
        .buttonStyle(.plain)
    }
}

/// Today's session of one walking or running plan: a drawn mark instead of a photo (owner 2026-12-02: the photos
/// looked AI-made), the session in words, the stage as a thin bar, "Done" as the card's one strong button and the
/// plan's settings one tap away in a sheet. "It hurt" and "skipped" wait in a quieter menu; the whole plan opens
/// on its own page.
struct ForgePlanTodayCard: View {
    let state: TrainingLadderState
    var onSettings: () -> Void = {}
    var onChanged: () -> Void
    @EnvironmentObject private var repo: Repository

    private var today: String { Repository.localDayKey(Date()) }
    private var entry: PlannedDay? { state.week.first { $0.day == today } }
    private var next: PlannedDay? { state.week.first { $0.day > today && ($0.status == .planned || $0.status == .moved) } }
    private var symbol: String { state.plan.kind == .walk ? "figure.walk" : "figure.run" }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .center, spacing: 12) {
                NavigationLink { ForgeLadderPlanPage(kind: state.plan.kind) } label: {
                    HStack(alignment: .center, spacing: 12) {
                        ForgeSymbolTile(symbol: symbol, tint: ForgeColor.trainingAccent, size: 44)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(overline).font(ForgeFont.overDate).foregroundStyle(ForgeColor.trainingAccent)
                            Text(headline).font(.system(.headline)).foregroundStyle(ForgeColor.text)
                                .fixedSize(horizontal: false, vertical: true)
                            Text(TrainingFlagshipText.planLine(state.plan, step: state.step, today: today))
                                .font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                        }
                        Spacer(minLength: 0)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                ForgePlanSettingsButton(action: onSettings)
            }
            ForgePlanBar(share: ForgeLadderPlanPage.share(state, today: today))
            answers
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .forgeCard(radius: ForgeRadius.card, padding: 16)
    }

    @ViewBuilder private var answers: some View {
        if let entry, entry.status == .planned || entry.status == .moved {
            HStack(spacing: 16) {
                Button { answer(entry, .done) } label: {
                    Label(TrainingFlagshipText.markDone, systemImage: "checkmark")
                        .font(.system(.subheadline, weight: .semibold))
                        .foregroundStyle(ForgeColor.onTrainingAccent)
                        .padding(.horizontal, 20).frame(minHeight: 44)
                        .background(Capsule().fill(ForgeColor.trainingAccent))
                }
                .buttonStyle(.plain)
                Menu {
                    Button(TrainingFlagshipText.markPainful) { answer(entry, .painful) }
                    Button(TrainingFlagshipText.markSkipped) { answer(entry, .skipped) }
                } label: {
                    Text(TrainingFlagshipText.otherAnswer).font(.system(.subheadline, weight: .semibold))
                        .foregroundStyle(ForgeColor.trainingAccent).frame(minHeight: 44)
                }
            }
        } else if let entry, entry.status == .done || entry.status == .skipped {
            HStack {
                Label(entry.status == .done ? TrainingFlagshipText.doneToday : TrainingFlagshipText.skippedToday,
                      systemImage: entry.status == .done ? "checkmark.circle.fill" : "minus.circle")
                    .font(.system(.subheadline, weight: .semibold))
                    .foregroundStyle(entry.status == .done ? ForgeColor.trainingAccent : ForgeColor.secondary)
                Spacer()
                Button(TrainingFlagshipText.undo) { answer(entry, .undo) }
                    .font(.system(.subheadline, weight: .semibold)).foregroundStyle(ForgeColor.trainingAccent)
                    .frame(minHeight: 44)
            }
        }
    }

    /// "Today" over a session due today, else the day of the next one.
    private var overline: String {
        if let entry, LadderProgress.step(of: entry) != nil { return TrainingFlagshipText.today }
        if let next { return ForgeLadderPlanPage.dayName(next.day) }
        return TrainingFlagshipText.planName(state.plan.kind)
    }

    private var headline: String {
        if let entry, let step = LadderProgress.step(of: entry) { return TrainingFlagshipText.session(step) }
        if let next, let step = LadderProgress.step(of: next) { return TrainingFlagshipText.session(step) }
        return TrainingFlagshipText.noSessionThisWeek
    }

    private func answer(_ entry: PlannedDay, _ answer: LadderPlanSync.Answer) {
        Task {
            guard let store = await repo.storeHandle() else { return }
            await LadderPlanSync.answer(store: store, id: entry.id, answer)
            await repo.refreshTrainingGuidance()
            onChanged()
        }
    }
}

/// A walking or running plan on its own page: the stage reached as a ring, the coming days, how the plan grows, and
/// ending it at the bottom behind a confirmation.
struct ForgeLadderPlanPage: View {
    let kind: LadderPlan.Kind
    @EnvironmentObject private var repo: Repository
    @Environment(\.dismiss) private var dismiss
    @State private var state: TrainingLadderState?
    @State private var confirmEnd = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let state {
                    header(state)
                    days(state)
                    VStack(alignment: .leading, spacing: 8) {
                        Text(TrainingFlagshipText.howItGrowsTitle).font(ForgeFont.cardTitle).proCaps().foregroundStyle(ForgeColor.text)
                        Text(state.plan.tier == .ambitious ? TrainingFlagshipText.howItGrowsRace
                                                           : TrainingFlagshipText.howItGrows).font(ForgeFont.body).foregroundStyle(ForgeColor.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .forgeCard(radius: ForgeRadius.card, padding: 16)
                    Button(TrainingFlagshipText.endPlan, role: .destructive) { confirmEnd = true }
                        .font(.system(.body, weight: .semibold))
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .padding(.top, 8)
                } else {
                    ProgressView().frame(maxWidth: .infinity, minHeight: 200)
                }
            }
            .padding(16)
        }
        .background(ForgeBackground(tab: .training))
        .navigationTitle(TrainingFlagshipText.planName(kind))
        .navigationBarTitleDisplayMode(.inline)
        .task(id: repo.refreshSeq) { await load() }
        .confirmationDialog(TrainingFlagshipText.endPlanQuestion, isPresented: $confirmEnd, titleVisibility: .visible) {
            Button(TrainingFlagshipText.endPlan, role: .destructive) { end() }
        } message: {
            Text(TrainingFlagshipText.endPlanDetail)
        }
    }

    private func load() async {
        let hold = repo.trainingGuidance?.safety.noProgression ?? false
        state = await TrainingLadderState.read(repo: repo, kind: kind, hold: hold)
    }

    /// How far the plan has come, 0 to 1: the race plan with the weeks gone, a ladder with its stages. One rule for
    /// the page's ring and the card's bar.
    static func share(_ s: TrainingLadderState, today: String) -> Double {
        guard s.plan.tier == .ambitious else { return Double(s.step + 1) / Double(max(1, s.plan.ladder.count)) }
        let total = s.plan.weeksToRace(from: s.plan.startedOn) ?? 1
        let left = s.plan.weeksToRace(from: today) ?? 0
        return total > 0 ? Double(total - left) / Double(total) : 1
    }

    private func header(_ s: TrainingLadderState) -> some View {
        let today = Repository.localDayKey(Date())
        let race = s.plan.tier == .ambitious
        let share = Self.share(s, today: today)
        return HStack(spacing: 16) {
            ZStack {
                Circle().stroke(ForgeColor.fill, lineWidth: 8)
                Circle().trim(from: 0, to: max(0.03, share))
                    .stroke(ForgeColor.trainingAccent, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Image(systemName: kind == .walk ? "figure.walk" : "figure.run")
                    .font(.system(size: 26, weight: .semibold)).foregroundStyle(ForgeColor.trainingAccent)
            }
            .frame(width: 84, height: 84)
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(TrainingFlagshipText.planProgress(s.plan, step: s.step, today: today))
                    .font(.system(.title3, weight: .bold)).foregroundStyle(ForgeColor.text)
                if race, let raw = s.plan.raceDistance, let d = RunAnchor.RaceDistance(rawValue: raw),
                   let day = s.plan.raceDay {
                    Text("\(RunTimesText.distance(d)) · \(TrainingFlagshipText.shortDate(day))").font(ForgeFont.body)
                        .foregroundStyle(ForgeColor.secondary)
                }
                if s.plan.ladder.indices.contains(s.step) {
                    Text(TrainingFlagshipText.session(s.plan.ladder[s.step])).font(ForgeFont.body)
                        .foregroundStyle(ForgeColor.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .forgeCard(radius: ForgeRadius.card, padding: 16)
    }

    private func days(_ s: TrainingLadderState) -> some View {
        let today = Repository.localDayKey(Date())
        let shown = s.week.filter { $0.day >= today && LadderProgress.step(of: $0) != nil }
        return VStack(alignment: .leading, spacing: 8) {
            Text(TrainingFlagshipText.comingDays).font(ForgeFont.cardTitle).proCaps().foregroundStyle(ForgeColor.text)
                .padding(.horizontal, 4)
            ForgeGroup {
                ForEach(Array(shown.enumerated()), id: \.element.id) { index, entry in
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text(entry.day == today ? TrainingFlagshipText.today : Self.dayName(entry.day))
                            .font(.system(.subheadline, weight: .semibold)).foregroundStyle(ForgeColor.text)
                            .frame(width: 92, alignment: .leading)
                        Text(LadderProgress.step(of: entry).map(TrainingFlagshipText.session) ?? "")
                            .font(ForgeFont.body).foregroundStyle(ForgeColor.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                        if entry.status == .done {
                            Image(systemName: "checkmark.circle.fill").foregroundStyle(ForgeColor.trainingAccent)
                                .accessibilityLabel(Text(TrainingFlagshipText.markDone))
                        }
                    }
                    .padding(.horizontal, 16).padding(.vertical, 12)
                    .accessibilityElement(children: .combine)
                    if index < shown.count - 1 { ForgeRowDivider(inset: 16) }
                }
                if shown.isEmpty {
                    Text(TrainingFlagshipText.noSessionThisWeek).font(ForgeFont.body).foregroundStyle(ForgeColor.secondary)
                        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    private func end() {
        Task {
            guard let store = await repo.storeHandle() else { return }
            UserDefaults.standard.removeObject(forKey: kind.settingsKey)
            await LadderPlanSync.end(store: store, kind: kind, today: Repository.localDayKey(Date()))
            await repo.refreshTrainingGuidance()
            dismiss()
        }
    }

    static func dayName(_ day: String) -> String {
        TrainingLadderSetupSheet.weekdayName(PlannedWeek.weekday(of: day))
    }
}

/// The one offer of Detailed (§9.3) as a quiet line at the end, never a card that pushes in front of the plan.
struct ForgeModeOfferLine: View {
    @EnvironmentObject private var repo: Repository

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(TrainingFlagshipText.offerDetailed).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 20) {
                Button(TrainingFlagshipText.showDetailed) { TrainingModeOffer.answer(repo: repo, .detailed) }
                    .foregroundStyle(ForgeColor.trainingAccent)
                Button(TrainingFlagshipText.keepSimple) { TrainingModeOffer.answer(repo: repo, .simple) }
                    .foregroundStyle(ForgeColor.secondary)
            }
            .font(.system(.subheadline, weight: .semibold))
            .frame(minHeight: 44)
        }
        .padding(.horizontal, 4).padding(.top, 8)
    }
}

/// A plan's stage as a thin bar under its card, the same share the plan page's ring shows.
struct ForgePlanBar: View {
    let share: Double
    var tint: Color = ForgeColor.trainingAccent

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(ForgeColor.fill)
                Capsule().fill(tint.gradient)
                    .frame(width: max(6, geo.size.width * min(1, max(0, share))))
            }
        }
        .frame(height: 6)
        .accessibilityHidden(true)
    }
}

/// The plan's settings, as a round button beside its title: the sheet it opens changes days and kind and ends the plan.
struct ForgePlanSettingsButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "slider.horizontal.3")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(ForgeColor.secondary)
                .frame(width: 36, height: 36)
                .background(Circle().fill(ForgeColor.fill))
                .frame(width: 44, height: 44)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(TrainingFlagshipText.planSettings))
    }
}

/// The followed strength plan in "Your plans" (design round 2026-12-02): today's routine (started from the big button), else the next
/// session and its day, with where the block stands under it. A tap opens the whole plan (days, exercises, block),
/// the strength plan's settings. The coach's quick asks for today's routine follow when the coach is on.
struct ForgeStrengthPlanCard: View {
    let program: TrainingProgram?
    let todayRoutines: [TrainingRoutine]
    let next: (day: String, routine: TrainingRoutine)?
    /// The shown session's muscles for its picture; nil keeps the dumbbell tile.
    var muscles: [String: Double]? = nil
    var onStart: (TrainingRoutine) -> Void
    var onAsk: ((String) -> Void)?
    /// Today's session will not happen, with the wearer's reason (L6).
    var onSkip: ((TrainingRoutine, PlanSkipReason?) -> Void)? = nil
    var onOpen: () -> Void

    private var today: String { Repository.localDayKey(Date()) }
    private var routine: TrainingRoutine? { todayRoutines.first }
    private var progress: String? { program.map { TrainingFlagshipText.strengthProgress($0, today: today) } }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .center, spacing: 8) {
                Button(action: onOpen) {
                    HStack(alignment: .center, spacing: 12) {
                        // The session's own muscles rather than one dumbbell for every plan (openGym review
                        // 2026-12-05): legs day and push day read apart at a glance.
                        if let muscles, !muscles.isEmpty {
                            TrainingMusclePicture(values: muscles, showsBack: true, height: 52)
                        } else {
                            ForgeSymbolTile(symbol: "dumbbell.fill", tint: TrainingLane.strength.color, size: 44)
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text(overline).font(ForgeFont.overDate).foregroundStyle(ForgeColor.trainingAccent)
                            Text(headline).font(.system(.headline)).foregroundStyle(ForgeColor.text)
                                .fixedSize(horizontal: false, vertical: true)
                            if let caption {
                                Text(caption).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                            }
                        }
                        Spacer(minLength: 0)
                        if program != nil {
                            Image(systemName: "chevron.right").font(.system(.footnote, weight: .semibold))
                                .foregroundStyle(ForgeColor.tertiary).accessibilityHidden(true)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(program == nil)
                // Start lives in the tab's one big button, whose sheet offers today's plan first (owner 2026-12-05:
                // two start buttons on one screen). What changes today's session stays here in one menu.
                if let routine, onAsk != nil || todayRoutines.count > 1 || onSkip != nil {
                    Menu {
                        if let onAsk {
                            Button(String(localized: "Shorter, please"), systemImage: "arrow.down.right.and.arrow.up.left") {
                                onAsk(String(localized: "Make today's planned session shorter, about half the time, and tell me what to keep."))
                            }
                            Button(String(localized: "Other routine"), systemImage: "arrow.triangle.2.circlepath") {
                                onAsk(String(localized: "Suggest a different routine for today from my plan, given my Charge and this week's training."))
                            }
                        }
                        if todayRoutines.count > 1 {
                            Section(TrainingFlagshipText.moreToday) {
                                ForEach(todayRoutines.dropFirst(), id: \.id) { other in
                                    Button(other.title) { onStart(other) }
                                }
                            }
                        }
                        if let onSkip {
                            Menu {
                                ForEach(PlanSkipReason.allCases, id: \.self) { reason in
                                    Button(PlanBoardText.skipReason(reason), systemImage: PlanBoardText.symbol(reason)) {
                                        onSkip(routine, reason)
                                    }
                                }
                                Button(PlanBoardText.noReason) { onSkip(routine, nil) }
                            } label: {
                                Label(PlanBoardText.notToday, systemImage: "calendar.badge.minus")
                            }
                        }
                    } label: {
                        Image(systemName: "ellipsis").font(.system(.body, weight: .semibold))
                            .foregroundStyle(ForgeColor.trainingAccent)
                            .frame(width: 44, height: 44)
                            .background(Circle().fill(ForgeColor.trainingAccent.opacity(ForgeOpacity.wash)))
                    }
                    .accessibilityLabel(Text(TrainingFlagshipText.moreToday))
                }
            }
            if let share = blockShare { ForgePlanBar(share: share, tint: TrainingLane.strength.color) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .forgeCard(radius: ForgeRadius.card, padding: 16)
    }

    /// "Today" over a routine due today, the next session's day otherwise, the plan's name without either.
    private var overline: String {
        if routine != nil { return TrainingFlagshipText.today }
        if let next { return ForgeLadderPlanPage.dayName(next.day) }
        return TrainingFlagshipText.strengthPlan
    }

    private var headline: String {
        routine?.title ?? next?.routine.title ?? program?.title ?? TrainingFlagshipText.strengthPlan
    }

    /// What the headline does not say already: the routine's size and the plan's progress.
    private var caption: String? {
        if let shown = routine ?? next?.routine {
            let exercises = String(localized: "\(shown.exercises.count) exercises")
            return progress.map { "\(exercises) · \($0)" } ?? exercises
        }
        return progress
    }

    /// The block's weeks gone, from the one block rule; nil for a plan without a block.
    private var blockShare: Double? {
        guard let program, let state = TrainingBlockState.resolve(block: program.block, today: today),
              state.weeks > 0 else { return nil }
        return state.isFinished ? 1 : Double(state.week) / Double(state.weeks)
    }
}

/// "Which plan?" (design round 2026-12-02): strength, walking or running, each with one line on what it is. A
/// plan already running stays out, so the sheet never offers a second walking plan.
struct ForgeNewPlanSheet: View {
    enum Choice { case studio, strength, walk, run }

    var offerStudio = false
    let offerWalk: Bool
    let offerRun: Bool
    let pick: (Choice) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(TrainingFlagshipText.newPlanQuestion).font(.system(.title3, weight: .bold))
                .foregroundStyle(ForgeColor.text)
                .padding(.horizontal, 4)
                .accessibilityAddTraits(.isHeader)
            ForgeGroup {
                if offerStudio {
                    row(.studio, symbol: "square.stack.3d.up.fill", tint: ForgeColor.tabTint(.training),
                        title: String(localized: "One plan for everything"),
                        subtitle: String(localized: "Strength, endurance and more in one plan, built around your goals and your week."))
                    ForgeRowDivider(inset: 72)
                }
                row(.strength, symbol: "dumbbell.fill", tint: ForgeColor.effort, title: TrainingFlagshipText.strengthPlan,
                    subtitle: TrainingFlagshipText.strengthPlanPitch)
                if offerWalk {
                    ForgeRowDivider(inset: 72)
                    row(.walk, symbol: "figure.walk", tint: ForgeColor.trainingAccent,
                        title: TrainingFlagshipText.planName(.walk), subtitle: TrainingFlagshipText.walkPlanPitch)
                }
                if offerRun {
                    ForgeRowDivider(inset: 72)
                    row(.run, symbol: "figure.run", tint: ForgeColor.trainingAccent,
                        title: TrainingFlagshipText.planName(.run), subtitle: TrainingFlagshipText.runPlanPitch)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16).padding(.top, 24)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(ForgeBackground(tab: .training))
        .presentationDragIndicator(.visible)
    }

    private func row(_ choice: Choice, symbol: String, tint: Color, title: String, subtitle: String) -> some View {
        Button { pick(choice) } label: {
            HStack(spacing: 16) {
                ForgeSymbolTile(symbol: symbol, tint: tint, size: 40)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.system(.body, weight: .semibold)).foregroundStyle(ForgeColor.text)
                    Text(subtitle).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                Image(systemName: "chevron.right").font(.system(.footnote, weight: .semibold))
                    .foregroundStyle(ForgeColor.tertiary).accessibilityHidden(true)
            }
            .padding(.horizontal, 16).padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// "Your fitness" (Training Load plan Q74): each dimension against the wearer's own value of about eight weeks
/// ago (`FitnessProfile`), the biggest real change as the headline, no total and no comparison with others.
struct ForgeFitnessProfileCard: View {
    let history: ResolvedStrengthHistory
    @EnvironmentObject private var repo: Repository
    @State private var profile: FitnessProfile.Profile?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(FitnessProfileText.title).font(ForgeFont.section).proCaps().foregroundStyle(ForgeColor.text).legibleOnPhoto()
                .accessibilityAddTraits(.isHeader)
                .padding(.horizontal, 4).padding(.top, 12)
            if let profile {
                VStack(alignment: .leading, spacing: 12) {
                    // The headline as a plain sentence (critique 2026-12-02): a filled direction disc beside it was the
                    // card's one remaining tile, and the rows under it already carry the direction in colour.
                    Text(FitnessProfileText.headline(profile)).font(.system(.headline)).foregroundStyle(ForgeColor.text)
                        .fixedSize(horizontal: false, vertical: true)
                    // The areas as compact tiles side by side (design round 2026-12-02, third pass): three short
                    // answers read at a glance, where three full-width rows made a list of them.
                    HStack(alignment: .top, spacing: 8) {
                        ForEach(profile.changes, id: \.dimension) { c in dimensionTile(c) }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    // The self tests belong to the profile they feed (critique 2026-12-01), not to a card of their own.
                    Divider().overlay(ForgeColor.separator)
                    ForgeSelfTestsSection()
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .forgeCard(radius: ForgeRadius.card, padding: 16)
            }
        }
        .task(id: "\(repo.refreshSeq)|\(history.workouts.count)") { await load() }
    }

    /// The dimension's symbol and the colour of its measure.
    static func look(_ d: FitnessProfile.Dimension) -> (symbol: String, tint: Color) {
        switch d {
        // The lanes' own colours, the same ones Training Load and the plans use (design check 2026-12-02).
        case .endurance: return ("heart.fill", TrainingLane.cardio.color)
        case .strength: return ("dumbbell.fill", TrainingLane.strength.color)
        case .movement: return ("figure.walk", ForgeColor.trainingAccent)
        case .body: return ("ruler", ForgeColor.secondary)
        }
    }

    private func dimensionTile(_ c: FitnessProfile.Change) -> some View {
        let look = Self.look(c.dimension)
        return VStack(alignment: .leading, spacing: 4) {
            Image(systemName: look.symbol)
                .font(.system(.subheadline, weight: .semibold))
                .foregroundStyle(look.tint)
                .frame(height: 20)
                .accessibilityHidden(true)
                .padding(.bottom, 4)
            // The short name in a tile: "Everyday movement" broke into two hyphenated lines at a third of the width.
            Text(c.dimension == .movement ? String(localized: "Movement") : FitnessProfileText.name(c.dimension))
                .font(.system(.subheadline, weight: .semibold))
                .foregroundStyle(ForgeColor.text).lineLimit(1).minimumScaleFactor(0.8)
            // Plain words in the direction's colour, no capsule or symbol (design round 2026-12-02). Endurance reads
            // measured VO₂max only. "Too few measurements" there read as a contradiction beside the heart-rate
            // evidence lower on the page, so it names what is missing.
            Text(c.dimension == .endurance && c.direction == .unknown
                 ? String(localized: "No VO₂max yet") : FitnessProfileText.shortDirection(c.direction))
                .font(.system(.footnote, weight: c.direction == .unknown ? .regular : .semibold))
                .foregroundStyle(c.direction == .better ? ForgeColor.trainingAccent
                                 : (c.direction == .worse ? ForgeColor.effort : ForgeColor.secondary))
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(12)
        .background(ForgeColor.fill.opacity(0.5), in: RoundedRectangle(cornerRadius: ForgeRadius.inner, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private func load() async {
        let today = Repository.localDayKey(Date())
        let vo2 = await repo.measuredVO2Series(days: 120)
        let steps = repo.days.compactMap { d in d.steps.map { (day: d.day, value: Double($0)) } }
        let ids = Set(history.workouts.flatMap { $0.exercises.compactMap(\.templateId) })
        let offset = TimeZone.current.secondsFromGMT()
        let lifts = ids.map { StrengthSession.exerciseHistory(templateId: $0, workouts: history.workouts,
                                                              templates: history.templates, tzOffsetSeconds: offset) }
        profile = FitnessProfile.profile([FitnessProfile.endurance(vo2, today: today),
                                          FitnessProfile.strength(lifts, today: today),
                                          FitnessProfile.movement(steps, today: today)])
    }
}

extension LadderPlan.Kind: @retroactive Identifiable {
    public var id: String { rawValue }
}
#endif

/// "What works for you" (Paket 5, Q50 to Q52): one row per pair with its symbol, where it stands as a capsule and,
/// once there is a finding, a scale from worse to better with the difference and its range; before that a line
/// counting towards the first impression. The findings come from `WhatWorksFeed`, the words from `WhatWorksText`,
/// both shared with Android.
struct ForgeWhatWorksCard: View {
    let history: ResolvedStrengthHistory
    @EnvironmentObject private var repo: Repository
    @State private var findings: [WhatWorks.Finding] = []
    @State private var explaining = false
    @State private var expanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if !findings.isEmpty {
                HStack(alignment: .firstTextBaseline) {
                    Text(WhatWorksText.title).font(ForgeFont.section).proCaps().foregroundStyle(ForgeColor.text).legibleOnPhoto()
                        .accessibilityAddTraits(.isHeader)
                    Spacer()
                    Button { explaining.toggle() } label: {
                        Image(systemName: "info.circle").font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(ForgeColor.secondary).frame(width: 44, height: 44)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text("About this"))
                    .popover(isPresented: $explaining) {
                        Text(WhatWorksText.intro).font(ForgeFont.body).padding(16).frame(maxWidth: 320)
                            .fixedSize(horizontal: false, vertical: true).presentationCompactAdaptation(.popover)
                    }
                }
                .padding(.leading, 4).padding(.top, 4)
                VStack(alignment: .leading, spacing: 0) {
                    // Compact until opened (critique 2026-12-01): the first ones, which `displayOrder` puts as the
                    // comparisons with an answer, then the rest on request.
                    let shown = expanded ? findings : Array(findings.prefix(WhatWorksText.compactCount))
                    ForEach(Array(shown.enumerated()), id: \.element.id) { index, f in
                        if let id = WhatWorksFeed.PairId(rawValue: f.id) {
                            if index > 0 { Divider().overlay(ForgeColor.separator).padding(.leading, 48) }
                            row(id, f).padding(.vertical, 12)
                        }
                    }
                    if findings.count > WhatWorksText.compactCount {
                        Button {
                            withAnimation(.snappy) { expanded.toggle() }
                        } label: {
                            Label(expanded ? WhatWorksText.showFewer : WhatWorksText.showAll(findings.count),
                                  systemImage: expanded ? "chevron.up" : "chevron.down")
                                .font(.system(.subheadline, weight: .semibold))
                                .frame(maxWidth: .infinity, minHeight: 44)
                        }
                        .buttonStyle(.plain).foregroundStyle(ForgeColor.trainingAccent)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .forgeCard(radius: ForgeRadius.card, padding: 16)
            }
        }
        .task(id: "\(repo.refreshSeq)|\(history.workouts.count)") { await load() }
    }

    /// The pair's symbol and the colour of the measure it is about (Charge, training, sleep).
    static func look(_ id: WhatWorksFeed.PairId) -> (symbol: String, tint: Color) {
        switch id {
        case .alcoholRecovery: return ("wineglass.fill", ForgeColor.charge)
        case .sleepDebtStrength: return ("bed.double.fill", ForgeColor.trainingAccent)
        case .sleepEffort: return ("moon.zzz.fill", ForgeColor.trainingAccent)
        case .caffeineStrength: return ("cup.and.saucer.fill", ForgeColor.trainingAccent)
        case .lateTrainingSleep: return ("moon.stars.fill", ForgeColor.rest)
        case .sleepHeartCost: return ("heart.fill", ForgeColor.effort)
        case .carbsLongSession: return ("fork.knife", ForgeColor.carbs)
        }
    }

    private func row(_ id: WhatWorksFeed.PairId, _ f: WhatWorks.Finding) -> some View {
        let look = Self.look(id)
        return HStack(alignment: .top, spacing: 12) {
            ForgeSymbolTile(symbol: look.symbol, tint: look.tint, size: 36)
            VStack(alignment: .leading, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(WhatWorksText.factor(id)).font(.system(.subheadline, weight: .semibold))
                        .foregroundStyle(ForgeColor.text)
                    Label(WhatWorksText.outcome(id), systemImage: "arrow.turn.down.right")
                        .labelStyle(OutcomeLabel())
                }
                stageCapsule(f.stage, tint: look.tint)
                if f.stage == .notEnough {
                    CountLine(done: min(f.sessionsWith, f.sessionsWithout), of: WhatWorks.minimumPerSide, tint: look.tint)
                } else if let d = f.difference, let lo = f.low, let hi = f.high {
                    EffectScale(difference: d, low: lo, high: hi, tint: f.stage == .clear ? look.tint : ForgeColor.secondary)
                }
                Text(WhatWorksText.detail(f)).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func stageCapsule(_ stage: WhatWorks.Stage, tint: Color) -> some View {
        let clear = stage == .clear
        // Plain words, the clear stage in the measure's colour (design round 2026-12-02): no capsule, no symbol.
        return Text(WhatWorksText.stage(stage))
            .font(.system(.caption, weight: .semibold))
            .lineLimit(1)
            .foregroundStyle(clear ? tint : ForgeColor.secondary)
    }

    private struct OutcomeLabel: LabelStyle {
        func makeBody(configuration: Configuration) -> some View {
            HStack(spacing: 4) {
                configuration.icon.font(.system(size: 11, weight: .semibold)).accessibilityHidden(true)
                configuration.title.font(ForgeFont.caption)
            }
            .foregroundStyle(ForgeColor.secondary)
        }
    }

    /// Counting towards the first impression: the smaller side against the eight each side needs.
    private struct CountLine: View {
        let done: Int, of: Int, tint: Color
        var body: some View {
            HStack(spacing: 4) {
                ForEach(0..<of, id: \.self) { i in
                    Capsule().fill(i < done ? AnyShapeStyle(tint) : AnyShapeStyle(ForgeColor.fill)).frame(height: 6)
                }
            }
            .accessibilityHidden(true)
        }
    }

    /// A scale from worse to better: the zero line in the middle, the range as a band, the difference as a dot.
    private struct EffectScale: View {
        let difference: Double, low: Double, high: Double, tint: Color
        var body: some View {
            VStack(spacing: 4) {
                GeometryReader { geo in
                    let span = max(abs(low), abs(high), abs(difference), 0.5) * 1.15
                    let w = geo.size.width
                    let x: (Double) -> CGFloat = { CGFloat(($0 / span + 1) / 2) * w }
                    ZStack(alignment: .leading) {
                        Capsule().fill(ForgeColor.fill).frame(height: 6)
                        Capsule().fill(tint.opacity(0.35))
                            .frame(width: max(x(high) - x(low), 6), height: 6).offset(x: x(low))
                        Rectangle().fill(ForgeColor.secondary).frame(width: 2, height: 14).offset(x: w / 2 - 1)
                        Circle().fill(tint).overlay(Circle().stroke(ForgeColor.card, lineWidth: 2))
                            .frame(width: 14, height: 14).offset(x: x(difference) - 7)
                    }
                    .frame(height: 14)
                }
                .frame(height: 14)
                HStack {
                    Text(WhatWorksText.worseEnd)
                    Spacer()
                    Text(WhatWorksText.betterEnd)
                }
                .font(.system(.caption2, weight: .medium)).foregroundStyle(ForgeColor.tertiary)
            }
            .accessibilityHidden(true)
        }
    }

    private func load() async {
        let today = Repository.localDayKey(Date())
        let days = repo.days.map { WhatWorksFeed.Day(day: $0.day, recovery: $0.recovery, sleepMinutes: $0.totalSleepMin) }
        let journal = await repo.journalEntries(days: 365).filter(\.answeredYes)
            .map { (day: $0.day, question: $0.question, notes: $0.notes) }
        let ids = Set(history.workouts.flatMap { $0.exercises.compactMap(\.templateId) })
        let offset = TimeZone.current.secondsFromGMT()
        let lifts = ids.map { StrengthSession.exerciseHistory(templateId: $0, workouts: history.workouts,
                                                              templates: history.templates, tzOffsetSeconds: offset) }
        let cardio = CardioSession.sessions(await repo.workoutRows(days: 365), tzOffsetSeconds: offset)
        var carbs: [WhatWorksFeed.CarbIntake] = []
        if let store = await repo.storeHandle() {
            let from = WeeklyDigestEngine.addDays(today, -365)
            carbs = FoodCarbIntake.intakes((try? await store.foodLogEntries(from: from, to: today)) ?? [])
        }
        findings = WhatWorksFeed.displayOrder(WhatWorksFeed.findings(days: days, journal: journal, lifts: lifts,
                                                                      cardio: cardio, carbs: carbs,
                                                                      tzOffsetSeconds: offset, today: today))
    }
}

/// "Enough this week" in the Forge look (Q6, Q20, Q33): the week's active minutes as a bar towards the target and
/// its strength days as one dot per day, each with its symbol; the counting rule sits behind the info button.
/// The macOS screen keeps `TrainingEnoughCard`; both read the same `EnoughWeek` and the same words.
private struct EnoughSurface: ViewModifier {
    let embedded: Bool
    @ViewBuilder func body(content: Content) -> some View {
        if embedded { content } else { content.forgeCard(radius: ForgeRadius.card, padding: 16) }
    }
}

struct ForgeEnoughWeekCard: View {
    let guidance: TrainingGuidanceReader.Snapshot
    /// Inside another card (the Training tab's week): no surface of its own.
    var embedded = false
    @State private var editing = false

    var body: some View {
        if let week = guidance.thisWeek {
            Button { editing = true } label: {
                VStack(alignment: .leading, spacing: 16) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(TrainingGuidanceText.enoughTitle).font(.system(.headline)).foregroundStyle(ForgeColor.text)
                        Spacer(minLength: 8)
                        // Where the target comes from, in a word, so it never reads as fixed (owner 2026-12-02).
                        Text(week.target.fromOwnGoal ? TrainingGuidanceText.ownGoalShort : TrainingGuidanceText.recommendedShort)
                            .font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                        Image(systemName: "chevron.right").font(.system(.footnote, weight: .semibold))
                            .foregroundStyle(ForgeColor.tertiary).accessibilityHidden(true)
                    }
                    HStack(alignment: .top, spacing: 16) {
                        measure(symbol: "figure.run", tint: ForgeColor.trainingAccent,
                                value: week.equivalentMinutes, target: week.target.minutesLow, unit: String(localized: "min"),
                                label: TrainingGuidanceText.activeMinutesLabel,
                                spoken: TrainingGuidanceText.minutesLine(week)) {
                            bar(Double(week.equivalentMinutes) / Double(max(1, week.target.minutesLow)), tint: ForgeColor.trainingAccent)
                        }
                        measure(symbol: "dumbbell.fill", tint: TrainingLane.strength.color,
                                value: week.strengthDays, target: week.target.strengthDaysLow, unit: nil,
                                label: TrainingGuidanceText.strengthDaysLabel,
                                spoken: TrainingGuidanceText.strengthLine(week)) {
                            dots(week.strengthDays, of: max(1, week.target.strengthDaysLow), tint: TrainingLane.strength.color)
                        }
                    }
                    // Carried weeks and the balance hint are said in Momentum (`MomentumBuilder.trainingRows`).
                    let notes = [TrainingGuidanceText.everydayLine(week), TrainingGuidanceText.ratedLine(week)].compactMap { $0 }
                    if !notes.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            ForEach(notes, id: \.self) { Text($0).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary) }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .modifier(EnoughSurface(embedded: embedded))
                .contentShape(Rectangle())
            }
            .buttonStyle(LiquidPressStyle())
            .accessibilityHint(Text(TrainingGuidanceText.weeklyGoalTitle))
            .sheet(isPresented: $editing) {
                TrainingWeeklyGoalSheet(target: week.target, focus: guidance.cardioFocus.focus)
                    .presentationDetents([.medium, .large])
            }
        }
    }

    private func measure<Meter: View>(symbol: String, tint: Color, value: Int, target: Int, unit: String?,
                                      label: String, spoken: String, @ViewBuilder meter: () -> Meter) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                ForgeSymbolTile(symbol: symbol, tint: tint, size: 28)
                Text(label).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary).lineLimit(1)
            }
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(verbatim: "\(value)").font(.system(.title2, design: .rounded, weight: .semibold))
                    .foregroundStyle(ForgeColor.text).contentTransition(.numericText())
                Text(verbatim: "/ \(target)" + (unit.map { " " + $0 } ?? ""))
                    .font(.system(.subheadline, design: .rounded)).foregroundStyle(ForgeColor.secondary)
            }
            meter()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(spoken))
    }

    private func bar(_ fraction: Double, tint: Color) -> some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(ForgeColor.fill)
                Capsule().fill(tint).frame(width: max(fraction > 0 ? 6 : 0, geo.size.width * min(1, fraction)))
            }
        }
        .frame(height: 6)
    }

    private func dots(_ done: Int, of target: Int, tint: Color) -> some View {
        HStack(spacing: 4) {
            ForEach(0..<target, id: \.self) { i in
                Capsule().fill(i < done ? AnyShapeStyle(tint) : AnyShapeStyle(ForgeColor.fill)).frame(height: 6)
            }
        }
    }
}

/// The self tests of "Your fitness" (Q30, Q74): a six-minute walk run in the logger, a chair stand and push-ups
/// counted by the wearer with a stepper, each compared only with the wearer's own last time (`SelfTests`,
/// `SelfTestText`, the same rows the Android core sends).
struct ForgeSelfTestsSection: View {
    @EnvironmentObject private var model: AppModel
    @State private var results = SelfTests.stored()
    @State private var counting: SelfTests.Kind?
    @State private var count = 10

    private var age: Int? { let a = Int(ProfileStore.persistedAnalyticsProfile.age); return a > 0 ? a : nil }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(SelfTestText.title).font(.system(.subheadline, weight: .semibold)).foregroundStyle(ForgeColor.secondary)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                // The how-often note behind the info symbol (design round 2026-12-02).
                ExplainerInfoButton(title: SelfTestText.title, text: SelfTestText.note) { EmptyView() }
                    .padding(.vertical, -10)
            }
            .padding(.bottom, 4)
            ForEach(Array(SelfTests.Kind.allCases.enumerated()), id: \.element) { index, kind in
                if index > 0 { Divider().overlay(ForgeColor.separator).padding(.leading, 38) }
                row(kind).padding(.vertical, 10)
            }
            if model.activeWorkout != nil {
                Text(SelfTestText.finishWorkoutFirst).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .onAppear { results = SelfTests.stored() }
        .sheet(item: $counting) { kind in countSheet(kind) }
    }

    private func symbol(_ k: SelfTests.Kind) -> String {
        switch k { case .sixMinuteWalk: return "figure.walk"; case .chairStand: return "chair.fill"; case .pushUps: return "figure.strengthtraining.functional" }
    }

    private func row(_ kind: SelfTests.Kind) -> some View {
        let last = SelfTests.latest(kind, in: results)
        // The whole row opens the test, with the action named at its end in quiet text (design round 2026-12-02):
        // three filled buttons stacked under each other outweighed the profile above them.
        let blocked = kind == .sixMinuteWalk && model.activeWorkout != nil
        return Button {
            if kind == .sixMinuteWalk { model.startFitnessTest(.sixMinuteWalk) } else { count = Int(last?.result.value ?? 10); counting = kind }
        } label: {
            HStack(spacing: 12) {
                ForgeSymbolTile(symbol: symbol(kind), tint: ForgeColor.trainingAccent, size: 32)
                VStack(alignment: .leading, spacing: 2) {
                    Text(SelfTestText.name(kind, age: age)).font(.system(.subheadline, weight: .semibold)).foregroundStyle(ForgeColor.text)
                        .multilineTextAlignment(.leading)
                    Text([last.map { SelfTestText.value(kind, $0.result.value) }, last.map { SelfTestText.direction($0.direction) }
                          ?? SelfTestText.notYet].compactMap { $0 }.joined(separator: " · "))
                        .font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                }
                Spacer(minLength: 8)
                Text(kind == .sixMinuteWalk ? SelfTestText.start : SelfTestText.enter)
                    .font(.system(.subheadline)).foregroundStyle(ForgeColor.secondary).lineLimit(1).fixedSize()
                Image(systemName: "chevron.right").font(.system(.caption, weight: .semibold))
                    .foregroundStyle(ForgeColor.tertiary).accessibilityHidden(true)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(blocked)
        .opacity(blocked ? 0.5 : 1)
        .accessibilityElement(children: .combine)
    }

    private func countSheet(_ kind: SelfTests.Kind) -> some View {
        NavigationStack {
            Form {
                Section { Text(SelfTestText.how(kind, age: age)) }
                Section { Stepper(value: $count, in: 0...200) { Text(verbatim: "\(count)").font(.title2.monospacedDigit()) } }
                Section { Text(SelfTestText.warning).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary) }
            }
            .navigationTitle(SelfTestText.name(kind, age: age))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { counting = nil } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(SelfTestText.save) {
                        SelfTests.record(.init(kind: kind, day: Repository.localDayKey(Date()), value: Double(count)))
                        results = SelfTests.stored(); counting = nil
                    }.disabled(count <= 0)
                }
            }
        }
    }
}

extension SelfTests.Kind: Identifiable { public var id: String { rawValue } }

/// One opening of the Studio builder, from scratch or from a proven system.
struct StudioBuildRequest: Identifiable {
    let id = UUID()
    let system: StudioSystem?
    var quick = false
}
