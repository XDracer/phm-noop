#if os(iOS)
import SwiftUI
import StrandDesign
import StrandTraining

// The Studio builder's nutrition card (round 2 A.3), the old planner's eating card in Forge form: four goals, "Not now"
// as the default, the goal stack's suggestion one tap away. The choice is kept in the plan's setup; the eating plan is
// written only when the plan is started and no eating plan exists then (`StudioController.activate`). Shown only while
// no eating plan exists, so it never competes with the food page's own settings.
//
// Analysis migration required: no. A setting the wearer chose.

struct StudioEatingCard: View {
    @Binding var eating: PlanIntake.EatingGoal?
    let suggested: PlanIntake.EatingGoal
    /// Whether a weight is on record; without one the eating plan cannot start and the card says so.
    let hasWeight: Bool

    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(String(localized: "And your eating?")).font(ForgeFont.section).proCaps()
                    .foregroundStyle(ForgeColor.text)
                    .accessibilityAddTraits(.isHeader)
                Text(String(localized: "Set your daily calories to match. Optional."))
                    .font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
            }
            LazyVGrid(columns: columns, spacing: 12) {
                ForEach(PlanIntake.EatingGoal.allCases, id: \.self) { goal in
                    tile(goal)
                }
            }
            notNowRow
            if eating == nil {
                Button { withAnimation(.snappy) { eating = suggested } } label: {
                    Label(PlanBoardText.eatingSuggestion(PlanBoardText.eating(suggested)),
                          systemImage: PlanBoardText.symbol(suggested))
                        .font(.system(.footnote, weight: .semibold))
                        .foregroundStyle(ForgeColor.nutritionInk)
                        .frame(minHeight: 44, alignment: .leading)
                }
                .buttonStyle(.plain)
            }
            Text(eating != nil && !hasWeight
                 ? String(localized: "Add your weight first, then the eating goal can be set.")
                 : String(localized: "Your calories and protein are set on the food page from this when you start the plan."))
                .font(ForgeFont.caption)
                .foregroundStyle(ForgeColor.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .forgeCard()
        .sensoryFeedback(.selection, trigger: eating)
    }

    private func tile(_ goal: PlanIntake.EatingGoal) -> some View {
        let chosen = eating == goal
        return Button { withAnimation(.snappy) { eating = goal } } label: {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top) {
                    ForgeSymbolTile(symbol: PlanBoardText.symbol(goal), tint: ForgeColor.food, size: 32)
                    Spacer(minLength: 0)
                    Image(systemName: chosen ? "checkmark.circle.fill" : "circle")
                        .font(.system(.title3))
                        .foregroundStyle(chosen ? ForgeColor.food : ForgeColor.tertiary)
                        .accessibilityHidden(true)
                }
                Text(PlanBoardText.eating(goal))
                    .font(.system(.subheadline, weight: .semibold))
                    .foregroundStyle(ForgeColor.text)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(12)
            .frame(maxWidth: .infinity, minHeight: 96, alignment: .topLeading)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(chosen ? ForgeColor.food.opacity(0.14) : ForgeColor.fill))
            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(StudioPressStyle())
        .accessibilityAddTraits(chosen ? [.isSelected] : [])
    }

    private var notNowRow: some View {
        let chosen = eating == nil
        return Button { withAnimation(.snappy) { eating = nil } } label: {
            HStack(spacing: 12) {
                Image(systemName: "fork.knife")
                    .font(.system(.subheadline, weight: .semibold))
                    .foregroundStyle(ForgeColor.secondary)
                    .frame(width: 32)
                    .accessibilityHidden(true)
                Text(PlanBoardText.notNow)
                    .font(.system(.subheadline, weight: .semibold))
                    .foregroundStyle(ForgeColor.text)
                Spacer(minLength: 0)
                if chosen {
                    Image(systemName: "checkmark")
                        .font(.system(.subheadline, weight: .semibold))
                        .foregroundStyle(ForgeColor.secondary)
                        .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(ForgeColor.fill))
            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(StudioPressStyle())
        .accessibilityAddTraits(chosen ? [.isSelected] : [])
    }
}
#endif
