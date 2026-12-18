#if os(iOS)
import SwiftUI
import UIKit
import StrandCore
import WhoopStore

/// The add sheet: search, recent, favourites and own foods, a cart that is checked before anything is saved, a
/// quick calorie entry, the barcode scanner and, with the coach on, describing a meal.
struct FoodAddSheet: View {
    let model: ForgeFoodModel
    /// The meal whose plus opened the sheet: everything added then joins it.
    var slot: FoodAddSlot? = nil

    @EnvironmentObject private var repo: Repository
    @EnvironmentObject private var coach: AICoachEngine
    @Environment(\.dismiss) private var dismiss
    @AppStorage(FoodProductDataPrefs.modeKey) private var modeRaw = FoodProductDataMode.none.rawValue
    @AppStorage(CoachFeaturePrefs.enabledKey) private var coachFeatureEnabled = false
    @State private var search = FoodSearchModel()
    @State private var cart: [FoodCartLine] = []
    @State private var portionFor: FoodItem?
    @State private var showQuick = false
    @State private var showScan = false
    @State private var showDescribe = false
    @State private var showProductData = false
    @State private var meal: FoodLog.MealKind?
    @State private var time = Date.now
    @State private var saving = false
    @State private var quickAdded = 0
    @State private var mealEditor: FoodMealEditor.Target?
    @State private var namingCart = false
    @State private var cartName = ""
    @State private var keptCart = 0
    /// Text pasted from a chat app, shown in the food block preview.
    @State private var pastedBlock: PastedText?
    @State private var copiedTemplate = 0
    @State private var editingPot: FoodRecipe?

    private var mode: FoodProductDataMode { FoodProductDataMode(rawValue: modeRaw) ?? .none }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    FoodAddActions(coachOn: coachFeatureEnabled, scan: openScan, quick: openQuick, describe: openDescribe)
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets())
                }
                if search.query.isEmpty {
                    chatSection
                    if !model.pots.isEmpty { potsSection }
                    favouritesSection
                    FoodListSection(title: String(localized: "Recent"), items: search.recents.filter { !model.favouriteIds.contains($0.id) },
                                    empty: String(localized: "What you log shows up here."), lastGrams: search.lastGrams,
                                    favouriteIds: model.favouriteIds, onPick: pick, onFavourite: favourite, onQuickAdd: quickAdd)
                    if !search.mine.isEmpty {
                        Section {
                            NavigationLink {
                                mineList
                            } label: {
                                LabeledContent("My foods", value: "\(search.mine.count)")
                                    .font(ForgeFont.cardTitle).proCaps()
                            }
                        } footer: {
                            Text("Foods you scan or type in, and your recipes.")
                        }
                    }
                    if mode == .none {
                        Section {
                            Button(action: openProductData) {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("Find branded products too").font(.headline).foregroundStyle(ForgeColor.text)
                                    Text("Choose online search or a download for your country. Until then Forge searches the German Nutrient Database and your own foods, offline.")
                                        .font(.footnote).foregroundStyle(ForgeColor.secondary)
                                }
                            }
                        }
                    }
                } else {
                    FoodListSection(items: search.local, empty: nil, lastGrams: search.lastGrams,
                                    favouriteIds: model.favouriteIds, onPick: pick, onFavourite: favourite, onQuickAdd: quickAdd)
                    if mode == .online {
                        Section("Open Food Facts") {
                            if search.onlineFailed {
                                Text("Online search is not reachable right now.").font(.footnote).foregroundStyle(ForgeColor.secondary)
                            }
                            ForEach(search.online) { item in
                                FoodItemRow(item: item, lastGrams: nil, isFavourite: model.favouriteIds.contains(item.id),
                                            onPick: pick, onFavourite: favourite, onQuickAdd: quickAdd)
                            }
                        }
                    }
                }
            }
            .overlay {
                if !search.query.isEmpty && search.searched && search.local.isEmpty && search.online.isEmpty {
                    ContentUnavailableView.search
                }
            }
            .searchable(text: $search.query, placement: .navigationBarDrawer(displayMode: .always), prompt: Text("Search foods"))
            .navigationTitle(slot.map { Text(FoodText.meal($0.kind)) } ?? Text("Add food"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close", action: close) } }
            .safeAreaInset(edge: .bottom) {
                if !cart.isEmpty {
                    FoodCartBar(cart: $cart, meal: $meal, time: $time, saving: saving, add: addCart, saveAsMeal: nameCart,
                                overGoal: overGoal)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(.smooth, value: cart.isEmpty)
            .sensoryFeedback(.increase, trigger: quickAdded)
            .sensoryFeedback(.success, trigger: keptCart)
            .sheet(item: $mealEditor) { FoodMealEditor(model: model, target: $0).environmentObject(repo) }
            .alert("Save as meal", isPresented: $namingCart) {
                TextField("Name", text: $cartName)
                Button("Cancel", role: .cancel) {}
                Button("Save", action: keepCart)
            } message: {
                Text("Each food keeps its own values. The cart stays, so you can still add it now.")
            }
            .task(id: search.query) { await search.run(repo: repo, online: mode == .online) }
            .onAppear {
                time = startTime
                meal = slot?.mark
            }
            .task { await search.loadLists(repo: repo) }
            .sheet(item: $portionFor) { item in
                FoodPortionSheet(item: item, model: model, lastGrams: search.lastGrams[item.id], add: addLine)
            }
            .sheet(isPresented: $showQuick) {
                FoodQuickSheet(at: startTime, save: saveQuick)
            }
            .fullScreenCover(isPresented: $showScan) {
                FoodScanView(found: scanned).environmentObject(repo)
            }
            .sheet(isPresented: $showDescribe) {
                FoodDescribeSheet(add: addLines).environmentObject(repo).environmentObject(coach)
            }
            .sheet(isPresented: $showProductData) { FoodDataSettingsView().environmentObject(repo) }
            .sheet(item: $pastedBlock) { pasted in
                FoodBlockPreviewSheet(model: model, text: pasted.text).environmentObject(repo)
            }
            .sensoryFeedback(.success, trigger: copiedTemplate)
            .sheet(item: $editingPot) { FoodPotEditSheet(pot: $0, model: model).environmentObject(repo) }
        }
        // One tint wherever the sheet is opened from: Today's stack and Health's tint their bars differently.
        .tint(ForgeColor.accent)
    }

    /// Food from a cooking chat (plan "Topf aus Zutaten", Q1 and Q2): the template to give the AI app, and the paste
    /// of the block it writes back, which opens the preview.
    @ViewBuilder private var chatSection: some View {
        Section {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Copied block").font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.text)
                    Text("Copied in ChatGPT, Claude or Gemini").font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                }
                Spacer(minLength: 8)
                // The system's paste control: it reads the clipboard without asking "Allow Paste?" each time. iOS
                // draws it and ignores a smaller control size, so it stays the one filled button of the section.
                PasteButton(payloadType: String.self) { strings in
                    guard let text = strings.first, !text.isEmpty else { return }
                    Task { @MainActor in pastedBlock = PastedText(text: text) }
                }
                .labelStyle(.titleOnly)
                .buttonBorderShape(.capsule)
                .tint(ForgeColor.food)
            }
            // A text action without an icon, so both rows of the card start on the same line.
            Button("Copy the template for your AI app", action: copyTemplate)
                .font(ForgeFont.body)
                .foregroundStyle(ForgeColor.food)
        } header: {
            Text("From an AI chat")
        } footer: {
            Text("Give the template to your AI app while you plan a meal. It writes a block back with every ingredient, you check it here, and each ingredient is logged on its own")
        }
    }

    /// Pots of meal prep: one tap logs a portion (or half of one) as its share of every ingredient.
    @ViewBuilder private var potsSection: some View {
        Section {
            ForEach(model.pots, id: \.id) { pot in
                FoodPotRow(pot: pot,
                           log: { servings in logPortion(pot, servings) },
                           refill: { Task { await model.refill(pot, repo: repo) } },
                           edit: { editingPot = pot },
                           remove: { Task { await model.deletePot(pot, repo: repo) } })
            }
        } header: {
            Text("Pots")
        }
    }

    /// Kept meals and starred foods together, above everything else: what is eaten again and again sits first.
    @ViewBuilder private var favouritesSection: some View {
        Section {
            if model.savedMeals.isEmpty && model.favouriteFoods.isEmpty {
                Text("Star a food, build a meal, or keep one from its menu on the Food page, to find it here.")
                    .font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
            }
            ForEach(model.savedMeals) { meal in
                FoodSavedMealRow(meal: meal, log: logMeal, edit: editMeal, remove: removeMeal)
            }
            ForEach(model.favouriteFoods) { item in
                FoodItemRow(item: item, lastGrams: search.lastGrams[item.id] ?? model.lastGrams[item.id], isFavourite: true,
                            onPick: pick, onFavourite: favourite, onQuickAdd: quickAdd)
            }
            Button("Build a meal", systemImage: "plus.square.on.square", action: buildMeal)
                .font(ForgeFont.cardTitle).proCaps()
                .foregroundStyle(ForgeColor.food)
        } header: {
            Text("Favourites")
        }
    }

    private var mineList: some View {
        List {
            FoodListSection(items: search.mine, empty: nil, lastGrams: search.lastGrams, favouriteIds: model.favouriteIds,
                            onPick: pick, onFavourite: favourite, onQuickAdd: quickAdd)
        }
        .navigationTitle("My foods")
        .navigationBarTitleDisplayMode(.inline)
    }

    // MARK: Actions

    private var startTime: Date { slot?.at ?? model.defaultTime() }
    private func copyTemplate() {
        UIPasteboard.general.string = FoodBlockFormat.template(language: Locale.current.language.languageCode?.identifier ?? "en")
        copiedTemplate += 1
    }
    /// A portion of a pot is logged at once, at the sheet's time and meal; the sheet closes unless the cart holds more.
    private func logPortion(_ pot: FoodRecipe, _ servings: Double) {
        Task {
            guard await model.logPortion(of: pot, servings: servings, at: time, meal: meal ?? slot?.mark, repo: repo) else { return }
            if cart.isEmpty { dismiss() }
        }
    }
    private func close() { dismiss() }
    private func openProductData() { showProductData = true }
    private func openScan() { showScan = true }
    private func openQuick() { showQuick = true }
    private func openDescribe() { showDescribe = true }
    private func pick(_ item: FoodItem) { portionFor = item }
    private func addLine(_ line: FoodCartLine) { cart.append(line) }
    private func addLines(_ lines: [FoodCartLine]) { cart.append(contentsOf: lines) }
    private func quickAdd(_ item: FoodItem, _ grams: Double) {
        cart.append(FoodItemRow.quickLine(item, grams))
        quickAdded += 1
    }

    /// A kept meal is logged at once; the sheet closes unless the cart still holds something to add.
    private func logMeal(_ meal: FoodSavedMeal) {
        Task {
            guard await model.logSavedMeal(meal, slot: slot, repo: repo) else { return }
            if cart.isEmpty { dismiss() }
        }
    }

    /// The warning while logging: only while losing weight, with the switch on, when the cart takes the day more than
    /// 20 % over its goal.
    private var overGoal: (dayKcal: Double, goalKcal: Double)? {
        let cartDay = Repository.localDayKey(time)
        guard FoodReminders.warnOn, let goal = model.calories(for: cartDay)?.kcal else { return nil }
        let adding = NutrientAmounts.sum(cart.map(\.totals))[.energyKcal] ?? 0
        let before = cartDay == model.day ? model.eatenKcal : 0
        return FoodGoalState.overWarning(dayKcal: before, adding: adding, goalKcal: goal, losing: model.losingWeight)
            .map { ($0, goal) }
    }

    private func removeMeal(_ meal: FoodSavedMeal) { Task { await model.deleteMeal(meal, repo: repo) } }
    private func editMeal(_ meal: FoodSavedMeal) { mealEditor = .edit(meal) }
    private func buildMeal() { mealEditor = .new }
    private func nameCart() {
        cartName = FoodText.meal(meal ?? FoodLog.MealKind.around(time))
        namingCart = true
    }
    private func keepCart() {
        let name = cartName
        let lines = cart
        Task { if await model.saveMeal(name: name, cart: lines, repo: repo) { keptCart += 1 } }
    }

    private func scanned(_ item: FoodItem) {
        showScan = false
        portionFor = item
        Task { await search.loadLists(repo: repo) }
    }

    private func favourite(_ item: FoodItem, _ on: Bool) {
        Task { await model.setFavourite(item, on: on, repo: repo); await search.loadLists(repo: repo) }
    }

    private func saveQuick(_ quick: FoodQuickEntry) {
        var entry = quick
        entry.meal = slot?.mark
        Task { if await model.quick(entry, repo: repo) { dismiss() } }
    }

    private func addCart() {
        saving = true
        Task {
            let done = await model.log(cart, at: time, meal: meal, repo: repo, coach: coach)
            saving = false
            if done { dismiss() }
        }
    }
}
/// Pasted text, so the preview sheet can be presented as an item.
struct PastedText: Identifiable {
    let id = UUID()
    let text: String
}

/// One pot in the add sheet: its name, the portions left of all, and logging one or half a portion.
struct FoodPotRow: View {
    let pot: FoodRecipe
    let log: (Double) -> Void
    let refill: () -> Void
    let edit: () -> Void
    let remove: () -> Void

    private var left: Double { FoodPot.left(in: pot) }

    /// The row opens the pot's menu; the capsule logs one portion in one tap, like a favourite's quick add.
    var body: some View {
        HStack(spacing: 12) {
            Menu {
                Button("Log one portion", systemImage: "plus") { log(1) }
                Button("Log half a portion", systemImage: "circle.lefthalf.filled") { log(0.5) }
                Button("Cooked again", systemImage: "arrow.counterclockwise", action: refill)
                Button("Change pot", systemImage: "pencil", action: edit)
                Button("Delete pot", systemImage: "trash", role: .destructive, action: remove)
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(pot.name).font(ForgeFont.cardTitle).proCaps().foregroundStyle(ForgeColor.text).lineLimit(2)
                    Text("\(FoodPortionText.servings(left)) of \(FoodPortionText.servings(pot.servings)) portions left")
                        .font(ForgeFont.caption).monospacedDigit().foregroundStyle(ForgeColor.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            Button { log(1) } label: {
                HStack(spacing: 4) {
                    Text("1 portion")
                    Image(systemName: "plus").fontWeight(.bold)
                }
                .font(ForgeFont.caption.weight(.semibold))
                .foregroundStyle(ForgeColor.food)
                .padding(.horizontal, 12)
                .frame(minHeight: 32)
                .background(ForgeColor.fill, in: .capsule)
                .frame(minHeight: 44)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("Log a portion of \(pot.name)"))
        }
    }
}
#endif
