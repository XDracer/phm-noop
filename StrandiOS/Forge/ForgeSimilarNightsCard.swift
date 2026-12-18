import SwiftUI
import StrandDesign

/// "Nights like this one" on the sleep page (plan 2026-12-12, package 4): the wearer's own most similar nights, the
/// Charge that followed and what the journal said the evening before. Hidden until there is enough history to count
/// (`SimilarDays`: sixty days, eight good neighbours). Android: `ForgeSleepSimilarNights.kt`, same words from the core.
struct ForgeSimilarNightsCard: View {
    /// The day the night ended on.
    let day: String
    @EnvironmentObject private var repo: Repository
    @State private var words: SimilarNightsText.Words?

    var body: some View {
        Group {
            if let words {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 8) {
                        Image(systemName: "moon.stars").foregroundStyle(ForgeColor.restInk)
                            .accessibilityHidden(true)
                        Text(words.title).font(ForgeFont.cardTitle).proCaps().foregroundStyle(ForgeColor.text)
                            .accessibilityAddTraits(.isHeader)
                    }
                    Text(words.summary).font(ForgeFont.body).foregroundStyle(ForgeColor.text)
                        .fixedSize(horizontal: false, vertical: true)
                    if let evening = words.evening {
                        Text(evening).font(ForgeFont.body).foregroundStyle(ForgeColor.text)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(words.footnote).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .forgeCard(radius: ForgeRadius.card, padding: 16)
            }
        }
        .task(id: "\(day)-\(repo.refreshSeq)") { words = await repo.similarNights(day: day) }
    }
}
