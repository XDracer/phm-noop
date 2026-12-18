#if os(iOS)
import SwiftUI
import StrandCore
import WhoopStore

/// The preview of a food block from a cooking chat (plan "Topf aus Zutaten", Q10 and Q11): every line with its
/// colour, the food it matched and its amount, every nutrient for the portion and for the whole pot, and how many
/// portions are eaten now. A red line is never logged: the wearer chooses a food, keeps the chat's values, or leaves
/// the line out first. With the switch on, a text of one block whose every line is sure is logged without stopping
/// here. The text arrives by paste, the shortcut or (later) the agent bridge; all go through
/// `FoodBlockImport.preview`.
struct FoodBlockPreviewSheet: View {
    let model: ForgeFoodModel
    let text: String

    @EnvironmentObject private var repo: Repository
    @Environment(\.dismiss) private var dismiss
    @AppStorage(FoodBlockImport.skipPreviewKey) private var skipPreview = false
    @State private var preview: FoodBlockPreview?
    @State private var blocks: [FoodBlockPreview.Block] = []
    @State private var chosen = 0
    @State private var servings = 1.0
    @State private var loading = true
    @State private var saving = false
    @State private var amountFor: AmountTarget?
    @State private var amountText = ""
    @State private var logged = 0
    @State private var nutrientsOpen = false

    /// A line waiting for its amount in grams, with the food chosen for it.
    private struct AmountTarget: Identifiable {
        let index: Int
        let item: FoodItem
        var id: String { "\(index):\(item.id)" }
    }

    private var block: FoodBlockPreview.Block? { blocks.indices.contains(chosen) ? blocks[chosen] : nil }

    var body: some View {
        NavigationStack {
            List {
                if loading {
                    ProgressView().frame(maxWidth: .infinity)
                } else if let block {
                    if blocks.count > 1 { choiceSection }
                    headerSection(block)
                    linesSection(block)
                    portionSection(block)
                    nutrientsSection(block)
                    Section {
                        Toggle("Log sure blocks without a preview", isOn: $skipPreview)
                    } footer: {
                        Text("Only a text with one block whose every line is green is logged right away.")
                    }
                } else {
                    ContentUnavailableView("No food block found", systemImage: "doc.text.magnifyingglass",
                                           description: Text("Ask your AI app for the NOOP food block, copy it and paste it here."))
                }
            }
            .navigationTitle("Preview")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel", action: close) }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Log it", action: logBlock).disabled(!(block?.loggable ?? false) || saving)
                }
            }
            .alert("Amount in grams", isPresented: amountShown) {
                TextField("Grams", text: $amountText).keyboardType(.decimalPad)
                Button("Cancel", role: .cancel) { amountFor = nil }
                Button("Use", action: useAmount)
            } message: {
                Text("Pieces and spoons are never guessed. Enter what the line weighed.")
            }
            .sensoryFeedback(.success, trigger: logged)
            .task { await load() }
        }
        .tint(ForgeColor.accent)
    }

    // MARK: Sections

    private var choiceSection: some View {
        Section {
            Picker("Block", selection: $chosen) {
                ForEach(blocks.indices, id: \.self) { index in
                    Text(blocks[index].block.name.isEmpty ? String(localized: "Block \(index + 1)") : blocks[index].block.name)
                        .tag(index)
                }
            }
        } footer: {
            Text("The text holds more than one block. The last one is chosen, since a chat writes its correction last.")
        }
    }

    /// The one moment of the sheet: what is eaten now, in the ring colours of the Food page, before any detail.
    private func headerSection(_ block: FoodBlockPreview.Block) -> some View {
        let portion = block.portionTotals.scaled(toGrams: 100 * servings)
        return Section {
            VStack(alignment: .leading, spacing: 12) {
                // The dish names the card, so the page title can stay short and nothing is cut.
                Text(block.block.name.isEmpty ? String(localized: "Pot") : block.block.name)
                    .font(ForgeFont.cardTitle).proCaps().foregroundStyle(ForgeColor.text)
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(verbatim: FoodText.kcal(portion[.energyKcal] ?? 0))
                        .font(ForgeFont.figure(34)).monospacedDigit().foregroundStyle(ForgeColor.text)
                    Text("kcal").font(ForgeFont.body).foregroundStyle(ForgeColor.secondary)
                }
                Text("\(FoodPortionText.servings(servings)) of \(FoodPortionText.servings(block.block.servings)) portions")
                    .font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                HStack(spacing: 16) {
                    macro(String(localized: "Protein"), portion[.proteinG], ForgeColor.protein)
                    macro(String(localized: "Carbs"), portion[.carbsG], ForgeColor.carbs)
                    macro(String(localized: "Fat"), portion[.fatG], ForgeColor.fat)
                }
            }
            .padding(.vertical, 4)
            .accessibilityElement(children: .combine)
            if let at = block.eatenAt {
                LabeledContent("Eaten", value: Date(timeIntervalSince1970: TimeInterval(at)).formatted(date: .abbreviated, time: .shortened))
            }
            if let meal = block.block.meal {
                LabeledContent("Meal", value: FoodText.meal(meal))
            }
        }
    }

    private func macro(_ name: String, _ grams: Double?, _ tint: Color) -> some View {
        HStack(spacing: 6) {
            Circle().fill(tint).frame(width: 8, height: 8)
            Text(verbatim: name + " " + FoodText.amount(grams ?? 0, .proteinG))
                .font(ForgeFont.caption).monospacedDigit().foregroundStyle(ForgeColor.text)
        }
    }

    private func linesSection(_ block: FoodBlockPreview.Block) -> some View {
        Section {
            ForEach(Array(block.lines.enumerated()), id: \.offset) { index, line in
                Menu {
                    ForEach(([line.item].compactMap { $0 } + line.alternatives).prefix(7), id: \.id) { food in
                        Button(food.name) { choose(food, for: index, line: line) }
                    }
                    if FoodBlockMatch.chatValuesFood(line.line) != nil {
                        Button("Use the chat's values", systemImage: "text.bubble") { useChatValues(index, line: line) }
                    }
                    Button("Leave out", systemImage: "minus.circle", role: .destructive) { leaveOut(index) }
                } label: {
                    FoodBlockLineRow(line: line)
                }
            }
        } header: {
            Text("Ingredients")
        } footer: {
            if block.unresolved > 0 {
                Text("Red lines are not logged until you choose a food or leave them out.")
            } else if block.lines.contains(where: { $0.grams == nil }) {
                // Pieces and spoons are never guessed, so these lines hold the button until they have grams. Other
                // orange lines are named too, so the footer never hides what still needs a look.
                if block.lines.contains(where: { $0.status == .check && $0.grams != nil }) {
                    Text("Tap the lines in pieces or spoons and enter their grams. Check the other orange lines too: the food may differ from what the chat meant")
                } else {
                    Text("Tap the lines in pieces or spoons and enter their grams. Then you can log the pot")
                }
            } else if block.toCheck > 0 {
                Text("Check the orange lines: the food or the amount may differ from what the chat meant.")
            }
        }
    }

    private func portionSection(_ block: FoodBlockPreview.Block) -> some View {
        Section {
            Stepper(value: $servings, in: 0.5...max(0.5, block.block.servings), step: 0.5) {
                LabeledContent("Eaten now", value: FoodPortionText.servings(servings))
            }
        } footer: {
            Text("The pot is saved with the rest, so you can log the other portions later.")
        }
    }

    /// Every nutrient, folded away: the summary above answers the usual question, this answers the exact one.
    private func nutrientsSection(_ block: FoodBlockPreview.Block) -> some View {
        Section {
            DisclosureGroup("All nutrients", isExpanded: $nutrientsOpen) {
                let portion = block.portionTotals.scaled(toGrams: 100 * servings)
                let pot = block.potTotals
                ForEach(FoodNutrient.allCases.filter { (pot[$0] ?? 0) > 0 }, id: \.self) { nutrient in
                    LabeledContent(FoodText.nutrient(nutrient)) {
                        Text("\(FoodText.amount(portion[nutrient] ?? 0, nutrient)) · \(FoodText.amount(pot[nutrient] ?? 0, nutrient))")
                            .monospacedDigit()
                    }
                }
            }
        } footer: {
            // The two columns only exist when the list is open.
            if nutrientsOpen { Text("Eaten now · whole pot") }
        }
    }

    // MARK: Actions

    private var amountShown: Binding<Bool> {
        Binding(get: { amountFor != nil }, set: { if !$0 { amountFor = nil } })
    }

    private func close() { dismiss() }

    private func load() async {
        let read = await model.preview(text: text, repo: repo)
        preview = read
        blocks = read?.blocks ?? []
        chosen = read?.chosen ?? 0
        loading = false
        // The switch: one block, every line sure, logged at once.
        if let read, read.skipsPreview(switchOn: skipPreview), let only = read.blocks.first {
            await save(only)
        }
    }

    private func choose(_ food: FoodItem, for index: Int, line: FoodBlockMatch.Result) {
        if let grams = line.grams {
            resolve(index, food: food, grams: grams)
        } else {
            amountText = ""
            amountFor = AmountTarget(index: index, item: food)
        }
    }

    private func useChatValues(_ index: Int, line: FoodBlockMatch.Result) {
        guard let food = FoodBlockMatch.chatValuesFood(line.line) else { return }
        choose(food, for: index, line: line)
    }

    private func useAmount() {
        guard let target = amountFor,
              let grams = Double(amountText.replacingOccurrences(of: ",", with: ".")), grams > 0 else { return }
        resolve(target.index, food: target.item, grams: grams)
        amountFor = nil
    }

    private func resolve(_ index: Int, food: FoodItem, grams: Double) {
        guard blocks.indices.contains(chosen) else { return }
        blocks[chosen] = blocks[chosen].resolving(index, item: food, grams: grams)
    }

    private func leaveOut(_ index: Int) {
        guard blocks.indices.contains(chosen) else { return }
        blocks[chosen] = blocks[chosen].removing(index)
    }

    private func logBlock() {
        guard let block else { return }
        Task { await save(block) }
    }

    private func save(_ block: FoodBlockPreview.Block) async {
        saving = true
        defer { saving = false }
        guard await model.log(block, servings: min(servings, block.block.servings), repo: repo) else { return }
        logged += 1
        dismiss()
    }
}

/// One block line: its colour, the chat's name, the food it matched and the amount.
private struct FoodBlockLineRow: View {
    let line: FoodBlockMatch.Result

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .foregroundStyle(color)
                .font(.body)
                .frame(width: 24)
                .accessibilityLabel(statusText)
            VStack(alignment: .leading, spacing: 2) {
                Text(line.line.original).font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.text)
                Text(line.item?.name ?? String(localized: "Nothing found"))
                    .font(.footnote).foregroundStyle(ForgeColor.secondary)
                    .lineLimit(2)
            }
            Spacer(minLength: 8)
            Text(amount).font(.subheadline).monospacedDigit().foregroundStyle(ForgeColor.text)
        }
        .contentShape(.rect)
    }

    private var amount: String {
        if let grams = line.grams { return "\(FoodText.grams(grams)) g" }
        if let count = line.line.amount, let word = line.line.pieceWord { return "\(FoodPortionText.number(count)) \(word)" }
        return "–"
    }

    private var symbol: String {
        switch line.status {
        case .sure: return "checkmark.circle.fill"
        case .check: return "exclamationmark.triangle.fill"
        case .unresolved: return "xmark.octagon.fill"
        }
    }

    private var color: Color {
        switch line.status {
        case .sure: return ForgeColor.charge
        case .check: return ForgeColor.effort
        case .unresolved: return ForgeColor.destructive
        }
    }

    private var statusText: String {
        switch line.status {
        case .sure: return String(localized: "Sure")
        case .check: return String(localized: "Check")
        case .unresolved: return String(localized: "Not found")
        }
    }
}

/// Portion counts as the wearer reads them: "1", "½", "4.5".
enum FoodPortionText {
    static func number(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0...2)))
    }

    static func servings(_ value: Double) -> String {
        value == 0.5 ? "½" : number(value)
    }
}
#endif
