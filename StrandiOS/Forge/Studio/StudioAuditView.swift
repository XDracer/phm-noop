#if os(iOS)
import SwiftUI
import Charts
import StrandDesign
import StrandTraining

// The plan audit (ui-brief.md §6): the plan seen the way a coach checks it, in plain sections, each with one small
// chart and the findings that belong to it. Effort mix per week against the easy-share floor, hard sets per muscle
// region, the load ramp, the spacing of hard days and how well each goal is served. Repaired findings say what was
// changed; the rest are notes, never alarms.
//
// Analysis migration required: no.

struct StudioAuditView: View {
    let plan: StudioPlan
    let audit: StudioAudit
    /// The wearer's level the audit judged with (the profile's, else the plan's), for the sets' target ranges.
    var experience: TrainingExperience? = nil
    @State private var week = 0
    @State private var photoGone = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                StudioPhotoHeader(photo: plan.goals.goals.first.map(StudioGoalText.photo) ?? "goalPhoto_fitness",
                                  eyebrow: StudioPlanText.title(plan), title: StudioWarmText.auditTitle, height: 300)
                    .studioPhotoGone($photoGone)
                VStack(alignment: .leading, spacing: 28) {
                    weekPicker
                    section(String(localized: "How hard the minutes are"), codes: StudioAuditLogic.effortCodes) {
                        effortMix
                    }
                    section(String(localized: "Hard sets per body region"), codes: StudioAuditLogic.hardSetCodes) {
                        hardSets
                    }
                    section(String(localized: "How the load builds"), codes: StudioAuditLogic.rampCodes) {
                        loadRamp
                    }
                    section(String(localized: "Time between hard days"), codes: StudioAuditLogic.spacingCodes) {
                        spacing
                    }
                    section(String(localized: "How the plan serves your goals"), codes: StudioAuditLogic.coverageCodes) {
                        coverage
                    }
                    otherFindings
                }
                .padding(16)
                .padding(.top, 8)
            }
        }
        // The photo runs under the status bar and the back button; the page's name stands on it, not in the bar.
        .ignoresSafeArea(edges: .top)
        .background(ForgeColor.canvas.ignoresSafeArea())
        .studioPhotoPage(title: StudioWarmText.auditTitle, photoGone: photoGone)
    }

    // MARK: Week

    private var weekPicker: some View {
        HStack {
            Button { week = max(0, week - 1) } label: { Image(systemName: "chevron.left").frame(width: 44, height: 44) }
                .disabled(week == 0)
            Spacer()
            VStack(spacing: 2) {
                Text(String(localized: "Week \(week + 1) of \(plan.totalWeeks)"))
                    .font(.system(.headline))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                if let phase = plan.phase(ofWeek: week)?.phase {
                    Text(StudioPhaseText.name(phase)).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                }
            }
            Spacer()
            Button { week = min(plan.totalWeeks - 1, week + 1) } label: {
                Image(systemName: "chevron.right").frame(width: 44, height: 44)
            }
            .disabled(week >= plan.totalWeeks - 1)
        }
        .foregroundStyle(ForgeColor.text)
    }

    private func section<Content: View>(_ title: String, codes: Set<StudioFinding.Code>,
                                        @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(ForgeFont.section).proCaps().foregroundStyle(ForgeColor.text)
            content()
            ForEach(findings(codes), id: \.self) { finding in findingRow(finding) }
        }
    }

    private func findings(_ codes: Set<StudioFinding.Code>) -> [StudioFinding] {
        StudioAuditLogic.findings(audit, codes: codes, week: week)
    }

    private func findingRow(_ finding: StudioFinding) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: finding.severity == .repaired ? "wrench.adjustable.fill" : "info.circle")
                .foregroundStyle(finding.severity == .repaired ? ForgeColor.trainingAccent : ForgeColor.secondary)
                .frame(width: 20)
            Text(StudioFindingText.sentence(finding, goals: plan.goals.goals))
                .font(ForgeFont.body)
                .foregroundStyle(ForgeColor.text)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: Effort mix

    private var effortMix: some View {
        let mix = StudioAuditLogic.effortMix(audit, week: week)
        let total = mix.total
        let floor = mix.floor
        return VStack(alignment: .leading, spacing: 8) {
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    HStack(spacing: 2) {
                        ForEach(mix.parts, id: \.effort) { effort, m in
                            // Easy minutes in Charge green, the harder ones in Effort orange that darkens with
                            // the effort, so the share the line below names is the green part.
                            Rectangle()
                                .fill(effort.isEasy ? ForgeColor.charge.opacity(effort == .recovery ? 0.55 : 0.85)
                                      : ForgeColor.effort.opacity(0.45 + 0.55 * Double(StudioProfileBar.height(effort))))
                                .frame(width: proxy.size.width * CGFloat(m) / CGFloat(total))
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    Rectangle().fill(ForgeColor.text).frame(width: 2, height: 30)
                        .offset(x: proxy.size.width * floor - 1)
                }
            }
            .frame(height: 30)
            Text(String(localized: "\(mix.easyPercent) % easy · aim at least \(mix.floorPercent) %"))
                .font(ForgeFont.caption)
                .foregroundStyle(ForgeColor.secondary)
        }
        .forgeCard()
        .accessibilityElement(children: .combine)
    }

    // MARK: Hard sets

    private var hardSets: some View {
        let level = experience ?? plan.setup.experience
        let hard = StudioAuditLogic.hardSets(audit, week: week, level: level)
        let rows = hard.rows
        let top = hard.top
        return VStack(alignment: .leading, spacing: 10) {
            if rows.isEmpty {
                Text(String(localized: "No strength work this week.")).font(ForgeFont.body).foregroundStyle(ForgeColor.secondary)
            }
            ForEach(rows, id: \.region) { region, count, range in
                HStack(spacing: 10) {
                    Text(StudioRegionText.name(region))
                        .font(ForgeFont.body)
                        .frame(width: 96, alignment: .leading)
                    // The region's target range as a soft band (the same range the audit judges against), the
                    // week's hard sets as the bar over it.
                    GeometryReader { proxy in
                        let w = proxy.size.width
                        ZStack(alignment: .leading) {
                            Capsule().fill(ForgeColor.fill)
                            Capsule().fill(StudioKind.tint(.strength).color.opacity(ForgeOpacity.band))
                                .frame(width: max(w * CGFloat(range.upperBound - range.lowerBound) / CGFloat(top), 4))
                                .offset(x: w * CGFloat(range.lowerBound) / CGFloat(top))
                            Capsule()
                                .fill(LinearGradient(colors: [StudioKind.tint(.strength).color.opacity(0.75), StudioKind.tint(.strength).color],
                                                     startPoint: .leading, endPoint: .trailing))
                                .frame(width: max(w * CGFloat(count) / CGFloat(top), 4))
                        }
                    }
                    .frame(height: 10)
                    .accessibilityValue(String(localized: "Aim \(range.lowerBound) to \(range.upperBound)"))
                    Text(count.formatted(.number.precision(.fractionLength(0...1))))
                        .font(.system(.callout, weight: .semibold)).monospacedDigit()
                        .frame(width: 28, alignment: .trailing)
                }
                .accessibilityElement(children: .combine)
            }
            if !rows.isEmpty {
                Text(String(localized: "The shaded part is the range to aim for at your level."))
                    .font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
            }
        }
        .forgeCard()
    }

    // MARK: Load ramp

    private var loadRamp: some View {
        Chart {
            ForEach(Array(audit.weeklyLoad.enumerated()), id: \.offset) { index, load in
                BarMark(x: .value("Week", index + 1), y: .value("Load", load))
                    .foregroundStyle(index == week ? ForgeColor.effort
                                     : ForgeColor.effort.opacity(plan.isLighterWeek(index) ? 0.18 : 0.4))
                    .cornerRadius(3)
            }
        }
        .chartYAxis(.hidden)
        .chartXAxis {
            // Weeks count from one, as the board and the season band count them.
            AxisMarks(values: Array(1...max(1, audit.weeklyLoad.count)).filter { ($0 - 1) % 3 == 0 }) {
                AxisValueLabel()
            }
        }
        .frame(height: 120)
        .forgeCard()
        .accessibilityLabel(String(localized: "Planned load per week"))
    }

    // MARK: Spacing

    private var spacing: some View {
        let gaps = StudioAuditLogic.gaps(audit, week: week)
        return VStack(alignment: .leading, spacing: 8) {
            if gaps.isEmpty {
                Text(String(localized: "At most one hard session this week."))
                    .font(ForgeFont.body).foregroundStyle(ForgeColor.secondary)
            } else {
                HStack(spacing: 6) {
                    ForEach(Array(gaps.enumerated()), id: \.offset) { _, hours in
                        VStack(spacing: 4) {
                            Text("\(hours) h")
                                .font(.system(.title3, design: .rounded, weight: .semibold)).monospacedDigit()
                                .foregroundStyle(StudioAuditLogic.isShort(hours) ? ForgeColor.effort : ForgeColor.text)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
                Text(String(localized: "Hours between one hard session and the next"))
                    .font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
            }
        }
        .forgeCard()
        .accessibilityElement(children: .combine)
    }

    // MARK: Coverage

    private var coverage: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(plan.goals.goals, id: \.id) { goal in
                let share = audit.goalCoverage[goal.id] ?? 0
                HStack(spacing: 10) {
                    Image(systemName: StudioGoalText.symbol(goal)).foregroundStyle(StudioGoalText.tint(goal).color).frame(width: 22)
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(StudioGoalText.title(goal)).font(.system(.callout, weight: .semibold))
                            Spacer()
                            Text(StudioGoalText.coverageWord(share)).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                        }
                        StudioMeterBar(value: share, tint: StudioGoalText.tint(goal).color)
                    }
                }
                .accessibilityElement(children: .combine)
            }
        }
        .forgeCard()
    }

    /// Findings no section above holds (repairs of exercises, equipment, limits).
    @ViewBuilder private var otherFindings: some View {
        let rest = StudioAuditLogic.otherFindings(audit)
        if !rest.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Text(String(localized: "Adjusted for you")).font(ForgeFont.section).proCaps()
                ForEach(rest, id: \.self) { findingRow($0) }
            }
        }
    }
}

#endif
