#if os(iOS)
import SwiftUI
import StrandDesign
import StrandTraining

// A plan the coach wrote, imported or saved as a draft (ui-brief.md §8): the coach's idea in its words, each place
// where its recommendation differs from the wearer's wish with a switch to take it, the first week as a board and
// what the engine adjusted. Nothing runs until the wearer starts it; Discard archives the draft.
//
// Analysis migration required: no.

struct StudioDraftReview: View {
    @ObservedObject var studio: StudioController
    @State var plan: StudioPlan
    let limits: PlanLimits
    /// Hands a message to the coach (the wearer's choices on the critiques), nil when the coach is off.
    var onAsk: ((String) -> Void)? = nil
    @EnvironmentObject private var repo: Repository
    @Environment(\.dismiss) private var dismiss
    @State private var selected = 0
    @State private var working = false

    private var checked: (plan: StudioPlan, findings: [StudioFinding]) { studio.validated(plan, limits: limits) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                origin
                if let notes = plan.coachNotes, !notes.isEmpty {
                    Text(notes).font(ForgeFont.body).foregroundStyle(ForgeColor.text)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if !plan.critiques.isEmpty { critiques }
                StudioSeasonBand(weeks: StudioSeasonWeek.weeks(of: plan), currentWeek: nil,
                                 eventWeek: StudioPlanLogic.eventWeek(plan, today: studio.today),
                                 selected: $selected)
                StudioWeekBoard(days: StudioPlanLogic.days(plan, week: selected), canMove: { _, _ in false }, exerciseName: studio.exerciseName,
                                today: studio.today)
                adjusted
                NavigationLink {
                    StudioAuditView(plan: checked.plan, audit: studio.audit(checked.plan, limits: limits),
                                    experience: studio.profile.experience)
                } label: {
                    Label(String(localized: "Check the whole plan"), systemImage: "checklist")
                        .font(.system(.callout, weight: .semibold))
                }
            }
            .padding(16)
        }
        .navigationTitle(StudioPlanText.title(plan))
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) { actions }
    }

    private var origin: some View {
        Label {
            Text(StudioOriginText.line(plan.origin))
        } icon: {
            Image(systemName: plan.origin == .coach || plan.origin == .imported ? "sparkles" : "square.and.pencil")
        }
        .font(.system(.footnote, weight: .semibold))
        .foregroundStyle(ForgeColor.secondary)
    }

    private var critiques: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(String(localized: "Where the coach suggests something else")).font(ForgeFont.section).proCaps()
            ForEach(plan.critiques.indices, id: \.self) { i in
                let c = plan.critiques[i]
                VStack(alignment: .leading, spacing: 8) {
                    LabeledContent(String(localized: "Your wish"), value: c.wish)
                    LabeledContent(String(localized: "Coach"), value: c.recommendation)
                    Text(c.why).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Toggle(String(localized: "Take the coach's suggestion"), isOn: $plan.critiques[i].accepted)
                }
                .font(ForgeFont.body)
                .forgeCard()
            }
            if let onAsk, let message = StudioDraftLogic.askMessage(plan) {
                Button {
                    onAsk(message)
                } label: {
                    Label(String(localized: "Ask the coach to apply them"), systemImage: "sparkles")
                }
                .buttonStyle(.bordered)
            }
        }
    }

    @ViewBuilder private var adjusted: some View {
        let shown = StudioDraftLogic.shown(checked.findings)
        if !shown.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text(String(localized: "Adjusted for you")).font(ForgeFont.section).proCaps()
                ForEach(Array(shown.enumerated()), id: \.offset) { _, f in
                    Text(StudioFindingText.sentence(f, goals: plan.goals.goals))
                        .font(ForgeFont.body).foregroundStyle(ForgeColor.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .forgeCard()
        }
    }

    private var actions: some View {
        HStack(spacing: 12) {
            Button(role: .destructive) {
                Task { working = true; await studio.discard(plan, repo: repo); dismiss() }
            } label: {
                Text(String(localized: "Discard")).frame(maxWidth: .infinity).padding(.vertical, 12)
            }
            .buttonStyle(.bordered)
            Button {
                Task { working = true; await studio.activate(checked.plan, repo: repo); dismiss() }
            } label: {
                Text(String(localized: "Start plan")).frame(maxWidth: .infinity).padding(.vertical, 12)
            }
            .buttonStyle(.borderedProminent)
            .tint(ForgeColor.trainingAccent)
            .modifier(StudioProminentText())
        }
        .disabled(working)
        .padding(.horizontal, 16).padding(.vertical, 10)
        .background(.bar)
    }
}

#endif
