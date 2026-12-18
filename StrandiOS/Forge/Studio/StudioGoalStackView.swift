#if os(iOS)
import SwiftUI
import StrandDesign
import StrandTraining

// The goals card of the path (ui-brief.md §6): large tiles by kind to pick from, the picked goals as a stack below
// that is dragged to rank them, the first marked as the one that leads. A conflict between goals shows as one sentence
// under the stack, with the reason a tap away. Up to six goals (`StudioGoalStack.maxGoals`).
//
// Analysis migration required: no.

struct StudioGoalStackView: View {
    @Binding var stack: StudioGoalStack
    /// Opens the details of a goal (date, distance, lifts) when its kind needs them.
    var onDetails: (StudioGoal) -> Void = { _ in }

    @State private var why: StudioGoalConflict?

    @Environment(\.dynamicTypeSize) private var typeSize

    /// Two picture tiles a row; one at the accessibility text sizes, where two would cut their titles off.
    private var columns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: 12), count: typeSize.isAccessibilitySize ? 1 : 2)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            LazyVGrid(columns: columns, spacing: 12) {
                ForEach(StudioGoal.tiles, id: \.self) { t in tile(t) }
            }
            if !stack.isEmpty { picked }
        }
        .sensoryFeedback(.selection, trigger: stack.goals.map(\.id))
        .sheet(item: $why) { conflict in
            StudioConflictSheet(conflict: conflict, goals: stack.goals)
                .presentationDetents([.medium])
        }
    }

    // MARK: Tiles

    private func tile(_ t: StudioGoal.Tile) -> some View {
        let kind = t.kind
        let sample = StudioGoal(kind: kind, family: t.family)
        let rank = StudioGoalStackLogic.rank(t, in: stack)
        let count = StudioGoalStackLogic.count(t, in: stack)
        let full = StudioGoalStackLogic.full(stack)
        let tint = StudioGoalText.tint(sample).color
        let shape = RoundedRectangle(cornerRadius: ForgeRadius.card, style: .continuous)
        let title = StudioGoalText.tileTitle(t)
        return Button {
            // A goal that cannot repeat toggles; one that can (a second race) is added and opened.
            if let goal = StudioGoalStackLogic.tap(t, stack: &stack) { onDetails(goal) }
        } label: {
            // A picture tile: the photo of the kind, a soft fall to dark at the foot so the title reads in both
            // themes, and the goal's rank where a tick would be (the order is the weighting, so the tile says it).
            ZStack(alignment: .bottomLeading) {
                GoalHeroImage(name: StudioGoalText.photo(t))
                LinearGradient(colors: [.black.opacity(0), .black.opacity(0.62)], startPoint: .center, endPoint: .bottom)
                VStack(alignment: .leading, spacing: 4) {
                    Image(systemName: StudioGoalText.symbol(sample))
                        .font(.system(.subheadline, weight: .semibold))
                        .foregroundStyle(.white)
                        .accessibilityHidden(true)
                    Text(title)
                        .font(.system(.subheadline, design: .rounded, weight: .semibold))
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.leading)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(12)
            }
            .aspectRatio(typeSize.isAccessibilitySize ? 16 / 9 : 4 / 3, contentMode: .fit)
            .frame(maxWidth: .infinity)
            .clipShape(shape)
            .overlay(alignment: .topTrailing) {
                if let rank {
                    Text(verbatim: String(rank) + (count > 1 ? "+" : ""))
                        .font(ForgeFont.figure(15))
                        .foregroundStyle(.white)
                        .frame(minWidth: 28, minHeight: 28)
                        .background(Circle().fill(tint))
                        .padding(8)
                        .transition(.scale.combined(with: .opacity))
                        .accessibilityHidden(true)
                }
            }
            .overlay { if rank != nil { shape.strokeBorder(tint, lineWidth: 3) } }
            .contentShape(shape)
            .animation(.spring(duration: 0.3), value: rank)
        }
        .buttonStyle(StudioPressStyle())
        .disabled(full && count == 0)
        .opacity(full && count == 0 ? 0.45 : 1)
        .accessibilityLabel(title)
        .accessibilityValue(rank.map { String(localized: "Rank \($0)") } ?? "")
        .accessibilityAddTraits(count > 0 ? .isSelected : [])
        .accessibilityHint(count > 0 && t.toggles
            ? String(localized: "Removes this goal") : String(localized: "Adds this goal"))
    }

    // MARK: The stack

    private var picked: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(String(localized: "Your goals, most important first"))
                .font(ForgeFont.section).proCaps()
                .foregroundStyle(ForgeColor.text)
            Text(String(localized: "Drag to change the order. The first goal decides the phases; the others get at least what keeps them."))
                .font(ForgeFont.caption)
                .foregroundStyle(ForgeColor.secondary)
            List {
                ForEach(Array(stack.goals.enumerated()), id: \.element.id) { index, goal in
                    stackRow(goal, rank: index + 1)
                        .listRowBackground(ForgeColor.card)
                }
                .onMove { from, to in
                    guard let source = from.first else { return }
                    StudioGoalStackLogic.move(&stack, from: source, to: to)
                }
                .onDelete { offsets in
                    for index in offsets.sorted(by: >) { stack.remove(id: stack.goals[index].id) }
                }
            }
            .listStyle(.plain)
            .environment(\.editMode, .constant(.active))
            .scrollDisabled(true)
            // A plain list sizes itself only by scrolling; the rows are counted at a height that holds two lines.
            .frame(height: CGFloat(stack.goals.count) * (typeSize.isAccessibilitySize ? 120 : 68))
            .clipShape(RoundedRectangle(cornerRadius: ForgeRadius.card, style: .continuous))
            if let conflict = stack.intrinsicConflicts().first {
                Button { why = conflict } label: {
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: "exclamationmark.circle")
                            .foregroundStyle(ForgeColor.effort)
                        Text(StudioConflictText.sentence(conflict, goals: stack.goals))
                            .font(ForgeFont.caption)
                            .foregroundStyle(ForgeColor.text)
                            .multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                        Text(String(localized: "Why"))
                            .font(.system(.caption, weight: .semibold))
                            .foregroundStyle(ForgeColor.trainingAccent)
                    }
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func stackRow(_ goal: StudioGoal, rank: Int) -> some View {
        HStack(spacing: 12) {
            Text("\(rank)")
                .font(ForgeFont.figure(17))
                .foregroundStyle(rank == 1 ? ForgeColor.text : ForgeColor.secondary)
                .frame(width: 20)
            Image(systemName: StudioGoalText.symbol(goal))
                .foregroundStyle(StudioGoalText.tint(goal).color)
                .frame(width: 24)
            VStack(alignment: .leading, spacing: 1) {
                Text(StudioGoalText.title(goal))
                    .font(.system(.callout, weight: .semibold))
                    .foregroundStyle(ForgeColor.text)
                if let detail = StudioGoalNeeds.detailLine(goal) {
                    Text(detail).font(.system(.caption)).foregroundStyle(ForgeColor.secondary)
                }
            }
            Spacer(minLength: 4)
            if rank == 1 {
                Text(String(localized: "Leads"))
                    .font(.system(.caption2, weight: .semibold))
                    .padding(.horizontal, 8).padding(.vertical, 3)
                    .background(Capsule().fill(StudioGoalText.tint(goal).color.opacity(ForgeOpacity.band)))
            }
            if StudioGoalNeeds.details(goal.kind) {
                Button { onDetails(goal) } label: {
                    Image(systemName: "slider.horizontal.3").foregroundStyle(ForgeColor.secondary)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(String(localized: "Details"))
            }
        }
        .frame(minHeight: 44)
        .accessibilityElement(children: .combine)
    }
}

/// The reason behind a conflict, in a few sentences.
struct StudioConflictSheet: View {
    let conflict: StudioGoalConflict
    let goals: [StudioGoal]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(StudioConflictText.sentence(conflict, goals: goals))
                .font(ForgeFont.headerTitle)
                .foregroundStyle(ForgeColor.text)
            Text(StudioConflictText.why(conflict.code))
                .font(.system(.body))
                .foregroundStyle(ForgeColor.secondary)
            Spacer(minLength: 0)
        }
        .padding(24)
    }
}

extension StudioGoalConflict: @retroactive Identifiable {
    public var id: String { code.rawValue + goalIds.joined(separator: ",") }
}
#endif
