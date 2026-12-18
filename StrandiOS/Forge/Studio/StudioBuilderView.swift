#if os(iOS)
import SwiftUI
import StrandDesign
import StrandTraining
import StrandCore

// "Build it yourself" (ui-brief.md §2): five cards, one question each, a progress line on top. Goals in order, the
// week, place and body, then the three strategies side by side with the forecast of the chosen one, and last the
// first week as it will stand with what the engine adjusted. Start takes the plan up; Save keeps it as a draft.
// Nothing is solved before the strategy card, so the earlier cards stay instant.
//
// Analysis migration required: no.

struct StudioBuilderView: View {
    @ObservedObject var studio: StudioController
    let limits: PlanLimits
    /// A proven system to start from: its goals, week and model fill the cards, and the path opens on the week.
    var system: StudioSystem? = nil
    var onFinished: () -> Void = {}
    /// The quick path (round-2 plan B.4.3): goals, time and place on one card, then the plan straight away. "Adjust"
    /// opens the full path at the week with everything filled in; nothing becomes less adjustable.
    var quick = false
    /// "Plan it in the Studio" from an AgeLess lever without a plan (round-2 plan C.P2.3, S48): the goal card opens
    /// with a health goal and the AgeLess reason picked, all of it changeable.
    var fromAgeLess = false
    @EnvironmentObject private var repo: Repository
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The builder's state and rules, shared with Android (`StudioBuilderState`, StudioBuilderLogic.swift): the card,
    /// the goals, the reasons, the week, the setup, the chosen way and the checked plan.
    @State private var b = StudioBuilderState()
    @State private var editing: StudioGoal?
    @State private var editingFixed = false
    @State private var saving = false

    private var card: StudioBuilderCard { b.card }
    private var goals: StudioGoalStack { b.goals }
    private var setup: StudioSetup { b.setup }
    private var availability: StudioAvailability { b.availability }
    private var chosen: StudioStrategy.Kind { b.chosen }
    private var comparing: Bool { b.comparing }
    private var checked: StudioBuilderReview? { b.checked }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ProgressView(value: Double(card.rawValue + 1), total: Double(StudioBuilderCard.allCases.count))
                    .tint(ForgeColor.trainingAccent)
                    .padding(.horizontal, 16).padding(.top, 4)
                    .accessibilityLabel(Text(String(localized: "Step \(card.rawValue + 1) of \(StudioBuilderCard.allCases.count)")))
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        if b.showsTitle {
                            Text(b.title).font(.system(.title, design: .rounded, weight: .bold))
                                .foregroundStyle(ForgeColor.text)
                                .fixedSize(horizontal: false, vertical: true)
                                .accessibilityAddTraits(.isHeader)
                        }
                        content
                    }
                    .padding(16)
                }
                // Each card starts at its top: one scroll view per card, not one carried across them.
                .id(card)
                .transition(reduceMotion ? .opacity : .asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity),
                                                                  removal: .opacity))
                footer
            }
            .background(ForgeColor.canvas.ignoresSafeArea())
            .navigationBarTitleDisplayMode(.inline)
            // Training's one control colour, as on the Training page; the kinds keep theirs for data.
            .tint(ForgeColor.trainingAccent)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "Cancel")) { dismiss() }.tint(ForgeColor.trainingAccent)
                }
                if card == .review {
                    ToolbarItem(placement: .primaryAction) {
                        Button(String(localized: "Save draft")) { Task { await finish(activate: false) } }
                            .tint(ForgeColor.trainingAccent)
                            .disabled(saving)
                    }
                }
            }
            .sheet(item: $editing) { goal in
                StudioGoalDetailSheet(goal: goal, exercises: studio.exercises,
                                      played: b.playedDays(goal.id),
                                      playedMinutes: b.playedMinutes(goal.id),
                                      matches: availability.matchDays(goal.id)) { saved, days, minutes, matches in
                    b.saveGoal(saved, days: days, minutes: minutes, matches: matches)
                }
            }
            .sheet(isPresented: $editingFixed) {
                StudioFixedSessionsSheet(availability: $b.availability)
            }
            // A sport goal taken off the stack takes its played days with it.
            .onChange(of: goals.goals.map(\.id)) { _, _ in
                b.dropPlayedDaysOfRemovedGoals()
            }
            .onAppear {
                b.system = system
                b.quick = quick
                b.fromAgeLess = fromAgeLess
                b.weekStart = .stored()
                b.open(experience: studio.profile.experience,
                       motivationTags: Set(CoachGoalStore.shared.goals.flatMap(\.motivationTags)), today: studio.today)
            }
            .task {
                b.hasEatingPlan = DietPlan.decode(UserDefaults.standard.string(forKey: DietPlan.storageKey)) != nil
                b.hasWeight = await repo.latestWeightKg() != nil
            }
            .onChange(of: chosen) { _, kind in
                if let plan = studio.candidates.first(where: { $0.strategy == kind })?.plan { studio.simulate(plan) }
            }
        }
        .tint(ForgeColor.trainingAccent)
    }

    @ViewBuilder private var content: some View {
        switch card {
        case .goals:
            Text(String(localized: "Pick what matters, then drag to put the most important first. The first goal leads; the others are kept going."))
                .font(ForgeFont.body).foregroundStyle(ForgeColor.secondary)
            StudioGoalStackView(stack: $b.goals, onDetails: { editing = $0 })
            strengthOffer
            balanceOffer
            if isQuick { quickTime }
        case .why:
            StudioMotiveCard(motives: $b.motives, ownWhy: $b.ownWhy)
        case .week:
            StudioWeekCard(availability: $b.availability, onAddFixed: { editingFixed = true })
        case .body:
            bodyCard
        case .strategy:
            strategyCard
        case .review:
            reviewCard
        }
    }

    // MARK: Place and body

    /// A running goal with no recorded runs to start from: the plan asks where the wearer stands instead of starting
    /// every runner at the twenty-minute floor. Recorded runs always win (`StudioSetup.effectiveProfile`).
    private var needsRunningStart: Bool { b.needsRunningStart(profile: studio.profile) }

    private var runningStart: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(String(localized: "Your running now")).font(ForgeFont.section).proCaps()
            Text(String(localized: "There are no runs of yours here yet. Say where you stand and the plan starts there; recorded runs take over as soon as there are some."))
                .font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 4).padding(.bottom, 8)
            HStack {
                Text(String(localized: "Longest recent run"))
                Spacer()
                Picker(String(localized: "Longest recent run"), selection: $b.setup.statedLongestRunMinutes) {
                    Text(String(localized: "Not sure")).tag(Int?.none)
                    ForEach(StudioBuilderState.longestRunOptions, id: \.self) { m in
                        Text(String(localized: "\(m) min")).tag(Int?.some(m))
                    }
                }
                .pickerStyle(.menu)
                .tint(ForgeColor.trainingAccent)
            }
            .padding(.vertical, 4)
            Divider()
            HStack {
                Text(String(localized: "Running in a usual week"))
                Spacer()
                Picker(String(localized: "Running in a usual week"), selection: $b.setup.statedWeeklyRunMinutes) {
                    Text(String(localized: "None yet")).tag(Int?.none)
                    ForEach(StudioBuilderState.weeklyRunOptions, id: \.self) { m in
                        Text(StudioWeekCardLogic.hoursAndMinutes(m))
                            .tag(Int?.some(m))
                    }
                }
                .pickerStyle(.menu)
                .tint(ForgeColor.trainingAccent)
            }
            .padding(.vertical, 4)
        }
        .forgeCard()
    }

    /// A cycling goal: the wearer may state a critical power or FTP, so rides carry watts (round-2 plan E slice 1).
    private var ridesInPlan: Bool { b.ridesInPlan }

    private var cyclingPower: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(String(localized: "Cycling power")).font(ForgeFont.section).proCaps()
            Text(String(localized: "The power you can hold for a long time, about an hour. With it, rides show watts; without it, they show effort."))
                .font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 4).padding(.bottom, 8)
            HStack {
                Text(String(localized: "Your power (CP or FTP)"))
                Spacer()
                Picker(String(localized: "Your power (CP or FTP)"), selection: $b.setup.statedCriticalPowerW) {
                    Text(String(localized: "Not sure")).tag(Int?.none)
                    ForEach(StudioBuilderState.powerOptions, id: \.self) { w in
                        Text(String(localized: "\(w) W")).tag(Int?.some(w))
                    }
                }
                .pickerStyle(.menu)
                .tint(ForgeColor.trainingAccent)
            }
            .padding(.vertical, 4)
        }
        .forgeCard()
    }

    /// A swimming goal: the pool length and, optionally, a 400 m and 200 m test, which gives the critical swim speed
    /// and pace per 100 m (round-2 plan E slice 2).
    private var swimsInPlan: Bool { b.swimsInPlan }

    private var swimTest: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(String(localized: "Your swimming")).font(ForgeFont.section).proCaps()
            Text(String(localized: "Swim 400 m, rest, then 200 m, each as fast as you can hold evenly. With both times, swims show a pace per 100 m; without them, they show effort."))
                .font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 4).padding(.bottom, 8)
            HStack {
                Text(String(localized: "Pool length"))
                Spacer()
                Picker(String(localized: "Pool length"), selection: $b.setup.poolLengthM) {
                    Text(String(localized: "25 m")).tag(Int?.none)
                    Text(String(localized: "50 m")).tag(Int?.some(50))
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 160)
            }
            .padding(.vertical, 4)
            Divider()
            swimTime(String(localized: "400 m time"), selection: $b.setup.statedSwim400S, options: StudioBuilderState.swim400Options)
            Divider()
            swimTime(String(localized: "200 m time"), selection: $b.setup.statedSwim200S, options: StudioBuilderState.swim200Options)
        }
        .forgeCard()
    }

    private func swimTime(_ label: String, selection: Binding<Int?>, options: [Int]) -> some View {
        HStack {
            Text(label)
            Spacer()
            Picker(label, selection: selection) {
                Text(String(localized: "Not sure")).tag(Int?.none)
                ForEach(options, id: \.self) { s in
                    Text(Duration.seconds(s).formatted(.time(pattern: .minuteSecond))).tag(Int?.some(s))
                }
            }
            .pickerStyle(.menu)
            .tint(ForgeColor.trainingAccent)
        }
        .padding(.vertical, 4)
    }

    private var bodyCard: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 8) {
                Text(String(localized: "Where you train")).font(ForgeFont.section).proCaps().foregroundStyle(ForgeColor.text)
                    .accessibilityAddTraits(.isHeader)
                placeTiles
            }
            VStack(alignment: .leading, spacing: 8) {
                Text(String(localized: "Experience")).font(ForgeFont.section).proCaps().foregroundStyle(ForgeColor.text)
                    .accessibilityAddTraits(.isHeader)
                Picker(String(localized: "Experience"), selection: $b.setup.experience) {
                    Text(String(localized: "New")).tag(TrainingExperience.beginner)
                    Text(String(localized: "Some years")).tag(TrainingExperience.intermediate)
                    Text(String(localized: "Many years")).tag(TrainingExperience.advanced)
                }
                .pickerStyle(.segmented)
                if b.belowSystemExperience {
                    Text(String(localized: "This system is made for more experience. The plan starts where you are and grows from there."))
                        .font(ForgeFont.caption)
                        .foregroundStyle(ForgeColor.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            if needsRunningStart { runningStart }
            if ridesInPlan { cyclingPower }
            if swimsInPlan { swimTest }
            VStack(alignment: .leading, spacing: 0) {
                Text(String(localized: "Spare these")).font(ForgeFont.section).proCaps().foregroundStyle(ForgeColor.text)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.bottom, 8)
                ForEach(BodyCare.Part.allCases, id: \.self) { part in
                    Toggle(TrainingFlagshipText.part(part), isOn: spare(part))
                        .padding(.vertical, 6)
                }
            }
            .forgeCard()
            if b.trainsStrength {
                StudioStrengthPrefsCard(prefs: Binding(get: { b.strengthPrefs },
                                                       set: { b.setup.strength = $0 }),
                                        recommended: b.recommendedStrength, detailed: setup.detailed)
            }
            healthAndFood
            if !b.hasEatingPlan {
                StudioEatingCard(eating: $b.setup.eating, suggested: StudioSetup.suggestedEating(goals), hasWeight: b.hasWeight)
            }
            Toggle(isOn: $b.setup.detailed) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(String(localized: "Detailed sessions"))
                    Text(String(localized: "Paces, zones and reps in reserve instead of plain words."))
                        .font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                }
            }
            .forgeCard()
        }
    }

    @ScaledMetric(relativeTo: .title2) private var symbolHeight: CGFloat = 32

    /// Where the wearer trains as three large tiles, a picture and a word each; the chosen one is filled orange.
    private var placeTiles: some View {
        let places: [(PlanIntent.Place, String, String)] = [
            (.gym, "dumbbell.fill", String(localized: "Gym")),
            (.home, "house.fill", String(localized: "Home")),
            (.outside, "tree.fill", String(localized: "Outside")),
        ]
        return HStack(spacing: 8) {
            ForEach(places.indices, id: \.self) { index in
                let (place, symbol, name) = places[index]
                let chosen = setup.place == place
                Button {
                    b.setup.place = place
                } label: {
                    VStack(spacing: 8) {
                        Image(systemName: symbol)
                            .font(.system(.title2, weight: .semibold))
                            .foregroundStyle(chosen ? ForgeColor.onTrainingAccent : ForgeColor.trainingAccent)
                            // One height for the three pictures, so the words below them share a line.
                            .frame(height: symbolHeight)
                            .accessibilityHidden(true)
                        Text(name)
                            .font(.system(.subheadline, weight: .semibold))
                            .foregroundStyle(chosen ? ForgeColor.onTrainingAccent : ForgeColor.text)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                    .frame(maxWidth: .infinity, minHeight: 88)
                    .background(RoundedRectangle(cornerRadius: ForgeRadius.card, style: .continuous)
                        .fill(chosen ? ForgeColor.trainingAccent : ForgeColor.card))
                    .contentShape(RoundedRectangle(cornerRadius: ForgeRadius.card, style: .continuous))
                }
                .buttonStyle(StudioPressStyle())
                .accessibilityAddTraits(chosen ? [.isSelected] : [])
            }
        }
        .sensoryFeedback(.selection, trigger: setup.place)
    }

    /// What the plan already respects from the rest of the app: the health limits of the safety layer and, with a
    /// weight goal, what food does and training does not. Read only; the limits are changed where they are set.
    private var healthAndFood: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(String(localized: "Health and food")).font(ForgeFont.section).proCaps()
            ForgeGroup {
                healthLine(symbol: "heart.text.square.fill", tint: ForgeColor.charge,
                           text: StudioBuilderState.healthText(limits))
                if let food = b.foodLine {
                    ForgeRowDivider(inset: 56)
                    healthLine(symbol: "fork.knife", tint: ForgeColor.food, text: food)
                }
            }
        }
    }

    /// The one offer of strength work when no goal asks for it (S23): a plain question, two answers, no default, so
    /// strength is neither planned nor left out without the wearer's word.
    @ViewBuilder private var strengthOffer: some View {
        if b.offersStrength {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top, spacing: 12) {
                    ForgeSymbolTile(symbol: "dumbbell.fill", tint: StudioKind.tint(.strength).color, size: 28)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(String(localized: "Two short strength sessions as well?"))
                            .font(.system(.callout, weight: .semibold))
                            .foregroundStyle(ForgeColor.text)
                        Text(String(localized: "Twice a week keeps muscles and bones strong and helps your endurance too. Without it, the plan stays endurance only."))
                            .font(ForgeFont.caption)
                            .foregroundStyle(ForgeColor.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) { offerAnswers }
                    VStack(spacing: 8) { offerAnswers }
                }
            }
            .forgeCard()
            .transition(.opacity)
        }
    }

    /// The one offer of balance work from 65 (round-2 plan E slice 6, the S23 pattern): asked once, two answers, no
    /// default. The WHO line is the only claim it makes.
    @ViewBuilder private var balanceOffer: some View {
        if b.offersBalance(age: studio.age) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top, spacing: 12) {
                    ForgeSymbolTile(symbol: "figure.stand", tint: StudioKind.tint(.mobility).color, size: 28)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(String(localized: "Add balance work?"))
                            .font(.system(.callout, weight: .semibold))
                            .foregroundStyle(ForgeColor.text)
                        Text(String(localized: "Three short sessions a week, 15 to 20 minutes, at home."))
                            .font(ForgeFont.caption)
                            .foregroundStyle(ForgeColor.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(String(localized: "Recommended by the WHO for people over 65."))
                            .font(ForgeFont.caption)
                            .foregroundStyle(ForgeColor.tertiary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) { balanceAnswers }
                    VStack(spacing: 8) { balanceAnswers }
                }
            }
            .forgeCard()
            .transition(.opacity)
        }
    }

    @ViewBuilder private var balanceAnswers: some View {
        balanceAnswer(String(localized: "Yes, add balance"), value: true)
        balanceAnswer(String(localized: "Not now"), value: false)
    }

    private func balanceAnswer(_ title: String, value: Bool) -> some View {
        let picked = setup.addsBalance == value
        return Button { b.setup.addsBalance = value } label: {
            Text(title)
                .font(.system(.callout, weight: .semibold))
                .frame(maxWidth: .infinity, minHeight: 44)
                .foregroundStyle(picked ? ForgeColor.onTrainingAccent : ForgeColor.text)
                .background(Capsule().fill(picked ? ForgeColor.trainingAccent : ForgeColor.fill))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(picked ? .isSelected : [])
        .sensoryFeedback(.selection, trigger: picked)
    }

    @ViewBuilder private var offerAnswers: some View {
        offerAnswer(String(localized: "Yes, add them"), value: true)
        offerAnswer(String(localized: "No, endurance only"), value: false)
    }

    private func offerAnswer(_ title: String, value: Bool) -> some View {
        let picked = setup.addsStrength == value
        return Button { b.setup.addsStrength = value } label: {
            Text(title)
                .font(.system(.callout, weight: .semibold))
                .frame(maxWidth: .infinity, minHeight: 44)
                .foregroundStyle(picked ? ForgeColor.onTrainingAccent : ForgeColor.text)
                .background(Capsule().fill(picked ? ForgeColor.trainingAccent : ForgeColor.fill))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(picked ? .isSelected : [])
        .sensoryFeedback(.selection, trigger: picked)
    }

    private func healthLine(symbol: String, tint: Color, text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            ForgeSymbolTile(symbol: symbol, tint: tint, size: 28)
            Text(text).font(ForgeFont.body).foregroundStyle(ForgeColor.text)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(16)
        .accessibilityElement(children: .combine)
    }

    private func spare(_ part: BodyCare.Part) -> Binding<Bool> {
        Binding { setup.spare.contains(part) } set: { on in b.spare(part, on) }
    }

    // MARK: Strategies

    @ViewBuilder private var strategyCard: some View {
        if studio.solving {
            VStack(spacing: 12) {
                ProgressView()
                Text(String(localized: "Weighing your goals against your week…"))
                    .font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
            }
            .frame(maxWidth: .infinity, minHeight: 240)
        } else if studio.candidates.isEmpty {
            Text(limits.stop
                 ? String(localized: "Your health settings ask to hold off training for now, so no plan is built.")
                 : String(localized: "No plan fits yet. Add a goal or a day."))
                .font(ForgeFont.body).foregroundStyle(ForgeColor.secondary)
        } else {
            if let candidate = b.candidate(studio.candidates) {
                StudioStrategyHero(goals: goals.goals, candidate: candidate,
                                   recommended: b.isRecommended(studio.candidates))
            }
            if studio.candidates.count > 1 {
                Button {
                    withAnimation(reduceMotion ? nil : .snappy) { b.comparing.toggle() }
                } label: {
                    HStack(spacing: 8) {
                        Text(String(localized: "Compare three ways"))
                            .font(.system(.subheadline, weight: .semibold))
                        Spacer()
                        Image(systemName: "chevron.down")
                            .font(.system(.footnote, weight: .semibold))
                            .rotationEffect(.degrees(comparing ? 180 : 0))
                    }
                    .foregroundStyle(ForgeColor.text)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(comparing ? .isSelected : [])
            }
            if comparing {
                StudioStrategyGrid(goals: goals.goals, candidates: studio.candidates,
                                   chosen: Binding(get: { chosen }, set: { b.pick($0) }),
                                   ageLess: Dictionary(studio.candidates.compactMap { c in
                                       studio.ageLess(c.plan).map { (c.strategy, $0) } }, uniquingKeysWith: { a, _ in a }))
                if studio.ageLessStart != nil {
                    Text(StudioAgeLessText.footnote)
                        .font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            if let candidate = b.candidate(studio.candidates) {
                ForEach(candidate.conflicts, id: \.self) { conflict in
                    Label(StudioConflictText.sentence(conflict, goals: goals.goals), systemImage: "arrow.left.arrow.right")
                        .font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                }
                if let forecast = studio.forecast {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(String(localized: "How fresh you are likely to be")).font(ForgeFont.section).proCaps()
                        StudioForecastChart(forecast: forecast, eventDay: goals.anchorEvent(today: studio.today)?.dueDay)
                            .frame(height: 200)
                    }
                    .forgeCard()
                }
            }
        }
    }

    // MARK: Review

    private var isQuick: Bool { b.isQuick }

    /// The quick path's time and place (B.4.3).
    private var quickTime: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(String(localized: "How much time do you have?")).font(ForgeFont.section).proCaps().foregroundStyle(ForgeColor.text)
            Picker(String(localized: "days a week"), selection: $b.quickDays) {
                ForEach(StudioBuilderState.quickDayOptions, id: \.self) { Text(String(localized: "\($0) days")).tag($0) }
            }
            .pickerStyle(.segmented)
            Picker(String(localized: "minutes"), selection: $b.quickMinutes) {
                ForEach(StudioBuilderState.quickMinuteOptions, id: \.self) { Text(String(localized: "\($0) min")).tag($0) }
            }
            .pickerStyle(.segmented)
            Text(String(localized: "Where do you train?")).font(ForgeFont.section).proCaps().foregroundStyle(ForgeColor.text)
                .padding(.top, 8)
            Picker(String(localized: "Where do you train?"), selection: $b.quickPlace) {
                Text(String(localized: "Gym")).tag(PlanIntent.Place.gym)
                Text(String(localized: "Home")).tag(PlanIntent.Place.home)
                Text(String(localized: "Outside")).tag(PlanIntent.Place.outside)
            }
            .pickerStyle(.segmented)
        }
        .forgeCard()
    }

    @ViewBuilder private var reviewCard: some View {
        if let checked {
            let plan = checked.plan
            let start = plan.weekStart(0)
            // The reveal: the plan as it will stand on its own page, its photo, name and figures first.
            StudioPlanHero(plan: plan, currentWeek: nil, height: 300, topInset: 72, showsWeekTime: true)
                .clipShape(RoundedRectangle(cornerRadius: ForgeRadius.card, style: .continuous))
                .accessibilityAddTraits(.isHeader)
            if isQuick {
                Text(b.revealLine).font(.system(.title3, design: .rounded, weight: .semibold))
                    .foregroundStyle(ForgeColor.text)
                    .fixedSize(horizontal: false, vertical: true)
                StudioSeasonBand(weeks: StudioSeasonWeek.weeks(of: plan), currentWeek: nil, eventWeek: nil, selected: .constant(0))
                    .forgeCard()
                Button {
                    withAnimation(reduceMotion ? nil : .snappy) { b.adjust() }
                } label: {
                    Label(String(localized: "Adjust"), systemImage: "slider.horizontal.3")
                        .font(.system(.callout, weight: .semibold)).foregroundStyle(ForgeColor.trainingAccent)
                        .frame(minHeight: 44)
                }
                .buttonStyle(.plain)
            }
            Text(String(localized: "Your first week")).font(ForgeFont.section).proCaps().foregroundStyle(ForgeColor.text)
                .accessibilityAddTraits(.isHeader)
            StudioWeekBoard(days: (0..<7).map { offset in
                                let day = StudioDay.add(start, offset)
                                return (day, plan.datedWeek(0).filter { $0.day == day }.map(\.session))
                            },
                            canMove: { _, _ in false },
                            exerciseName: studio.exerciseName,
                            today: studio.today)
            let repaired = b.adjusted
            if !repaired.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text(String(localized: "Adjusted for you")).font(ForgeFont.section).proCaps()
                    ForEach(Array(repaired.enumerated()), id: \.offset) { _, f in
                        Text(StudioFindingText.sentence(f, goals: goals.goals))
                            .font(ForgeFont.body).foregroundStyle(ForgeColor.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .forgeCard()
            }
            NavigationLink {
                StudioAuditView(plan: plan, audit: studio.audit(plan, limits: limits), experience: studio.profile.experience)
            } label: {
                Label(String(localized: "Check the whole plan"), systemImage: "checklist")
                    .font(.system(.callout, weight: .semibold))
            }
        }
    }

    // MARK: Footer

    private var footer: some View {
        HStack(spacing: 12) {
            if card != .goals {
                // Back is a quiet neutral capsule: one coloured button per step, the way forward.
                Button { go(-1) } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(.headline, weight: .bold))
                        .foregroundStyle(ForgeColor.text)
                        .frame(width: 50, height: 50)
                        .background(Circle().fill(ForgeColor.fill))
                        .contentShape(Circle())
                }
                .buttonStyle(StudioPressStyle())
                .accessibilityLabel(Text(String(localized: "Back")))
            }
            if card == .review {
                // While saving the buttons keep their colour and only stop taking taps: a faded bar reads as
                // broken, a spinner on the chosen button says the plan is being written.
                Button { Task { await finish(activate: true) } } label: {
                    ZStack {
                        Text(String(localized: "Start plan")).opacity(saving ? 0 : 1)
                        if saving { ProgressView().tint(ForgeColor.onTrainingAccent) }
                    }
                    .font(.system(.headline, design: .rounded, weight: .bold))
                    .foregroundStyle(ForgeColor.onTrainingAccent)
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .background(Capsule().fill(ForgeColor.trainingAccent))
                    .contentShape(Capsule())
                }
                .buttonStyle(StudioPressStyle())
                .allowsHitTesting(!saving)
            } else {
                // Drawn by hand: the system's disabled prominent button faded its word to almost nothing.
                Button { go(1) } label: {
                    Text(String(localized: "Next"))
                        .font(.system(.headline, design: .rounded, weight: .bold))
                        .foregroundStyle(canAdvance ? ForgeColor.onTrainingAccent : ForgeColor.secondary)
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .background(Capsule().fill(canAdvance ? ForgeColor.trainingAccent : ForgeColor.fill))
                        .contentShape(Capsule())
                }
                .buttonStyle(StudioPressStyle())
                .disabled(!canAdvance)
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 10)
        .background(.bar)
        .sensoryFeedback(.impact(weight: .light), trigger: card)
    }

    private var canAdvance: Bool { b.canAdvance(candidates: studio.candidates) }

    private func go(_ step: Int) {
        let work = withAnimation(reduceMotion ? nil : .snappy) { b.go(step, profile: studio.profile) }
        switch work {
        case .solve: Task { await solve() }
        case .review: review()
        case .solveAndReview: Task { await solve(); review() }
        case .none: break
        }
    }

    // MARK: Engine

    private var request: StudioRequest {
        b.request(profile: studio.profile, limits: limits, today: studio.today, age: studio.age,
                  preferred: studio.feedback.preferred,
                  equipmentProfiles: UserDefaults.standard.string(forKey: EquipmentProfiles.settingsKey),
                  painReports: UserDefaults.standard.string(forKey: ExerciseSwap.settingsKey))
    }

    private func solve() async {
        if availability.usesCalendar {
            b.calendarRead(await StudioCalendar.busy(from: b.startDay(today: studio.today),
                                                     days: StudioBuilderState.calendarDays))
        }
        await studio.solve(request)
        if let plan = b.solved(studio.candidates) { studio.simulate(plan) }
    }

    private func review() {
        b.review(studio.candidates) { studio.validated($0, limits: limits) }
    }

    private func finish(activate: Bool) async {
        guard let plan = b.finishedPlan else { return }
        saving = true
        defer { saving = false }
        if activate { await studio.activate(plan, repo: repo) } else { await studio.saveDraft(plan, repo: repo) }
        onFinished()
        dismiss()
    }
}
#endif
