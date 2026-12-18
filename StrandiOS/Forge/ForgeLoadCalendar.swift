#if os(iOS)
import SwiftUI
import StrandDesign
import StrandAnalytics
import StrandCore
import StrandTraining
import WhoopStore

/// Selectable week with independent strength and cardio lanes. Values and comparison heights come from
/// the existing training-week reader; selecting a date only reveals its recorded sessions and plan.
struct ForgeLoadCalendar: View {
    @EnvironmentObject private var repo: Repository
    @State private var week: TrainingWeek?
    @State private var offset = 0
    @State private var selectedDay: String?
    @State private var loading = true

    private static let laneHeight = NoopMetrics.space8 + NoopMetrics.space6
    private static let dateHeight = NoopMetrics.space8
    private static let labelWidth = NoopMetrics.space8 * 2

    var body: some View {
        VStack(alignment: .leading, spacing: NoopMetrics.space3) {
            HStack {
                let current = week?.days.contains(where: \.isToday) ?? true
                let interval = week.flatMap(Self.weekInterval)
                VStack(alignment: .leading, spacing: NoopMetrics.space1) {
                    Text(current ? TrainingFlagshipText.loadCalendarTitle : (interval ?? TrainingFlagshipText.loadCalendarTitle))
                        .font(ForgeFont.cardTitle).proCaps().foregroundStyle(ForgeColor.text)
                    if current, let interval {
                        Text(interval).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                    }
                }
                .accessibilityElement(children: .combine)
                Spacer(minLength: NoopMetrics.space1)
                Button { moveWeek(-1) } label: {
                    Image(systemName: "chevron.left").frame(width: NoopButtonMetrics.minHitTarget, height: NoopButtonMetrics.minHitTarget)
                }
                .accessibilityLabel(Text(TrainingFlagshipText.previousWeek))
                Button { moveWeek(1) } label: {
                    Image(systemName: "chevron.right").frame(width: NoopButtonMetrics.minHitTarget, height: NoopButtonMetrics.minHitTarget)
                }
                .disabled(offset >= 1)
                .accessibilityLabel(Text(TrainingFlagshipText.nextWeek))
            }
            .font(StrandFont.subhead).foregroundStyle(ForgeColor.secondary)
            if loading {
                ProgressView().frame(maxWidth: .infinity, minHeight: Self.laneHeight * 2)
            } else if let week {
                let layout = LoadCalendarLayout(week)
                chart(week, layout)
                if layout.usualLine != nil {
                    HStack(spacing: NoopMetrics.space2) {
                        GeometryReader { geo in
                            usualRule(width: geo.size.width, y: geo.size.height / 2)
                        }
                        .frame(width: NoopMetrics.space5, height: NoopMetrics.space2)
                        .accessibilityHidden(true)
                        Text(TrainingFlagshipText.usualZone)
                    }
                    .font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                }
                if let day = week.days.first(where: { $0.day == selectedDay }) {
                    dayDetails(day)
                }
                if ![week.strength, week.cardio].allSatisfy({ $0.learningDay == nil }) {
                    DisclosureGroup("Comparison history") {
                        ForEach([week.strength, week.cardio], id: \.lane) { usual in
                            if let n = usual.learningDay {
                                Text(TrainingFlagshipText.learning(lane: usual.lane, day: n, of: LaneEngine.learningDays))
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                    }
                    .font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary).tint(ForgeColor.secondary)
                }
            } else {
                Text("Training data unavailable").font(ForgeFont.body).foregroundStyle(ForgeColor.secondary)
            }
        }
        .forgeCard(radius: ForgeRadius.card, padding: NoopMetrics.cardPadding)
        .task(id: "\(repo.refreshSeq)|\(offset)") { await load() }
    }

    private static func weekInterval(_ week: TrainingWeek) -> String? {
        guard let lastDay = week.days.last?.day,
              let start = TrainingFlagshipText.dayDate(week.start),
              let end = TrainingFlagshipText.dayDate(lastDay) else { return nil }
        let formatter = DateIntervalFormatter()
        formatter.locale = AppLanguage.activeLocale
        formatter.dateTemplate = Calendar.current.isDate(start, equalTo: end, toGranularity: .year) ? "MMMd" : "yMMMd"
        return formatter.string(from: start, to: end)
    }

    private func moveWeek(_ amount: Int) {
        loading = true
        selectedDay = nil
        offset += amount
    }

    private func load() async {
        guard let store = await repo.storeHandle() else { loading = false; return }
        let options = await repo.trainingGuidanceOptions()
        let result = await TrainingWeekReader.read(reader: repo.storeReader(store), days: repo.days, options: options,
                                                   weekOffset: offset)
        guard !Task.isCancelled else { return }
        week = result
        if selectedDay == nil || !result.days.contains(where: { $0.day == selectedDay }) {
            selectedDay = result.days.first(where: \.isToday)?.day
                ?? result.days.last(where: { !$0.done.isEmpty })?.day ?? result.days.first?.day
        }
        loading = false
    }

    private func chart(_ week: TrainingWeek, _ layout: LoadCalendarLayout) -> some View {
        HStack(alignment: .top, spacing: NoopMetrics.space1) {
            VStack(alignment: .leading, spacing: NoopMetrics.space2) {
                Color.clear.frame(height: Self.dateHeight)
                Text(TrainingFlagshipText.strengthLane).foregroundStyle(ForgeColor.text)
                    .frame(height: Self.laneHeight, alignment: .center)
                Text(TrainingFlagshipText.cardioLane).foregroundStyle(ForgeColor.text)
                    .frame(height: Self.laneHeight, alignment: .center)
            }
            .font(ForgeFont.caption).frame(width: Self.labelWidth, alignment: .leading)
            .padding(.vertical, NoopMetrics.space1)
            ForEach(Array(zip(week.days, layout.days)), id: \.0.day) { day, drawn in
                Button { selectedDay = day.day } label: {
                    VStack(spacing: NoopMetrics.space2) {
                        VStack(spacing: 0) {
                            Text(TrainingFlagshipText.weekdayName(day.weekday).prefix(2))
                                .foregroundStyle(ForgeColor.secondary)
                            Text(TrainingFlagshipText.dayDate(day.day)?.formatted(.dateTime.day()) ?? "—")
                                .foregroundStyle(ForgeColor.text)
                        }
                        .font(day.isToday || selectedDay == day.day ? StrandFont.caption.weight(.semibold) : StrandFont.caption)
                        .monospacedDigit()
                        .frame(height: Self.dateHeight)
                        bar(drawn.strength, unknown: !day.isFuture && day.strengthLoad == nil,
                            usual: week.strength.usualHighPerDay == nil ? nil : layout.usualLine,
                            tint: StrandPalette.forgeTrainingAccent)
                        bar(drawn.cardio, unknown: !day.isFuture && day.cardioLoad == nil,
                            usual: week.cardio.usualHighPerDay == nil ? nil : layout.usualLine,
                            tint: StrandPalette.metricCyan)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, NoopMetrics.space1)
                    .background(selectedDay == day.day ? ForgeColor.text.opacity(0.08) : Color.clear,
                                in: RoundedRectangle(cornerRadius: NoopMetrics.space2))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(day.day + ". " + drawn.spoken))
                .accessibilityAddTraits(selectedDay == day.day ? .isSelected : [])
            }
        }
    }

    private func bar(_ share: Double?, unknown: Bool, usual: Double?, tint: Color) -> some View {
        GeometryReader { geo in
            ZStack(alignment: .bottom) {
                Rectangle().fill(StrandPalette.hairline)
                    .frame(height: NoopMetrics.hairlineWidth)
                if let usual {
                    usualRule(width: geo.size.width, y: geo.size.height * (1 - usual))
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                if let share {
                    UnevenRoundedRectangle(topLeadingRadius: NoopMetrics.space1, topTrailingRadius: NoopMetrics.space1)
                        .fill(tint)
                        .frame(width: max(NoopMetrics.space1, geo.size.width - NoopMetrics.space3),
                               height: max(NoopMetrics.space1, min(share, 1) * geo.size.height))
                } else if unknown {
                    Text("—").font(StrandFont.caption).foregroundStyle(ForgeColor.secondary)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .bottom)
        }
        .frame(height: Self.laneHeight)
        .accessibilityHidden(true)
    }

    private func usualRule(width: CGFloat, y: CGFloat) -> some View {
        Path { path in
            path.move(to: CGPoint(x: 0, y: y))
            path.addLine(to: CGPoint(x: width, y: y))
        }
        .stroke(ForgeColor.secondary.opacity(0.5), style: StrokeStyle(lineWidth: NoopMetrics.hairlineWidth,
                                                                       dash: [NoopMetrics.space1, NoopMetrics.space1]))
    }

    private func dayDetails(_ day: TrainingWeek.Day) -> some View {
        VStack(alignment: .leading, spacing: NoopMetrics.space2) {
            Divider().overlay(StrandPalette.hairline)
            Text(TrainingFlagshipText.dayDate(day.day)?.formatted(.dateTime.weekday(.wide).day().month(.wide)) ?? day.day)
                .font(ForgeFont.cardTitle).proCaps().foregroundStyle(ForgeColor.text)
            if day.done.isEmpty {
                Text(day.isFuture ? String(localized: "No recorded sessions yet") : String(localized: "No sessions recorded on this day"))
                    .font(ForgeFont.body).foregroundStyle(ForgeColor.secondary)
            }
            ForEach(day.done, id: \.id) { session in
                HStack(alignment: .top, spacing: NoopMetrics.space3) {
                    RoundedRectangle(cornerRadius: NoopMetrics.space1)
                        .fill(session.lane == .strength ? StrandPalette.forgeTrainingAccent : StrandPalette.metricCyan)
                        .frame(width: NoopMetrics.space1)
                    VStack(alignment: .leading, spacing: NoopMetrics.space1) {
                        Text(WorkoutSource.localizedDisplaySport(session.sport)).font(ForgeFont.body).foregroundStyle(ForgeColor.text)
                        let time = Date(timeIntervalSince1970: TimeInterval(session.startTs)).formatted(.dateTime.hour().minute())
                        let duration = String(localized: "\(session.minutes) min")
                        let load = session.load.map { load in
                            let value = load.formatted(.number.precision(.fractionLength(session.lane == .strength ? 1 : 0)))
                            return session.lane == .strength ? String(localized: "\(value) weighted sets") : String(localized: "\(value) cardio points")
                        } ?? String(localized: "Not measured")
                        Text(verbatim: [time, duration, load].joined(separator: " · "))
                            .font(ForgeFont.caption).monospacedDigit().foregroundStyle(ForgeColor.secondary)
                    }
                    Spacer(minLength: 0)
                }
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityElement(children: .combine)
            }
            if day.isFuture || day.done.isEmpty, let planned = day.primary {
                HStack(alignment: .top, spacing: NoopMetrics.space2) {
                    Image(systemName: Self.symbol(planned.family)).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: NoopMetrics.space1) {
                        Text("Planned").font(ForgeFont.caption)
                        Text(planned.title).font(ForgeFont.body)
                    }
                }
                .foregroundStyle(ForgeColor.secondary)
            }
        }
    }

    static func symbol(_ family: PlannedDay.Family?) -> String {
        switch family {
        case .running: return "figure.run"
        case .walking, .hiking: return "figure.walk"
        case .cycling: return "figure.outdoor.cycle"
        case .strength: return "dumbbell.fill"
        case .swimming: return "figure.pool.swim"
        case .mobility: return "figure.flexibility"
        default: return "circle"
        }
    }
}
#endif
