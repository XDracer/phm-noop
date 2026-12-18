#if os(iOS)
import SwiftUI
import StrandCore
import WhoopStore

/// One meal: its name, time and calories, a menu for the whole meal, and its entries.
struct FoodMealCard: View {
    let meal: FoodLog.Meal
    var picture: FoodMealPicture.Source? = nil
    let onEdit: (FoodLogEntry) -> Void
    let onCopy: ([FoodLogEntry]) -> Void
    let onRecipe: ([FoodLogEntry]) -> Void
    /// Keeps the meal as a favourite, to log it again in one tap.
    var onKeep: (([FoodLogEntry]) -> Void)? = nil
    let onDelete: ([FoodLogEntry]) -> Void
    /// Adds a food to this meal.
    let onAdd: () -> Void
    /// Pot names by recipe id, so a pot portion shows as one dish under its pot's name (N4).
    var potNames: [String: String] = [:]
    /// The hidden single plates' recipe ids and what keeps one ("Save as dish").
    var keepableDishes: Set<String> = []
    var onKeepDish: (([FoodLogEntry]) -> Void)? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let picture {
                FoodMealPicture(source: picture).padding(.bottom, 12)
            }
            HStack(alignment: .center, spacing: 8) {
                Text(FoodText.meal(meal.kind)).font(ForgeFont.cardTitle).proCaps().foregroundStyle(ForgeColor.text)
                Text(meal.start, format: .dateTime.hour().minute()).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                Spacer()
                Text("\(FoodText.kcal(meal.totals[.energyKcal])) kcal").font(.subheadline).foregroundStyle(ForgeColor.secondary)
                Button("Add food", systemImage: "plus", action: onAdd)
                    .labelStyle(.iconOnly)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(ForgeColor.nutritionInk)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(.rect)
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text(verbatim: "\(String(localized: "Add food")), \(FoodText.meal(meal.kind))"))
                Menu("Meal actions", systemImage: "ellipsis.circle") {
                    if onKeep != nil, meal.entries.contains(where: { $0.grams != nil }) {
                        Button("Keep as favourite", systemImage: "star", action: keepMeal)
                    }
                    Button("Copy to other days", systemImage: "doc.on.doc", action: copyMeal)
                    if meal.entries.contains(where: { $0.grams != nil }) {
                        Button("Save as recipe", systemImage: "book.closed", action: recipeMeal)
                    }
                    Button("Delete meal", systemImage: "trash", role: .destructive, action: deleteMeal)
                }
                .labelStyle(.iconOnly)
                .foregroundStyle(ForgeColor.secondary)
                .frame(minWidth: 44, minHeight: 44)
            }
            ForEach(FoodLog.dishes(meal.entries)) { dish in
                Divider()
                if dish.portionId != nil {
                    FoodPortionRow(dish: dish, name: dish.recipeId.flatMap { potNames[$0] }, onEdit: onEdit,
                                   onCopy: onCopy, onDelete: onDelete,
                                   onSaveDish: dish.recipeId.map(keepableDishes.contains) == true
                                       ? onKeepDish.map { keep in { keep(dish.entries) } } : nil)
                } else if let entry = dish.entries.first {
                    FoodEntryRow(entry: entry, onEdit: onEdit, onCopy: { onCopy([$0]) }, onDelete: { onDelete([$0]) })
                }
            }
        }
        .forgeCard()
    }

    private func copyMeal() { onCopy(meal.entries) }
    private func recipeMeal() { onRecipe(meal.entries) }
    private func keepMeal() { onKeep?(meal.entries) }
    private func deleteMeal() { onDelete(meal.entries) }
}
/// A portion from a pot: one dish, named after the pot, with its ingredients folded under it. Copying or deleting
/// it takes the whole portion; a tap on an ingredient edits only that one in this portion.
struct FoodPortionRow: View {
    let dish: FoodLog.Dish
    let name: String?
    let onEdit: (FoodLogEntry) -> Void
    let onCopy: ([FoodLogEntry]) -> Void
    let onDelete: ([FoodLogEntry]) -> Void
    /// Keeps a single plate's dish; nil for a pot portion.
    var onSaveDish: (() -> Void)? = nil
    @State private var expanded = false

    var body: some View {
        VStack(spacing: 0) {
            Button {
                withAnimation(.easeOut(duration: 0.2)) { expanded.toggle() }
            } label: {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(name ?? String(localized: "Portion from a pot")).font(.body).foregroundStyle(ForgeColor.text).lineLimit(2)
                        // The fold mark sits by the count, so the calories stay in the column of every other row.
                        HStack(spacing: 4) {
                            Text("\(dish.entries.count) ingredients")
                            Image(systemName: "chevron.down")
                                .font(.caption2.weight(.semibold))
                                .rotationEffect(.degrees(expanded ? 180 : 0))
                        }
                        .font(.footnote).foregroundStyle(ForgeColor.secondary)
                    }
                    Spacer(minLength: 8)
                    Text(FoodText.kcal(dish.totals[.energyKcal])).font(ForgeFont.rounded(17, .medium)).monospacedDigit()
                        .foregroundStyle(ForgeColor.text)
                }
                .padding(.vertical, 12)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityValue(Text(expanded ? "Expanded" : "Collapsed"))
            .contextMenu {
                if let onSaveDish {
                    Button("Save as dish", systemImage: "book.closed", action: onSaveDish)
                }
                Button("Copy to other days", systemImage: "doc.on.doc") { onCopy(dish.entries) }
                Button("Delete portion", systemImage: "trash", role: .destructive) { onDelete(dish.entries) }
            }
            if expanded {
                // Set in by one step, with the same rows and hairlines as the meal, so the ingredients read as parts
                // of the dish and not as meals of their own.
                ForEach(dish.entries) { entry in
                    Divider().padding(.leading, 16)
                    FoodEntryRow(entry: entry, onEdit: onEdit, onCopy: { _ in onCopy(dish.entries) },
                                 onDelete: { _ in onDelete(dish.entries) })
                        .padding(.leading, 16)
                }
            }
        }
    }
}
#endif
