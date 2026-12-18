#if os(iOS)
import SwiftUI
import StrandDesign
import StrandAnalytics
import StrandCore
import StrandTraining
import WhoopStore

/// The redesign's Training tab (2026-11): this week at a glance, starting a session, routines, recent
/// activities and the analysis screens. The full planner (schedule, library, imports, past sessions) is
/// still the shipped Training hub, one tap away under "Plan and library", so no feature is lost.
struct ForgeTrainingView: View {
    let onProfile: () -> Void
    let onStartWorkout: () -> Void
    @State private var addingWorkout = false
    @State private var settingsOpen = false
    /// The Training tab's several-file import: running while true, its summary once done.
    @State private var importing = false
    @State private var importSummary: ForgeWorkoutImport.Summary?
    @EnvironmentObject private var model: AppModel
    /// A recent workout opened for editing from its long press.
    @State private var editing: ForgeWorkoutEditor.Target?
    var onAsk: (String) -> Void = { _ in }
    @AppStorage(CoachFeaturePrefs.enabledKey) private var coachFeatureEnabled = false

    @EnvironmentObject private var repo: Repository
    @EnvironmentObject private var session: ActiveSessionController
    @StateObject private var hub = TrainingHubModel()
    @Environment(\.scrollToTopSignal) private var scrollToTopSignal
    @AppStorage("training.weekStartsOn") private var weekStartRaw = TrainingWeekStart.monday.rawValue
    @AppStorage(UnitPrefs.effortScaleKey) private var effortScaleRaw = EffortScale.hundred.rawValue
    @AppStorage(UnitPrefs.systemKey) private var unitSystemRaw = UnitSystem.metric.rawValue
    @AppStorage(UnitPrefs.distanceSystemKey) private var distanceSystemRaw = ""
    private var effortScale: EffortScale { UnitPrefs.resolveEffortScale(effortScaleRaw) }
    private var distanceSystem: UnitSystem {
        UnitPrefs.resolveDistance(system: UnitSystem(rawValue: unitSystemRaw) ?? .metric, override: distanceSystemRaw)
    }

    /// The Training tab's three pages (owner 2026-12-05): training itself (start, plans, body, week), then
    /// understanding it, then the sessions that happened. It always opens on "Workouts". The former "More" page
    /// is gone: the plan library and the body rows moved to Workouts, the interval timer into the start menu,
    /// Breathe to the "You" page and the plus menu.
    private enum Page: String, CaseIterable, Identifiable {
        case workouts, analysis, history
        var id: String { rawValue }
        var title: LocalizedStringKey {
            switch self {
            case .workouts: return "Workouts"
            case .analysis: return "Analysis"
            case .history: return "History"
            }
        }
    }
    @ObservedObject private var layoutStore = ForgePageLayoutStore.training
    @State private var page = Page.workouts
    /// Strength history for the body card's muscle map; nil until read.
    @State private var muscleHistory: ResolvedStrengthHistory?

    @State private var recent: [WorkoutRow] = []
    /// False until the first read: "nothing recorded" and "0 workouts" only once that is known, not while loading.
    @State private var recentLoaded = false

    private var weekStart: TrainingWeekStart { TrainingWeekStart(rawValue: weekStartRaw) ?? .monday }

    /// The days of the current training week, first day first.
    private var weekDays: [Date] {
        var cal = Calendar.current
        cal.firstWeekday = weekStart == .monday ? 2 : 1
        let today = cal.startOfDay(for: Date())
        let start = cal.dateInterval(of: .weekOfYear, for: today)?.start ?? today
        return (0..<7).compactMap { cal.date(byAdding: .day, value: $0, to: start) }
    }

    private var weekWorkouts: [WorkoutRow] {
        guard let first = weekDays.first else { return [] }
        return recent.filter { Date(timeIntervalSince1970: TimeInterval($0.startTs)) >= first }
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    ForgeLargeHeader(title: "Training", onProfile: onProfile) {
                        ForgeCoachButton(page: .training, day: Repository.logicalDayKey(Date()))
                        ForgeSearchButton()
                        // Sliders, not a second gear: the header's own gear opens the app settings (photo round
                        // 2026-12-08 showed two gears side by side).
                        Button { settingsOpen = true } label: {
                            Image(systemName: "slider.horizontal.3")
                                .font(.system(.body, weight: .semibold)).foregroundStyle(ForgeColor.text)
                                .frame(width: 36, height: 36).forgeGlassCapsule()
                                .frame(width: 44, height: 44).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(Text(TrainingFlagshipText.trainingSettings))
                    }.id("forge-training-top")
                    // The tab is for acting (design round 2026-12-02): start, today's advice, every plan, the week,
                    // routines and recent sessions. Understanding lives one tap away, on Training Load and on
                    // Fitness & progress.
                    Picker("Page", selection: $page) {
                        ForEach(Page.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal, 16)
                    // Room under the page switch, so the big start button does not sit on it (owner 2026-12-09).
                    .padding(.bottom, 14)
                    VStack(alignment: .leading, spacing: 14) {
                        switch page {
                        case .workouts:
                            // Start (with the plans and their library), the body's state, the week.
                            startHero
                            // The wearer's order and choice of sections (#96), arranged by holding one (package 9); the
                            // start button stays on top.
                            if layoutStore.arranging {
                                ForgeArrangeBoard(store: layoutStore, tint: ForgeColor.trainingAccent)
                            } else {
                                ForgeArrangeHint()
                                if !layoutStore.layout.isVisible("plans"), let guidance = repo.trainingGuidance {
                                    // The safety notes ride with the plans; they show even when the plans are hidden.
                                    TrainingSafetyNotes(constraints: guidance.safety)
                                }
                                ForEach(layoutStore.layout.visible, id: \.self) { section in
                                    workoutsSection(section).forgeArrangeHold(layoutStore)
                                }
                                ForgeArrangeFoot(store: layoutStore)
                            }
                        case .analysis:
                            analysis
                        case .history:
                            history
                        }
                    }
                    .padding(.horizontal, 16)
                }
                .padding(.top, 6)
                .padding(.bottom, 32)
            }
            .scrollIndicators(.hidden)
            .forgeDemoScrollAnchor()
            .onChange(of: scrollToTopSignal) { _, _ in
                withAnimation(.smooth) { proxy.scrollTo("forge-training-top", anchor: .top) }
            }
        }
        .background(ForgeBackground(tab: .training))
        .overlay { ForgeStatusBarScrim(tab: .training) }
        .refreshable { await ForgeConnectedRefresh.shared.pull(); await repo.refresh() }
        .overlay(alignment: .top) { ForgeRefreshStrips() }
        .task(id: "\(repo.refreshSeq)|\(weekStartRaw)") { await load() }
        .sheet(isPresented: $addingWorkout) { ForgeWorkoutEditor() }
        .alert(item: $importSummary) { summary in
            Alert(title: Text(summary.title), message: Text(summary.message), dismissButton: .default(Text("OK")))
        }
        .sheet(isPresented: $settingsOpen) { TrainingSettingsSheet() }
        .sheet(item: $editing) { ForgeWorkoutEditor(target: $0) }
        .onChange(of: session.hasLiveSession) { _, live in
            if !live { Task { await load(force: true) } }
        }
    }

    // MARK: Week

    private var weekHero: some View {
        let workouts = weekWorkouts
        let minutes = workouts.reduce(0.0) { $0 + ($1.durationS ?? Double(max($1.endTs - $1.startTs, 0))) / 60 }
        let cal = Calendar.current
        return VStack(alignment: .leading, spacing: 4) {
            // No "This week" line: the section heading above already says it (design check 2026-12-02).
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(workouts.isEmpty ? String(localized: "No workouts yet")
                                      : String(localized: "\(workouts.count) workouts"))
                    .font(.system(.title2, weight: .bold)).foregroundStyle(ForgeColor.text)
                if !workouts.isEmpty {
                    Text(Self.duration(minutes)).font(.system(.body, weight: .medium))
                        .foregroundStyle(ForgeColor.secondary)
                }
            }
            // How much of the plan's week is still open, counted on the days the plan names (openGym review
            // 2026-12-05): "2 workouts" says what happened, not whether the week is on track.
            let planned = weekDays.filter(isPlanned)
            if !planned.isEmpty {
                let open = planned.filter { day in
                    !workouts.contains { cal.isDate(Date(timeIntervalSince1970: TimeInterval($0.startTs)), inSameDayAs: day) }
                }.count
                Text(open == 0 ? String(localized: "Every planned session done")
                               : String(localized: "\(open) of \(planned.count) planned sessions left"))
                    .font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
            }
            HStack(spacing: 0) {
                ForEach(weekDays, id: \.self) { day in
                    let first = workouts.first { cal.isDate(Date(timeIntervalSince1970: TimeInterval($0.startTs)), inSameDayAs: day) }
                    let done = first != nil
                    let isToday = cal.isDateInToday(day)
                    let plannedOpen = !done && isPlanned(day)
                    VStack(spacing: 4) {
                        // A trained day shows that day's sport, as in the prototype; an open day stays light.
                        Circle()
                            .fill(done ? ForgeColor.trainingAccent.opacity(ForgeOpacity.band) : ForgeColor.fill)
                            .overlay(Circle().strokeBorder(isToday ? ForgeColor.trainingAccent : ForgeColor.hairline,
                                                           lineWidth: isToday ? 1.5 : 1))
                            // A day the plan names and nobody trained yet: a dashed ring in the tab's colour.
                            .overlay {
                                if plannedOpen, !isToday {
                                    Circle().strokeBorder(ForgeColor.trainingAccent.opacity(0.6),
                                                          style: StrokeStyle(lineWidth: 1.5, dash: [3, 3]))
                                }
                            }
                            .frame(width: 36, height: 36)
                            .overlay {
                                if let first {
                                    WorkoutTypeIcon(workoutType: first.sport, size: 14, weight: .semibold, color: ForgeColor.trainingAccent)
                                }
                            }
                        Text(day, format: .dateTime.weekday(.narrow).locale(AppLanguage.activeLocale))
                            .font(.system(.caption, weight: isToday ? .bold : .regular))
                            .foregroundStyle(isToday ? ForgeColor.text : ForgeColor.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(day.formatted(.dateTime.weekday(.wide).locale(AppLanguage.activeLocale))))
                    .accessibilityValue(Text(done ? String(localized: "Trained")
                                             : plannedOpen ? String(localized: "Planned") : String(localized: "No workout")))
                }
            }
            .padding(.top, 8)
        }
    }

    /// Whether the strength plan names a session on this day.
    private func isPlanned(_ day: Date) -> Bool {
        hub.loaded && !hub.routines(on: day).isEmpty
    }

    static func duration(_ minutes: Double) -> String {
        let total = Int(minutes.rounded())
        if total < 60 { return String(localized: "\(total) min") }
        return String(localized: "\(total / 60) h \(String(format: "%02d", total % 60)) min")
    }

    /// "Start training" as the tab's one big button (owner 2026-12-02): it opens the shared start sheet that picks
    /// the activity. Importing workout files and logging a past session sit under it, side by side.
    private var startHero: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button(action: onStartWorkout) {
                HStack(spacing: 12) {
                    Image(systemName: "play.fill").font(.system(size: 16, weight: .bold))
                        .frame(width: 36, height: 36)
                        .background(Circle().fill(ForgeColor.onTrainingAccent.opacity(0.18)))
                        .accessibilityHidden(true)
                    Text(TrainingFlagshipText.startTraining).font(.system(.title3, weight: .bold))
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.right").font(.system(.subheadline, weight: .bold))
                        .opacity(0.7).accessibilityHidden(true)
                }
                .foregroundStyle(ForgeColor.onTrainingAccent)
                .padding(.leading, 12).padding(.trailing, 20)
                .frame(maxWidth: .infinity, minHeight: 60)
                // A flat fill without a glow beneath it (design round 2026-12-02): the button is the tab's one
                // action and needs no halo to say so.
                .background(Capsule().fill(ForgeColor.trainingAccent))
                .contentShape(Capsule())
            }
            .buttonStyle(LiquidPressStyle())
            // Two buttons with one job each (owner 2026-12-12): workout files from a watch or another app, and a
            // session that already happened but was not recorded. Live readings moved to Health; intervals are
            // part of starting a workout.
            HStack(spacing: 10) {
                Button {
                    guard !importing else { return }
                    importing = true
                    Task {
                        importSummary = await ForgeWorkoutImport.run(repo: repo, model: model)
                        importing = false
                    }
                } label: {
                    chipLabel(importing ? "Importing…" : "Import", "square.and.arrow.down")
                }
                .disabled(importing)
                Button { addingWorkout = true } label: { chipLabel("Log past workout", "plus") }
            }
            .buttonStyle(.plain)
        }
    }

    /// The prototype's quick-start chip: a light glass capsule with a dark icon and title.
    private func chipLabel(_ title: LocalizedStringKey, _ image: String) -> some View {
        Label(title, systemImage: image)
            .font(.system(.subheadline, weight: .semibold))
            .foregroundStyle(ForgeColor.text)
            // Two lines rather than an ellipsis where a translation is long.
            .lineLimit(2).minimumScaleFactor(0.85)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 14).padding(.vertical, 6)
            .frame(maxWidth: .infinity, minHeight: 46)
            .background(Capsule().fill(ForgeColor.card.opacity(0.75)))
    }

    // MARK: The week

    /// "Your week" is one subject read together, so it is one card: the days, then the two measures of "enough",
    /// divided by a hairline and not by a second card (design round 2026-12-05). The week's single goals live on
    /// the Goals page, one tap away from the heading.
    private var yourWeek: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionHeader("Your week", link: "Goals", route: TabRoute.goals)
            VStack(alignment: .leading, spacing: 16) {
                weekHero
                if let guidance = repo.trainingGuidance, guidance.thisWeek != nil {
                    Rectangle().fill(ForgeColor.separator).frame(height: 0.5).accessibilityHidden(true)
                    ForgeEnoughWeekCard(guidance: guidance, embedded: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .forgeCard(radius: ForgeRadius.card, padding: 16)
        }
    }

    private func sectionHeader<R: Hashable>(_ title: LocalizedStringKey, link: LocalizedStringKey, route: R) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(ForgeFont.section).proCaps().foregroundStyle(ForgeColor.text).legibleOnPhoto()
            Spacer()
            NavigationLink(value: route) {
                Text(link).font(.system(.subheadline)).foregroundStyle(ForgeColor.trainingAccent)
            }
        }
        .padding(.horizontal, 4).padding(.top, 12)
    }

    // MARK: Sections

    @ViewBuilder private func workoutsSection(_ section: String) -> some View {
        switch section {
        case "advice":
            if let guidance = repo.trainingGuidance {
                TrainingAdviceCard(guidance: guidance, showPlanned: false, showAdvice: false, showYesterday: false)
            }
        case "plans":
            ForgeTrainingFlagship(guidance: repo.trainingGuidance, hub: hub,
                                  onStartRoutine: { session.requestStrength(routines: [$0]) },
                                  onStartRoutineFromSheet: { session.requestStrength(routines: [$0], closingSheet: true) },
                                  onAsk: coachFeatureEnabled ? onAsk : nil)
        case "library": routines
        case "muscles": bodyCard
        case "body": ForgeTrainingBodySection(guidance: repo.trainingGuidance)
        case "week": yourWeek
        default: EmptyView()
        }
    }

    // MARK: Body

    /// The muscles' state as one card. It opens on the load each muscle took (owner 2026-12-09); the remaining
    /// stimulus is one tap away in the same switch. Hidden until the strength history is read and while there is none.
    @ViewBuilder private var bodyCard: some View {
        if let history = muscleHistory {
            VStack(alignment: .leading, spacing: 8) {
                Text("Muscles").font(ForgeFont.section).proCaps().foregroundStyle(ForgeColor.text).legibleOnPhoto()
                    .accessibilityAddTraits(.isHeader)
                    .padding(.horizontal, 4).padding(.top, 12)
                MuscleAnalyticsSurface(history: history, compact: true, mode: .balance)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .forgeCard(radius: ForgeRadius.card, padding: 16)
            }
        }
    }

    // MARK: Routines

    /// The library of routines, one quiet row under the plans: the strip of cards repeated what the plan card already
    /// shows for today (design round 2026-12-05).
    @ViewBuilder private var routines: some View {
        if hub.loaded, !hub.plan.routines.isEmpty {
            ForgeGroup {
                NavigationLink(value: MoreDestination.training) {
                    ForgeRow(systemImage: "list.bullet", tint: ForgeColor.trainingData, title: String(localized: "Plan and library"),
                             plainMark: true)
                }
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: History

    /// Every session of the last 30 days, a week at a time with the week's count and time at its head, newest
    /// first. The full list stays one tap away under "All".
    @ViewBuilder private var history: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text("Last 30 days").font(ForgeFont.section).proCaps().foregroundStyle(ForgeColor.text).legibleOnPhoto()
                Spacer()
                NavigationLink(value: ForgeRoute.workouts) {
                    Text("All").font(.system(.subheadline)).foregroundStyle(ForgeColor.trainingAccent)
                }
            }
            .padding(.horizontal, 4).padding(.top, 12)
            if recent.isEmpty, recentLoaded {
                Text("Workouts you record or import appear here.")
                    .font(ForgeFont.body).foregroundStyle(ForgeColor.secondary).padding(.horizontal, 4)
            }
            ForEach(historyWeeks, id: \.start) { week in
                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(weekTitle(week.start))
                            .font(StrandFont.subhead.weight(.semibold))
                            .foregroundStyle(ForgeColor.secondary)
                        Spacer(minLength: 8)
                        Text(weekSummary(week.rows))
                            .font(StrandFont.caption).monospacedDigit()
                            .foregroundStyle(ForgeColor.tertiary)
                    }
                    .padding(.horizontal, 6).padding(.top, 10)
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(.isHeader)
                    ForgeGroup {
                        ForEach(Array(week.rows.enumerated()), id: \.offset) { index, row in
                            if index > 0 { ForgeRowDivider() }
                            HStack(spacing: 0) {
                                NavigationLink(value: ForgeRoute.workout(startTs: row.startTs, sport: row.sport)) {
                                    workoutRow(row)
                                }
                                .buttonStyle(.plain)
                                // Visible, as in the shipped list: the redesign had no way to delete from here. Holding a
                                // row opens nothing: holding is for arranging pages (package 9), the button is the menu.
                                ForgeWorkoutActionsButton(row: row).padding(.trailing, 4)
                            }
                        }
                    }
                }
            }
        }
    }

    /// `recent` cut into the training weeks it falls in, newest week first.
    private var historyWeeks: [(start: Date, rows: [WorkoutRow])] {
        var cal = Calendar.current
        cal.firstWeekday = weekStart == .sunday ? 1 : 2
        let grouped = Dictionary(grouping: recent) { row -> Date in
            let day = Date(timeIntervalSince1970: TimeInterval(row.startTs))
            return cal.dateInterval(of: .weekOfYear, for: day)?.start ?? cal.startOfDay(for: day)
        }
        return grouped.keys.sorted(by: >).map { ($0, grouped[$0]!.sorted { $0.startTs > $1.startTs }) }
    }

    private func weekTitle(_ start: Date) -> String {
        var cal = Calendar.current
        cal.firstWeekday = weekStart == .sunday ? 1 : 2
        let thisWeek = cal.dateInterval(of: .weekOfYear, for: Date())?.start
        if start == thisWeek { return String(localized: "This week") }
        if let thisWeek, let last = cal.date(byAdding: .weekOfYear, value: -1, to: thisWeek), start == last {
            return String(localized: "Last week")
        }
        let end = cal.date(byAdding: .day, value: 6, to: start) ?? start
        let style = Date.FormatStyle.dateTime.day().month(.abbreviated).locale(AppLanguage.activeLocale)
        return "\(start.formatted(style)) – \(end.formatted(style))"
    }

    private func weekSummary(_ rows: [WorkoutRow]) -> String {
        let minutes = rows.reduce(0.0) { $0 + ($1.durationS ?? Double(max($1.endTs - $1.startTs, 0))) } / 60
        let count = rows.count == 1 ? String(localized: "1 workout") : String(localized: "\(rows.count) workouts")
        return count + " · " + String(localized: "\(Int(minutes.rounded())) min")
    }

    /// One session: its sport icon in a tinted circle, name, when and how long, and its Effort.
    private func workoutRow(_ row: WorkoutRow) -> some View {
        // One colour for every sport on this tab (design round 2026-12-05); the sport's own colour stays on its detail page.
        let tint = ForgeColor.trainingData
        return HStack(spacing: 12) {
            // The list rows' one mark: the sport's symbol alone in its colour (design review 2026-11-28).
            WorkoutTypeIcon(workoutType: row.sport, size: 20, weight: .semibold, color: tint)
                .frame(width: 28, height: 28)
            VStack(alignment: .leading, spacing: 1) {
                // Two lines each, so a long name or a distance is not cut ("Funktionelles Krafttraini…",
                // "10,1…"), design critique 2026-11-28.
                Text(Repository.sessionName(row, titles: repo.sessionTitles))
                    .font(.system(.callout, weight: .semibold)).foregroundStyle(ForgeColor.text).lineLimit(2)
                Text(detail(row)).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary).lineLimit(2)
            }
            Spacer(minLength: 8)
            if let strain = row.strain {
                VStack(alignment: .trailing, spacing: 0) {
                    Text(ForgeToday.effortText(strain, scale: effortScale))
                        .font(ForgeFont.figure(19)).foregroundStyle(ForgeColor.text)
                    Text(DomainTheme.effort.productName).font(.system(.caption2)).foregroundStyle(ForgeColor.secondary)
                }
            }
        }
        .padding(.leading, 14).padding(.vertical, 12)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private func detail(_ row: WorkoutRow) -> String {
        let start = Date(timeIntervalSince1970: TimeInterval(row.startTs))
        var parts = [LiquidTodayView.workoutDayText(start) + " " + start.formatted(.dateTime.hour().minute().locale(AppLanguage.activeLocale))]
        let secs = row.durationS ?? Double(max(row.endTs - row.startTs, 0))
        parts.append(String(localized: "\(Int(secs / 60)) min"))
        if let dm = row.distanceM, dm > 0 { parts.append(UnitFormatter.distanceFromMeters(dm, system: distanceSystem)) }
        return parts.joined(separator: " · ")
    }

    // MARK: Analysis

    /// The pages for understanding as four tiles, each in its lane's colour with one line of what it answers
    /// (owner 2026-12-05: its own page, and nicer than a list). Training Load reads the week's load; Fitness &
    /// progress what it builds; Strength and Cardio the two lanes in depth.
    private var analysis: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
            analysisTile(TabRoute.trainingLoad, symbol: "chart.bar.fill", tint: ForgeColor.food,
                         title: String(localized: "Training Load"), caption: String(localized: "How much you train"))
            analysisTile(ForgeRoute.fitnessProgress, symbol: "chart.line.uptrend.xyaxis", tint: ForgeColor.charge,
                         title: TrainingFlagshipText.fitnessProgress, caption: String(localized: "What your training builds"))
            analysisTile(ForgeRoute.strength, symbol: "dumbbell.fill", tint: TrainingLane.strength.color,
                         title: String(localized: "Strength"), caption: String(localized: "Sets, volume and records"))
            analysisTile(TabRoute.cardio, symbol: "figure.run", tint: TrainingLane.cardio.color,
                         title: String(localized: "Cardio"), caption: String(localized: "Pace, distance and endurance"))
        }
        .padding(.top, 12)
    }

    private func analysisTile<R: Hashable>(_ route: R, symbol: String, tint: Color, title: String, caption: String) -> some View {
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        return NavigationLink(value: route) {
            VStack(alignment: .leading, spacing: 6) {
                Image(systemName: symbol)
                    .font(.system(size: 34, weight: .regular))
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(tint)
                    .frame(height: 44, alignment: .leading)
                    .accessibilityHidden(true)
                Spacer(minLength: 12)
                Text(title)
                    .font(.system(.headline, weight: .semibold)).foregroundStyle(ForgeColor.text)
                    .lineLimit(2).minimumScaleFactor(0.85)
                Text(caption)
                    .font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                    .lineLimit(2, reservesSpace: true)
            }
            .padding(16)
            .frame(maxWidth: .infinity, minHeight: 168, alignment: .leading)
            .background {
                ForgeCardSurface(radius: 24)
                    .overlay(shape.fill(LinearGradient(colors: [tint.opacity(0.22), tint.opacity(0.03)],
                                                       startPoint: .top, endPoint: .bottom)))
            }
            .contentShape(shape)
        }
        .buttonStyle(LiquidPressStyle())
        .accessibilityElement(children: .combine)
    }

    // MARK: Load

    private func load(force: Bool = false) async {
        await hub.load(repo: repo, session: session, weekStartsOn: weekStart, force: force)
        muscleHistory = await repo.resolvedStrengthHistory(days: 120)
        recent = (await repo.workoutRows(days: 30, reconcileHrCap: 0)).sorted { $0.startTs > $1.startTs }
        recentLoaded = true
    }
}
#endif
