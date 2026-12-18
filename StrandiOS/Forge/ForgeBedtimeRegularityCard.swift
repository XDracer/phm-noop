#if os(iOS)
import SwiftUI
import StrandDesign
import StrandAnalytics
import StrandCore
import WhoopStore

// Analysis migration required: no. Presentation of stored sleep sessions through the core's
// `BedtimeRegularity`; nothing is stored or rescored.

/// How steady the wearer's bedtime is: each of the last seven nights as a bar from the usual time they fall
/// asleep (earlier up, later down, the steady half hour either side shaded), and the longest run of steady
/// nights in the last 30. The onsets come from the stored nights (`Repository.sleeps`), never raw samples.
struct ForgeBedtimeRegularityCard: View {
    @EnvironmentObject private var repo: Repository
    @State private var loaded: Loaded?

    /// The span the steady stretch is counted over.
    static let spanNights = 30

    struct Slot: Identifiable {
        let day: String
        let date: Date
        let night: BedtimeRegularity.Night?
        var id: String { day }
    }

    struct Loaded {
        let summary: BedtimeRegularity.Summary?
        let nightsRecorded: Int
        let week: [Slot]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Steady bedtime").font(ForgeFont.cardTitle).proCaps().foregroundStyle(ForgeColor.text)
                .accessibilityAddTraits(.isHeader)
            if let loaded {
                if let summary = loaded.summary {
                    content(summary, week: loaded.week)
                } else {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Your usual bedtime shows once enough nights are recorded.")
                            .font(ForgeFont.body).foregroundStyle(ForgeColor.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        Text("\(max(1, BedtimeRegularity.minimumNights - loaded.nightsRecorded)) nights to go")
                            .font(.system(.subheadline, weight: .semibold)).foregroundStyle(ForgeColor.restInk)
                    }
                    .accessibilityElement(children: .combine)
                }
            } else {
                Color.clear.frame(height: 120)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .forgeCard(radius: ForgeRadius.card, padding: 16)
        .task(id: repo.refreshSeq) { load(now: Date()) }
    }

    /// One clock for the whole card: the day keys, the offset and the span all come from `now`.
    private func load(now: Date) {
        let offset = TimeZone.current.secondsFromGMT(for: now)
        let sessions = repo.sleeps.map { SleepTimingConsistency.Interval(start: $0.effectiveStartTs, end: $0.endTs) }
        let onsets = BedtimeRegularity.onsets(sessions: sessions, offsetSec: offset) {
            Repository.localDayKey(Date(timeIntervalSince1970: TimeInterval($0)))
        }
        let today = Repository.localDayKey(now)
        let summary = BedtimeRegularity.summary(onsets: onsets, endDay: today, spanNights: Self.spanNights,
                                                offsetSec: offset)
        let byDay = Dictionary((summary?.nights ?? []).map { ($0.day, $0) }, uniquingKeysWith: { _, last in last })
        let week: [Slot] = (0..<7).reversed().compactMap { back in
            let day = HealthspanWindow.dayKey(today, plus: -back)
            guard let date = Self.dayParser.date(from: day) else { return nil }
            return Slot(day: day, date: date, night: byDay[day])
        }
        loaded = Loaded(summary: summary, nightsRecorded: onsets.filter { $0.day <= today }.count, week: week)
    }

    private static let dayParser: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    /// A clock time from minutes after midnight, in the reader's own clock ("23:20", "11:20 PM").
    private static func clockText(_ minute: Int) -> String {
        let start = Calendar.current.startOfDay(for: Date())
        let date = Calendar.current.date(byAdding: .minute, value: minute, to: start) ?? start
        return date.formatted(Date.FormatStyle(date: .omitted, time: .shortened).locale(AppLanguage.activeLocale))
    }

    @ViewBuilder private func content(_ s: BedtimeRegularity.Summary, week: [Slot]) -> some View {
        let recorded = week.compactMap(\.night)
        let steadyThisWeek = recorded.filter(\.isSteady).count
        Text("You usually fall asleep around \(Self.clockText(s.usualOnsetMinute)).")
            .font(ForgeFont.body).foregroundStyle(ForgeColor.secondary)
            .fixedSize(horizontal: false, vertical: true)
        ForgeBedtimeWeekBars(week: week)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("Bedtime over the last seven nights"))
            .accessibilityValue(Text("\(steadyThisWeek) of \(recorded.count) nights within half an hour of your usual"))
        Rectangle().fill(ForgeColor.separator).frame(height: 0.5)
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Longest steady stretch").font(.system(.subheadline, weight: .semibold)).foregroundStyle(ForgeColor.text)
                Text("In the last 30 nights. Steady means within half an hour of your usual.")
                    .font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            Text("\(s.longestSteadyStretch) nights")
                .font(ForgeFont.figure(20)).foregroundStyle(ForgeColor.text)
                .lineLimit(1).minimumScaleFactor(0.7)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Seven nights as bars from the usual onset: earlier above the line, later below, the steady band shaded.
/// A night without a record is a small dot on the line.
struct ForgeBedtimeWeekBars: View {
    let week: [ForgeBedtimeRegularityCard.Slot]
    @State private var grown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let band = Double(BedtimeRegularity.steadyBandMin)
        // Scaled to the week's widest night, never tighter than an hour either side, so the band keeps its size
        // on a steady week and a very late night does not flatten the rest.
        let reach = max(week.compactMap { $0.night.map { Double(abs($0.offsetMin)) } }.max() ?? 0, 60)
        VStack(spacing: 6) {
            GeometryReader { geo in
                let half = geo.size.height / 2
                let slot = geo.size.width / CGFloat(max(week.count, 1))
                let barWidth = min(18, slot * 0.5)
                ZStack(alignment: .topLeading) {
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(ForgeColor.rest.opacity(ForgeOpacity.wash))
                        .frame(height: max(2, half * band / reach) * 2)
                        .position(x: geo.size.width / 2, y: half)
                    Rectangle().fill(ForgeColor.separator).frame(height: 1)
                        .position(x: geo.size.width / 2, y: half)
                    ForEach(Array(week.enumerated()), id: \.element.id) { i, slotDay in
                        let x = slot * CGFloat(i) + slot / 2
                        if let night = slotDay.night {
                            let length = max(4, half * min(Double(abs(night.offsetMin)), reach) / reach) * (grown ? 1 : 0.1)
                            let later = night.offsetMin > 0
                            Capsule()
                                .fill(ForgeColor.rest.opacity(night.isSteady ? 1 : 0.5))
                                .frame(width: barWidth, height: length)
                                .position(x: x, y: later ? half + length / 2 : half - length / 2)
                        } else {
                            Circle().fill(ForgeColor.tertiary).frame(width: 4, height: 4).position(x: x, y: half)
                        }
                    }
                }
            }
            .frame(height: 96)
            HStack(spacing: 0) {
                ForEach(week) { slotDay in
                    Text(slotDay.date.formatted(.dateTime.weekday(.narrow).locale(AppLanguage.activeLocale)))
                        .font(.system(.caption2, weight: .medium))
                        .foregroundStyle(ForgeColor.secondary)
                        .frame(maxWidth: .infinity)
                }
            }
            HStack {
                Label("Earlier", systemImage: "arrow.up").labelStyle(.titleAndIcon)
                Spacer()
                Label("Later", systemImage: "arrow.down").labelStyle(.titleAndIcon)
            }
            .font(.system(.caption2)).foregroundStyle(ForgeColor.tertiary)
        }
        .revealWhenVisible {
            if reduceMotion { grown = true; return }
            withAnimation(.spring(response: 0.7, dampingFraction: 0.88)) { grown = true }
        }
    }
}
#endif
