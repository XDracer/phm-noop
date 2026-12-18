#if os(iOS)
import SwiftUI
import PhotosUI
import StrandDesign
import StrandAnalytics
import StrandCore
import WhoopStore

/// What the redesign's Log sheet can open. The shell maps each to a screen that already exists, so the
/// sheet only gathers the entry points that were spread over the quick-action menu, Today and More.
enum ForgeLogChoice: Hashable {
    case coachWrite, coachSpeak
    /// A photo for the coach to read (PNG, base64), when the provider can read one.
    case coachPhoto(String)
    case workout, weight, journal, drink, energy, sleep, labMarkers, breathe, liveHeartRate
    /// A live session now, or back to the one running; `workout` adds one that already happened.
    case startWorkout
    /// The wearer's own day status: active, sick, injured or on a break.
    case status
}

/// The redesign's "Log" sheet: the last entry again on top, a water counter when water is tracked, logging
/// through the coach (when it is on), then the direct forms as round symbols.
struct ForgeLogSheet: View {
    let onPick: (ForgeLogChoice) -> Void
    /// Whether the coach's provider can read a photo; the Photo button only shows when it can.
    var acceptsPhotos = false
    @EnvironmentObject private var repo: Repository
    @State private var photoItem: PhotosPickerItem?
    @AppStorage(CoachFeaturePrefs.enabledKey) private var coachFeatureEnabled = false
    /// The id of the entry picked last, so the next open offers it again first.
    @AppStorage("forge.logSheet.lastItem") private var lastItemID = ""
    @AppStorage(HydrationStore.enabledKey) private var hydrationEnabled = false
    @State private var waterML: Double?
    /// The journal's one-tap sets ("Morning": creatine, magnesium): one tap enters all of them for today, now.
    @State private var stacks: [JournalStack] = []
    @State private var appliedStack: String?

    private struct Item: Identifiable {
        /// Stable across languages: the title is translated, this is what the sheet remembers.
        let id: String
        let choice: ForgeLogChoice
        let title: String
        let systemImage: String
        /// The entry's own colour, as the measure it logs is drawn elsewhere in the app.
        var tint: Color = ForgeColor.accent
    }

    /// The prototype's order. Blood pressure and biomarkers open the lab book (blood pressure is one of its
    /// paired markers); mood and medication open the journal, where both are logged.
    private var direct: [Item] {
        [
            Item(id: "startWorkout", choice: .startWorkout, title: String(localized: "Start workout"), systemImage: "figure.run", tint: ForgeColor.effort),
            Item(id: "workout", choice: .workout, title: String(localized: "Add workout"), systemImage: "figure.walk", tint: ForgeColor.effort),
            Item(id: "weight", choice: .weight, title: String(localized: "Weight"), systemImage: "figure.stand", tint: .pink),
            Item(id: "status", choice: .status, title: String(localized: "Status"), systemImage: "bolt.fill", tint: ForgeColor.charge),
            Item(id: "journal", choice: .journal, title: String(localized: "Journal"), systemImage: "book.fill", tint: .brown),
            Item(id: "drink", choice: .drink, title: String(localized: "Drink"), systemImage: "drop.fill", tint: StrandPalette.metricCyan),
            Item(id: "food", choice: .energy, title: String(localized: "Food"), systemImage: "fork.knife", tint: .orange),
            Item(id: "sleep", choice: .sleep, title: String(localized: "Sleep"), systemImage: "moon.fill", tint: ForgeColor.rest),
            Item(id: "bloodPressure", choice: .labMarkers, title: String(localized: "Blood pressure"), systemImage: "drop.fill", tint: .red),
            Item(id: "mood", choice: .journal, title: String(localized: "Mood"), systemImage: "face.smiling.inverse", tint: .yellow),
            Item(id: "records", choice: .labMarkers, title: String(localized: "Health records"), systemImage: "flask.fill", tint: .purple),
            Item(id: "medication", choice: .journal, title: String(localized: "Medication"), systemImage: "cross.case.fill", tint: .mint),
            Item(id: "breathe", choice: .breathe, title: String(localized: "Breathe"), systemImage: "wind", tint: .teal),
            Item(id: "liveHR", choice: .liveHeartRate, title: String(localized: "Live heart rate"), systemImage: "heart.fill", tint: StrandPalette.metricRose),
        ]
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let last = direct.first(where: { $0.id == lastItemID }) {
                    againRow(last)
                }
                if hydrationEnabled { waterCounter }
                if coachFeatureEnabled {
                    Text("Log with the coach").font(ForgeFont.section).proCaps().foregroundStyle(ForgeColor.text).legibleOnPhoto()
                    HStack(spacing: 0) {
                        coachButton(.coachWrite, "Write", "bubble.left.fill")
                        coachButton(.coachSpeak, "Speak", "mic.fill")
                        if acceptsPhotos {
                            PhotosPicker(selection: $photoItem, matching: .images) {
                                coachIcon("Photo", "camera.fill")
                            }
                            .buttonStyle(.plain)
                            .frame(maxWidth: .infinity)
                        }
                    }
                    Rectangle().fill(ForgeColor.separator).frame(height: 0.5).padding(.vertical, 2)
                }
                if !stacks.isEmpty {
                    Text("Your sets").font(ForgeFont.section).proCaps().foregroundStyle(ForgeColor.text).legibleOnPhoto()
                    FlowRows(spacing: 8) {
                        ForEach(stacks, id: \.id) { stack in
                            Button { Task { await apply(stack) } } label: {
                                HStack(spacing: 8) {
                                    Image(systemName: appliedStack == stack.id ? "checkmark.circle.fill" : "square.stack.fill")
                                        .font(.system(.subheadline, weight: .semibold))
                                        .foregroundStyle(ForgeColor.accent)
                                    Text(verbatim: stack.name)
                                        .font(.system(.callout, weight: .medium))
                                        .foregroundStyle(ForgeColor.text)
                                }
                                .padding(.horizontal, 14)
                                .frame(minHeight: 40)
                                .background(Capsule().fill(ForgeColor.fill))
                            }
                            .buttonStyle(.plain)
                            .disabled(appliedStack == stack.id)
                        }
                    }
                }
                Text("Log yourself").font(ForgeFont.section).proCaps().foregroundStyle(ForgeColor.text).legibleOnPhoto()
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8, alignment: .top), count: 4),
                          spacing: 16) {
                    ForEach(direct) { item in
                        Button { pick(item) } label: {
                            VStack(spacing: 6) {
                                Image(systemName: item.systemImage)
                                    .font(.system(.title3, weight: .semibold))
                                    .foregroundStyle(item.tint)
                                    .frame(width: 56, height: 56)
                                    .background(Circle().fill(item.tint.opacity(0.14)))
                                Text(item.title)
                                    .font(.system(.caption, weight: .medium))
                                    .foregroundStyle(ForgeColor.text)
                                    .multilineTextAlignment(.center)
                                    .lineLimit(2)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .frame(maxWidth: .infinity)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(20)
            .padding(.top, 8)
        }
        .background(ForgeColor.canvas.ignoresSafeArea())
        .onChange(of: photoItem) { _, item in
            Task { await handlePhoto(item) }
        }
        .task { stacks = (try? await repo.storeHandle()?.journalStacks()) ?? [] }
        .task(id: hydrationEnabled) {
            guard hydrationEnabled else { return }
            waterML = await repo.hydrationTotal(day: Repository.localDayKey(Date()))
        }
    }

    /// Enters the set's entries for today at the current time.
    private func apply(_ stack: JournalStack) async {
        guard let store = await repo.storeHandle() else { return }
        let day = JournalBookModel.today
        try? await JournalBook.apply(stack: stack, store: store, day: day, minuteOfDay: JournalBookModel.minuteNow())
        repo.journalWritten(day: day)
        appliedStack = stack.id
    }

    private func pick(_ item: Item) {
        lastItemID = item.id
        onPick(item.choice)
    }

    /// The entry logged last, offered again first: most days a wearer logs the same thing they did before.
    private func againRow(_ item: Item) -> some View {
        Button { pick(item) } label: {
            HStack(spacing: 12) {
                Image(systemName: item.systemImage)
                    .font(.system(.body, weight: .semibold))
                    .foregroundStyle(item.tint)
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(item.tint.opacity(0.14)))
                VStack(alignment: .leading, spacing: 2) {
                    Text("Log again").font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                    Text(item.title).font(.system(.body, weight: .semibold)).foregroundStyle(ForgeColor.text)
                }
                Spacer(minLength: 8)
                Image(systemName: "arrow.clockwise").foregroundStyle(ForgeColor.tertiary)
            }
            .frame(minHeight: 52)
            .forgeCard(radius: ForgeRadius.card, padding: 12)
        }
        .buttonStyle(.plain)
    }

    /// Water counted in place: the day's total and two taps that add a cup or a bottle, the same amounts and
    /// the same store the water page logs through.
    private var waterCounter: some View {
        HStack(spacing: 12) {
            Image(systemName: "drop.fill")
                .font(.system(.body, weight: .semibold))
                .foregroundStyle(StrandPalette.metricCyan)
                .frame(width: 40, height: 40)
                .background(Circle().fill(StrandPalette.metricCyan.opacity(0.14)))
            VStack(alignment: .leading, spacing: 2) {
                Text("Water today").font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                Text(verbatim: Measurement(value: HydrationGoal.litres(fromML: waterML ?? 0), unit: UnitVolume.liters)
                    .formatted(.measurement(width: .abbreviated, usage: .asProvided,
                                            numberFormatStyle: .number.precision(.fractionLength(1)))
                        .locale(AppLanguage.activeLocale)))
                    .font(.system(.body, weight: .semibold)).monospacedDigit().foregroundStyle(ForgeColor.text)
                    .contentTransition(.numericText())
            }
            Spacer(minLength: 8)
            addWater("+ Cup", ml: HydrationGoal.cupML)
            addWater("+ Bottle", ml: HydrationGoal.bottleML)
        }
        .frame(minHeight: 52)
        .forgeCard(radius: ForgeRadius.card, padding: 12)
    }

    private func addWater(_ title: LocalizedStringKey, ml: Int) -> some View {
        Button {
            Task {
                // Read back the combined total, the figure shown before the tap (imported water included).
                await repo.logHydration(amountMl: ml)
                let total = await repo.hydrationTotal(day: Repository.localDayKey(Date()))
                withAnimation(.smooth) { waterML = total }
            }
        } label: {
            Text(title).font(.system(.subheadline, weight: .semibold))
                .foregroundStyle(StrandPalette.metricCyan)
                .padding(.horizontal, 12).frame(minHeight: 36)
                .background(Capsule().fill(StrandPalette.metricCyan.opacity(0.14)))
        }
        .buttonStyle(.plain)
    }

    private func coachButton(_ choice: ForgeLogChoice, _ title: LocalizedStringKey, _ image: String) -> some View {
        Button { onPick(choice) } label: { coachIcon(title, image) }
            .buttonStyle(.plain)
            .frame(maxWidth: .infinity)
    }

    private func coachIcon(_ title: LocalizedStringKey, _ image: String) -> some View {
        VStack(spacing: 8) {
            Image(systemName: image)
                .font(.system(.title3, weight: .semibold))
                .foregroundStyle(ForgeColor.accent)
                .frame(width: 60, height: 60)
                .background(Circle().fill(ForgeColor.fill))
            Text(title).font(.system(.subheadline, weight: .semibold)).foregroundStyle(ForgeColor.text)
        }
    }

    /// Scales the picked photo down (long side 1024 pt) before it is encoded, so a full-resolution image
    /// is never sent.
    private func handlePhoto(_ item: PhotosPickerItem?) async {
        guard let item, let data = try? await item.loadTransferable(type: Data.self),
              let image = UIImage(data: data) else { return }
        let longSide = max(image.size.width, image.size.height)
        let scale = min(1, 1024 / max(longSide, 1))
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let scaled = UIGraphicsImageRenderer(size: size).image { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
        guard let png = scaled.pngData() else { return }
        photoItem = nil
        onPick(.coachPhoto(png.base64EncodedString()))
    }
}

/// Lays chips out left to right and wraps them onto further rows.
struct FlowRows: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0, maxX: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > 0, x + size.width > width { x = 0; y += rowHeight + spacing; rowHeight = 0 }
            x += size.width + spacing
            maxX = max(maxX, x - spacing)
            rowHeight = max(rowHeight, size.height)
        }
        return CGSize(width: proposal.width ?? maxX, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowHeight: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > bounds.minX, x + size.width > bounds.maxX { x = bounds.minX; y += rowHeight + spacing; rowHeight = 0 }
            view.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}
#endif
