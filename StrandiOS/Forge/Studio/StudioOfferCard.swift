#if os(iOS)
import SwiftUI
import StrandDesign
import StrandTraining

// The living plan's offer on Today (ui-brief.md §6): one sentence with the reason, the change as a before and after
// of the session, and two buttons. Nothing changes until "Take it" (S5: offers with one tap, never silent). No
// streaks, no red, no "you missed": the sentence says what the offer does and why, from the morning advice or the
// week.
//
// Analysis migration required: no.

struct StudioOfferCard: View {
    let offer: StudioOffer
    /// Today's session as planned, for the before half of the preview.
    let before: StudioSession?
    var exerciseName: (String) -> String = { $0 }
    var onTake: () -> Void = {}
    var onKeep: () -> Void = {}

    private var after: StudioSession? { offer.changes[offer.day]?.first }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: StudioOfferText.symbol(offer.kind))
                    .foregroundStyle(ForgeColor.trainingAccent)
                Text(StudioOfferText.title(offer))
                    .font(ForgeFont.cardTitle).proCaps()
                    .foregroundStyle(ForgeColor.text)
            }
            Text(StudioOfferText.because(offer))
                .font(ForgeFont.body)
                .foregroundStyle(ForgeColor.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if let before, let after, before != after {
                // Before over after: two session cards side by side leave each too narrow for its minutes.
                VStack(alignment: .center, spacing: 4) {
                    StudioSessionCard(session: before, exerciseName: exerciseName, compact: true)
                        .opacity(0.6)
                    Image(systemName: "arrow.down")
                        .font(.system(.footnote, weight: .semibold))
                        .foregroundStyle(ForgeColor.tertiary)
                        .accessibilityHidden(true)
                    StudioSessionCard(session: after, exerciseName: exerciseName, compact: true)
                }
                .accessibilityElement(children: .combine)
            }
            HStack(spacing: 10) {
                Button(action: onTake) {
                    Text(String(localized: "Take it"))
                        .font(.system(.callout, weight: .semibold))
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.borderedProminent)
                .tint(ForgeColor.trainingAccent)
                .modifier(StudioProminentText())
                Button(action: onKeep) {
                    Text(String(localized: "Keep my plan"))
                        .font(.system(.callout))
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.bordered)
            }
        }
        .forgeCard()
        .sensoryFeedback(.success, trigger: offer.id)
    }
}

#endif
