#if os(iOS)
import SwiftUI
import StrandDesign
import StrandTraining

// The week card of the path (ui-brief.md §6): seven day rows, each with the minutes there are (presets and a fine
// stepper), an optional preferred start, and whether two sessions fit that day. Fixed sessions (a football practice)
// are added below; the calendar switch says that only free times are read, never what is in them.
//
// Analysis migration required: no.

struct StudioWeekCard: View {
    @Binding var availability: StudioAvailability
    var weekStart: TrainingWeekStart = .stored()
    var onAddFixed: () -> Void = {}

    private static let presets = StudioWeekCardLogic.presets

    private var order: [TrainingWeekday] { StudioWeekCardLogic.order(weekStart) }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .firstTextBaseline) {
                Text(String(localized: "Time you have"))
                    .font(ForgeFont.section).proCaps()
                Spacer()
                Text(total)
                    .font(ForgeFont.figure(20))
                    .monospacedDigit()
                    .contentTransition(.numericText())
            }
            .foregroundStyle(ForgeColor.text)

            ForgeGroup {
                ForEach(Array(order.enumerated()), id: \.element) { index, weekday in
                    if index > 0 { ForgeRowDivider(inset: 16) }
                    dayRow(weekday)
                }
            }

            ForgeGroup {
                Toggle(isOn: $availability.usesCalendar) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(String(localized: "Use my calendar"))
                            .font(.system(.callout, weight: .semibold))
                        Text(String(localized: "Only free times are read, never what is in your appointments."))
                            .font(.system(.footnote))
                            .foregroundStyle(ForgeColor.secondary)
                    }
                }
                .padding(16)
                ForgeRowDivider(inset: 16)
                Button(action: onAddFixed) {
                    ForgeRow(systemImage: "sportscourt.fill", tint: StudioKind.tint(.other).color,
                             title: String(localized: "Fixed sessions"),
                             subtitle: availability.fixed.isEmpty ? String(localized: "Team practice, a class, a match")
                                                                  : availability.fixed.map(\.title).joined(separator: ", "))
                }
                .buttonStyle(.plain)
            }
        }
        .animation(.snappy, value: availability)
        .sensoryFeedback(.selection, trigger: availability)
    }

    private var total: String { StudioWeekCardLogic.total(availability) }

    private func day(_ weekday: TrainingWeekday) -> StudioAvailability.Day {
        StudioWeekCardLogic.day(weekday, in: availability)
    }

    private func update(_ weekday: TrainingWeekday, _ change: (inout StudioAvailability.Day) -> Void) {
        StudioWeekCardLogic.update(weekday, in: &availability, change)
    }

    private func dayRow(_ weekday: TrainingWeekday) -> some View {
        let entry = day(weekday)
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(StudioWeekdayText.name(weekday))
                    .font(.system(.callout, weight: .semibold))
                    .foregroundStyle(entry.minutes > 0 ? ForgeColor.text : ForgeColor.secondary)
                Spacer()
                // The chips below say the minutes; only a value off the chips (from an older plan) reads here, so the
                // row never says the same thing twice.
                if !Self.presets.contains(entry.minutes) {
                    Text(String(localized: "\(entry.minutes) min"))
                        .font(.system(.callout))
                        .monospacedDigit()
                        .foregroundStyle(ForgeColor.secondary)
                }
            }
            HStack(spacing: 6) {
                ForEach(Self.presets, id: \.self) { minutes in
                    Button { update(weekday) { $0.minutes = minutes } } label: {
                        let picked = entry.minutes == minutes
                        // A training day's minutes in Training's orange, filled; a chosen rest day stays quiet, outlined.
                        Text(minutes == 0 ? String(localized: "Rest day") : "\(minutes)")
                            .font(.system(.footnote, design: .rounded, weight: picked ? .bold : .regular))
                            .monospacedDigit()
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                            .frame(maxWidth: .infinity, minHeight: 36)
                            .foregroundStyle(picked && minutes > 0 ? ForgeColor.onTrainingAccent : ForgeColor.text)
                            .background(Capsule().fill(picked && minutes > 0 ? ForgeColor.trainingAccent : ForgeColor.fill))
                            .overlay { if picked && minutes == 0 { Capsule().strokeBorder(ForgeColor.secondary, lineWidth: 1.5) } }
                            .contentShape(Capsule())
                    }
                    .buttonStyle(StudioPressStyle())
                    .accessibilityAddTraits(entry.minutes == minutes ? .isSelected : [])
                    .accessibilityLabel(minutes == 0 ? String(localized: "Rest day") : String(localized: "\(minutes) min"))
                }
            }
            if entry.minutes > 0 {
                HStack(spacing: 16) {
                    DatePicker(String(localized: "Start"), selection: Binding(
                        get: { Self.time(entry.preferredStart ?? StudioWeekCardLogic.defaultStart) },
                        set: { date in update(weekday) { $0.preferredStart = Self.minutes(date) } }),
                               displayedComponents: .hourAndMinute)
                        .font(.system(.footnote))
                        .fixedSize()
                    Spacer()
                    Toggle(String(localized: "Two sessions"), isOn: Binding(
                        get: { entry.allowsDouble }, set: { v in update(weekday) { $0.allowsDouble = v } }))
                        .font(.system(.footnote))
                        .fixedSize()
                }
                .foregroundStyle(ForgeColor.secondary)
            }
        }
        .padding(16)
    }

    private static func time(_ minutes: Int) -> Date {
        Calendar.current.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: Date()) ?? Date()
    }

    private static func minutes(_ date: Date) -> Int {
        let c = Calendar.current.dateComponents([.hour, .minute], from: date)
        return (c.hour ?? 0) * 60 + (c.minute ?? 0)
    }
}

#endif
