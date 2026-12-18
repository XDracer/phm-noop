#if os(iOS)
import SwiftUI
import PhotosUI
import PDFKit
import Vision
import UniformTypeIdentifiers
import StrandDesign
import StrandTraining

// The way into a new plan (ui-brief.md §6, Entry): four picture tiles (plan with the coach, build it yourself, proven
// systems, import a plan), then the single-kind plans as rows. Proven systems and import open as pages inside the
// sheet; everything else closes the sheet first and the Training tab opens what was picked, so two sheets never stack.
//
// Analysis migration required: no.

// MARK: - Texts

// MARK: - A picture tile

/// A photo with a soft fall to dark at its foot and a title on it: the shape of every large choice in the Studio.
struct StudioPictureTile: View {
    let photo: String
    let title: String
    var subtitle: String? = nil
    var symbol: String? = nil
    var ratio: CGFloat = 4 / 3

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: ForgeRadius.card, style: .continuous)
        ZStack(alignment: .bottomLeading) {
            GoalHeroImage(name: photo)
            LinearGradient(stops: [.init(color: .black.opacity(0), location: 0.3),
                                   .init(color: .black.opacity(0.78), location: 0.9)],
                           startPoint: .top, endPoint: .bottom)
            VStack(alignment: .leading, spacing: 4) {
                if let symbol {
                    Image(systemName: symbol)
                        .font(.system(.subheadline, weight: .semibold))
                        .accessibilityHidden(true)
                }
                Text(title)
                    .font(.system(.subheadline, design: .rounded, weight: .semibold))
                    .multilineTextAlignment(.leading)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                if let subtitle {
                    Text(subtitle)
                        .font(.system(.caption))
                        .opacity(0.85)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .foregroundStyle(.white)
            .padding(12)
        }
        // Wider at the accessibility sizes, where the tile has a row to itself.
        .aspectRatio(typeSize.isAccessibilitySize ? max(ratio, 16 / 9) : ratio, contentMode: .fit)
        .frame(maxWidth: .infinity)
        .clipShape(shape)
        .contentShape(shape)
    }
}

// MARK: - Start sheet

struct StudioStartSheet: View {
    /// The coach can be asked; without one, its two ways say so and stay closed.
    let hasCoach: Bool
    let offerWalk: Bool
    let offerRun: Bool
    let pick: (StudioStartChoice) -> Void

    @Environment(\.dynamicTypeSize) private var typeSize

    /// Two picture tiles a row; one at the accessibility text sizes, where two would cut their titles off.
    private var columns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: 12), count: typeSize.isAccessibilitySize ? 1 : 2)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(String(localized: "New plan"))
                            .font(.system(.largeTitle, design: .rounded, weight: .bold))
                            .foregroundStyle(ForgeColor.text)
                            .accessibilityAddTraits(.isHeader)
                        Text(String(localized: "One plan for all your training, fitted to your goals and your week."))
                            .font(ForgeFont.body).foregroundStyle(ForgeColor.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    // The fastest way in leads, as the one big picture with the Training orange to press.
                    Button { pick(.quick) } label: {
                        ZStack(alignment: .bottomLeading) {
                            GoalHeroImage(name: "studioPhoto_quick")
                            LinearGradient(colors: [.black.opacity(0), .black.opacity(0.75)],
                                           startPoint: .top, endPoint: .bottom)
                            HStack(alignment: .bottom, spacing: 12) {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(String(localized: "Quick start"))
                                        .font(.system(.title, design: .rounded, weight: .bold))
                                    Text(String(localized: "Your goals, your time, done. Everything stays adjustable."))
                                        .font(.system(.subheadline, weight: .medium))
                                        .foregroundStyle(ForgeColor.onDarkPhotoSecondary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                .foregroundStyle(ForgeColor.onDarkPhoto)
                                Spacer(minLength: 8)
                                Image(systemName: "bolt.fill")
                                    .font(.system(.title3, weight: .bold))
                                    .foregroundStyle(ForgeColor.onTrainingAccent)
                                    .frame(width: 52, height: 52)
                                    .background(Circle().fill(ForgeColor.trainingAccent))
                                    .accessibilityHidden(true)
                            }
                            .padding(20)
                        }
                        .frame(maxWidth: .infinity, minHeight: 240)
                        .clipShape(RoundedRectangle(cornerRadius: ForgeRadius.card, style: .continuous))
                        .contentShape(RoundedRectangle(cornerRadius: ForgeRadius.card, style: .continuous))
                    }
                    .buttonStyle(StudioPressStyle())
                    .accessibilityElement(children: .combine)
                    LazyVGrid(columns: columns, spacing: 12) {
                        Button { pick(.coach) } label: {
                            StudioPictureTile(photo: "studioPhoto_coach", title: String(localized: "Plan with the coach"),
                                              subtitle: hasCoach ? nil : String(localized: "Needs the coach"),
                                              symbol: "sparkles")
                        }
                        .buttonStyle(StudioPressStyle())
                        .disabled(!hasCoach)
                        .opacity(hasCoach ? 1 : 0.5)
                        Button { pick(.compose) } label: {
                            StudioPictureTile(photo: "scene_wishes", title: String(localized: "Build it yourself"),
                                              symbol: "square.stack.3d.up.fill")
                        }
                        .buttonStyle(StudioPressStyle())
                        NavigationLink {
                            StudioSystemsList(pick: pick)
                        } label: {
                            StudioPictureTile(photo: "goalPhoto_strength", title: StudioWarmText.systemsTitle,
                                              symbol: "checkmark.seal.fill")
                        }
                        .buttonStyle(StudioPressStyle())
                        NavigationLink {
                            StudioImportView(pick: pick)
                        } label: {
                            StudioPictureTile(photo: "studioPhoto_import", title: String(localized: "Import a plan"),
                                              subtitle: hasCoach ? nil : String(localized: "Needs the coach"),
                                              symbol: "doc.viewfinder")
                        }
                        .buttonStyle(StudioPressStyle())
                        .disabled(!hasCoach)
                        .opacity(hasCoach ? 1 : 0.5)
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        Text(String(localized: "Just one kind"))
                            .font(ForgeFont.section).proCaps().foregroundStyle(ForgeColor.text)
                            .accessibilityAddTraits(.isHeader)
                        ForgeGroup {
                            row(.strength, symbol: "dumbbell.fill", tint: StudioKind.tint(.strength).color,
                                title: TrainingFlagshipText.strengthPlan, subtitle: TrainingFlagshipText.strengthPlanPitch)
                            if offerWalk {
                                ForgeRowDivider(inset: 72)
                                row(.walk, symbol: "figure.walk", tint: StudioKind.tint(.walking).color,
                                    title: TrainingFlagshipText.planName(.walk), subtitle: TrainingFlagshipText.walkPlanPitch)
                            }
                            if offerRun {
                                ForgeRowDivider(inset: 72)
                                row(.run, symbol: "figure.run", tint: StudioKind.tint(.running).color,
                                    title: TrainingFlagshipText.planName(.run), subtitle: TrainingFlagshipText.runPlanPitch)
                            }
                        }
                    }
                }
                .padding(16)
            }
            .background(ForgeBackground(tab: .training))
            .navigationBarTitleDisplayMode(.inline)
        }
        .tint(ForgeColor.trainingAccent)
    }

    private func row(_ choice: StudioStartChoice, symbol: String, tint: Color, title: String, subtitle: String) -> some View {
        Button { pick(choice) } label: {
            HStack(spacing: 16) {
                // Each kind in its own colour, as its sessions wear it on the plan.
                StudioDeepSymbol(symbol: symbol, tint: tint, size: 40)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.system(.body, weight: .semibold)).foregroundStyle(ForgeColor.text)
                    Text(subtitle).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                Image(systemName: "chevron.right").font(.system(.footnote, weight: .semibold))
                    .foregroundStyle(ForgeColor.tertiary).accessibilityHidden(true)
            }
            .padding(.horizontal, 16).padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Proven systems

struct StudioSystemsList: View {
    let pick: (StudioStartChoice) -> Void

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                Text(String(localized: "Methods with a long record. Each one is fitted to your week, your data and your limits, like any plan."))
                    .font(ForgeFont.body).foregroundStyle(ForgeColor.secondary)
                ForEach(StudioStartLogic.areas(), id: \.area) { entry in
                    VStack(alignment: .leading, spacing: 8) {
                        Text(StudioSystemText.area(entry.area))
                            .font(ForgeFont.section).proCaps().foregroundStyle(ForgeColor.text)
                            .accessibilityAddTraits(.isHeader)
                        ForEach(entry.systems) { system in
                            NavigationLink { StudioSystemDetail(system: system, pick: pick) } label: {
                                systemRow(system)
                            }
                            .buttonStyle(StudioPressStyle())
                        }
                    }
                }
            }
            .padding(16)
        }
        .background(ForgeColor.canvas.ignoresSafeArea())
        .navigationTitle(StudioWarmText.systemsTitle)
        .navigationBarTitleDisplayMode(.inline)
    }

    private func systemRow(_ system: StudioSystem) -> some View {
        // Photo beside the text; above it at the accessibility sizes, where the text needs the whole width.
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
            : AnyLayout(HStackLayout(spacing: 12))
        return HStack(spacing: 4) {
            layout {
                GoalHeroImage(name: StudioSystemText.photo(system))
                    .frame(width: typeSize.isAccessibilitySize ? nil : 72, height: typeSize.isAccessibilitySize ? 120 : 72)
                    .frame(maxWidth: typeSize.isAccessibilitySize ? .infinity : nil)
                    .clipShape(RoundedRectangle(cornerRadius: ForgeRadius.inner, style: .continuous))
                VStack(alignment: .leading, spacing: 4) {
                    Text(StudioSystemText.name(system))
                        .font(.system(.body, design: .rounded, weight: .semibold))
                        .foregroundStyle(ForgeColor.text)
                    Text(StudioSystemText.suits(system))
                        .font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                        .lineLimit(typeSize.isAccessibilitySize ? nil : 2)
                        .fixedSize(horizontal: false, vertical: true)
                    // The figures in the text colour: the kind's colours are too light on the card for small type.
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Circle().fill(StudioSystemText.tint(system.area).color).frame(width: 8, height: 8)
                            .accessibilityHidden(true)
                        Text(StudioStartLogic.summary(system))
                            .font(.system(.caption, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(ForgeColor.text)
                    }
                }
            }
            Spacer(minLength: 4)
            Image(systemName: "chevron.right").font(.system(.footnote, weight: .semibold))
                .foregroundStyle(ForgeColor.tertiary).accessibilityHidden(true)
        }
        .padding(12)
        .background(ForgeCardSurface(radius: ForgeRadius.card))
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

struct StudioSystemDetail: View {
    let system: StudioSystem
    let pick: (StudioStartChoice) -> Void

    @Environment(\.dynamicTypeSize) private var typeSize
    var weekStart: TrainingWeekStart = .stored()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                StudioPictureTile(photo: StudioSystemText.photo(system), title: StudioSystemText.name(system),
                                  subtitle: StudioSystemText.area(system.area), ratio: 16 / 10)
                figuresLayout {
                    figure("\(system.weeks)", String(localized: "weeks"))
                    figure("\(system.sessionsPerWeek)", String(localized: "days a week"))
                    figure(StudioSystemText.clock(system.weeklyMinutes), String(localized: "hours a week"))
                }
                VStack(alignment: .leading, spacing: 8) {
                    Text(String(localized: "How it works")).font(ForgeFont.section).proCaps().foregroundStyle(ForgeColor.text)
                        .accessibilityAddTraits(.isHeader)
                    Text(StudioSystemText.method(system)).font(ForgeFont.body).foregroundStyle(ForgeColor.text)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(StudioSystemText.suits(system)).font(ForgeFont.body).foregroundStyle(ForgeColor.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                VStack(alignment: .leading, spacing: 8) {
                    Text(String(localized: "A usual week")).font(ForgeFont.section).proCaps().foregroundStyle(ForgeColor.text)
                        .accessibilityAddTraits(.isHeader)
                    weekStrip
                    Text(String(localized: "You change the days and minutes on the next step."))
                        .font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                }
            }
            .padding(16)
        }
        .safeAreaInset(edge: .bottom) {
            Button { pick(.system(system)) } label: {
                Text(String(localized: "Fit it to my week"))
                    .font(.system(.body, weight: .semibold))
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.borderedProminent)
            .tint(ForgeColor.trainingAccent)
            .modifier(StudioProminentText())
            .padding(16)
            .background(.bar)
        }
        .background(ForgeColor.canvas.ignoresSafeArea())
        // The picture carries the name; the bar keeps only the way back.
        .navigationBarTitleDisplayMode(.inline)
    }

    /// Three figures in a row; under each other at the accessibility sizes, where their labels would break.
    private var figuresLayout: AnyLayout {
        typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 0))
    }

    private func figure(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(value)
                .font(.system(.title2, design: .rounded, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(ForgeColor.text)
            Text(label).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    /// The week as seven columns, each as tall as its minutes, in the system's colour: the rhythm at a glance.
    private var weekStrip: some View {
        let most = max(system.days.map(\.minutes).max() ?? 1, 1)
        let tint = StudioSystemText.tint(system.area).color
        return HStack(alignment: .bottom, spacing: 8) {
            ForEach(StudioStartLogic.week(system, start: weekStart), id: \.weekday) { column in
                let minutes = column.minutes
                VStack(spacing: 4) {
                    Text(minutes > 0 ? "\(minutes)" : "")
                        .font(.system(.caption2, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(ForgeColor.secondary)
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(minutes > 0 ? tint : ForgeColor.fill)
                        .frame(height: minutes > 0 ? max(8, 72 * CGFloat(minutes) / CGFloat(most)) : 4)
                    Text(StudioWeekdayText.short(column.weekday))
                        .font(.system(.caption2))
                        .foregroundStyle(ForgeColor.secondary)
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(column.label)
            }
        }
        .frame(height: 112, alignment: .bottom)
        .padding(16)
        .background(ForgeCardSurface(radius: ForgeRadius.card))
    }
}

// MARK: - Import

/// Import a plan: a photo, a PDF or pasted text. The text is read on the device (Vision for photos, PDFKit for PDFs);
/// only that text goes to the coach, which turns it into a draft the engine checks.
struct StudioImportView: View {
    let pick: (StudioStartChoice) -> Void

    @State private var text = ""
    @State private var photo: PhotosPickerItem?
    @State private var choosingFile = false
    @State private var reading = false
    @State private var problem: String?
    @FocusState private var editing: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                Text(String(localized: "A plan from a coach, a book or another app. The coach reads it and builds it in the Studio as a draft; you see it before anything changes."))
                    .font(ForgeFont.body).foregroundStyle(ForgeColor.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 12) {
                    PhotosPicker(selection: $photo, matching: .images) {
                        source(symbol: "photo.on.rectangle", title: String(localized: "Photo"))
                    }
                    .buttonStyle(StudioPressStyle())
                    Button { choosingFile = true } label: {
                        source(symbol: "doc.richtext", title: String(localized: "PDF"))
                    }
                    .buttonStyle(StudioPressStyle())
                }
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(String(localized: "The plan as text")).font(ForgeFont.section).proCaps().foregroundStyle(ForgeColor.text)
                        Spacer()
                        if reading { ProgressView() }
                    }
                    TextEditor(text: $text)
                        .focused($editing)
                        .font(ForgeFont.body)
                        .scrollContentBackground(.hidden)
                        .frame(minHeight: 200)
                        .padding(8)
                        .background(ForgeCardSurface(radius: ForgeRadius.card))
                        .overlay(alignment: .topLeading) {
                            if text.isEmpty {
                                Text(String(localized: "Paste it here, or pick a photo or PDF above."))
                                    .font(ForgeFont.body).foregroundStyle(ForgeColor.tertiary)
                                    .padding(16).allowsHitTesting(false)
                            }
                        }
                    if let problem {
                        Text(problem).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                    }
                    Text(String(localized: "Photos and PDFs are read on your iPhone. Only the text goes to your coach."))
                        .font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                }
            }
            .padding(16)
        }
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom) {
            Button { pick(.importText(text)) } label: {
                Text(String(localized: "Give it to the coach"))
                    .font(.system(.body, weight: .semibold))
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.borderedProminent)
            .tint(ForgeColor.trainingAccent)
            .modifier(StudioProminentText())
            .disabled(!StudioStartLogic.canImport(text, reading: reading))
            .padding(16)
            .background(.bar)
        }
        .background(ForgeColor.canvas.ignoresSafeArea())
        .navigationTitle(String(localized: "Import a plan"))
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: photo) { _, item in
            guard let item else { return }
            Task { await readPhoto(item) }
        }
        .fileImporter(isPresented: $choosingFile, allowedContentTypes: [.pdf]) { result in
            if case .success(let url) = result { readPDF(url) }
        }
    }

    private func source(symbol: String, title: String) -> some View {
        VStack(spacing: 8) {
            Image(systemName: symbol).font(.system(.title3)).foregroundStyle(ForgeColor.trainingAccent)
            Text(title).font(.system(.subheadline, weight: .semibold)).foregroundStyle(ForgeColor.text)
        }
        .frame(maxWidth: .infinity, minHeight: 88)
        .background(ForgeCardSurface(radius: ForgeRadius.card))
        .contentShape(Rectangle())
    }

    private func append(_ read: String) {
        guard let joined = StudioStartLogic.appended(text, read: read) else {
            problem = String(localized: "No text found in it.")
            return
        }
        problem = nil
        text = joined
    }

    private func readPhoto(_ item: PhotosPickerItem) async {
        reading = true
        defer { reading = false; photo = nil }
        guard let data = try? await item.loadTransferable(type: Data.self),
              let image = UIImage(data: data)?.cgImage else {
            problem = String(localized: "That photo could not be opened.")
            return
        }
        let read = await Task.detached(priority: .userInitiated) { () -> String in
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = true
            try? VNImageRequestHandler(cgImage: image).perform([request])
            return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
        }.value
        append(read)
    }

    private func readPDF(_ url: URL) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let document = PDFDocument(url: url) else {
            problem = String(localized: "That PDF could not be opened.")
            return
        }
        append(document.string ?? "")
    }
}
#endif
