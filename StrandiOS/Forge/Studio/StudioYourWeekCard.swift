#if os(iOS)
import SwiftUI
import StrandDesign
import StrandTraining

// "Your week" (round 2 B.4.2): a card beside the followed plan's card from Sunday evening through the first days of
// the next week. One hero figure (days done of days planned), a kind word when the week reached its range and a kind
// word when it did not (no streaks, nothing lost), the review's sentence on what comes next, the weekly question
// (B.2.3) and the first session of the coming week. An answer only ever becomes an offer the wearer takes or keeps.
//
// Analysis migration required: no.

struct StudioYourWeekCard: View {
    let behind: StudioController.WeekBehind
    let answered: StudioController.WeekAnswered?
    /// What weeks like this one would do to the pace of ageing, at the measured level only.
    var pace: StudioController.WeekPace? = nil
    /// The wearer's reason for the plan, one per week (round-2 plan C.P2.6).
    var motive: String? = nil
    var onAnswer: (PlanFeedback.WeekAnswer) -> Void
    /// Takes the answer's offer, or keeps the plan as it is.
    var onTakeAnswer: (StudioOffer) -> Void
    var onKeepAnswer: (StudioOffer) -> Void
    /// The review's smaller week, when it offers one.
    var onTakeSmaller: () -> Void
    var onClose: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var recap: StudioWeekRecap { behind.recap }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            hero
            if let line = WeekReviewText.lines(recap.review).dropFirst().first {
                Text(line).font(ForgeFont.body).foregroundStyle(ForgeColor.text)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let motive {
                Text(motive).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let pace {
                Text(paceLine(pace)).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if recap.asks { question }
            if let next = recap.next {
                Label {
                    Text(nextLine(next)).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                } icon: {
                    Image(systemName: StudioKind.symbol(next.session.family))
                        .foregroundStyle(StudioKind.tint(next.session.family).color)
                }
            }
            actions
        }
        // A card of its own beside the plan's card on the Training tab, never inside it; its buttons press in
        // Training's orange like every Studio button, not in the tab's green.
        .tint(ForgeColor.trainingAccent)
        .forgeCard(radius: ForgeRadius.card)
        .animation(reduceMotion ? nil : .snappy, value: answered)
    }

    private func paceLine(_ pace: StudioController.WeekPace) -> String {
        let now = pace.now.formatted(.number.precision(.fractionLength(1)))
        guard pace.withWeek < pace.now else {
            return String(localized: "This week held your pace of ageing at \(now).")
        }
        let with = pace.withWeek.formatted(.number.precision(.fractionLength(1)))
        return String(localized: "Weeks like this one: you age about \(with) years per year by the numbers (now \(now)).")
    }

    // MARK: Hero

    private var heading: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(String(localized: "Your week"))
                .font(ForgeFont.cardTitle).proCaps()
                .foregroundStyle(ForgeColor.text)
                .accessibilityAddTraits(.isHeader)
            Text(recap.good ? String(localized: "A good week.")
                            : String(localized: "Every session counts. Next week starts fresh."))
                .font(ForgeFont.body)
                .foregroundStyle(recap.good ? ForgeColor.chargeInk : ForgeColor.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// The week as one glowing ring in Charge's colour, done of planned in its middle: the app's ring, drawn for the week.
    private var figure: some View {
        StudioWeekRing(done: recap.done, planned: recap.planned, good: recap.good)
    }

    /// The title with its kind sentence on the left and the one figure on the right; stacked when the text is large.
    private var hero: some View {
        VStack(alignment: .leading, spacing: 12) {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 8) {
                    heading
                    figure
                }
            } else {
                HStack(alignment: .center, spacing: 16) {
                    heading
                    Spacer(minLength: 8)
                    figure
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: The weekly question

    @ViewBuilder private var question: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(String(localized: "This week was …"))
                .font(.system(.subheadline, weight: .semibold))
                .foregroundStyle(ForgeColor.text)
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 8) { chips }
            } else {
                HStack(spacing: 8) { chips }
            }
            if let answered { effect(answered) }
        }
    }

    @ViewBuilder private var chips: some View {
        ForEach([PlanFeedback.WeekAnswer.tooMuch, .aboutRight, .tooLittle], id: \.self) { answer in
            let chosen = answered?.answer == answer
            Button { onAnswer(answer) } label: {
                Text(word(answer))
                    .font(.system(.subheadline, weight: chosen ? .semibold : .medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .foregroundStyle(chosen ? ForgeColor.onTrainingAccent : ForgeColor.text)
                    .padding(.horizontal, 12)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(Capsule().fill(chosen ? ForgeColor.trainingAccent : ForgeColor.fill))
            }
            .buttonStyle(StudioPressStyle())
            .accessibilityAddTraits(chosen ? [.isSelected] : [])
        }
        .sensoryFeedback(.selection, trigger: answered?.answer)
    }

    private func word(_ answer: PlanFeedback.WeekAnswer) -> String {
        switch answer {
        case .tooMuch: return String(localized: "Too much")
        case .aboutRight: return String(localized: "About right")
        case .tooLittle: return String(localized: "Too little")
        }
    }

    @ViewBuilder private func effect(_ answered: StudioController.WeekAnswered) -> some View {
        let text: String = {
            guard answered.offer != nil else { return String(localized: "Kept as planned.") }
            return answered.answer == .tooMuch
                ? String(localized: "Because you said too much: next week about 10 % lighter.")
                : String(localized: "Because you said too little: a little more next week, within what your body is used to.")
        }()
        Text(text)
            .font(ForgeFont.caption)
            .foregroundStyle(ForgeColor.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .transition(.opacity)
    }

    // MARK: Buttons

    @ViewBuilder private var actions: some View {
        if let offer = answered?.offer {
            buttons(primary: String(localized: "Take it"), { onTakeAnswer(offer) },
                    secondary: String(localized: "Keep my plan"), { onKeepAnswer(offer) })
        } else if behind.offer != nil {
            buttons(primary: String(localized: "Take the smaller week"), onTakeSmaller,
                    secondary: String(localized: "Keep my plan"), onClose)
        } else {
            Button(action: onClose) {
                Text(String(localized: "Got it"))
                    .font(.system(.callout, weight: .semibold)).frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.bordered)
        }
    }

    private func buttons(primary: String, _ take: @escaping () -> Void, secondary: String,
                         _ keep: @escaping () -> Void) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) { buttonPair(primary, take, secondary, keep) }
            VStack(spacing: 8) { buttonPair(primary, take, secondary, keep) }
        }
    }

    @ViewBuilder private func buttonPair(_ primary: String, _ take: @escaping () -> Void, _ secondary: String,
                                         _ keep: @escaping () -> Void) -> some View {
        Button(action: take) {
            Text(primary).font(.system(.callout, weight: .semibold)).frame(maxWidth: .infinity, minHeight: 44)
        }
        .buttonStyle(.borderedProminent)
        .tint(ForgeColor.trainingAccent)
        .modifier(StudioProminentText())
        Button(action: keep) {
            Text(secondary).font(.system(.callout)).frame(maxWidth: .infinity, minHeight: 44)
        }
        .buttonStyle(.bordered)
    }

    private func nextLine(_ next: StudioSessionRecap.Next) -> String {
        let title = StudioSessionText.title(next.session)
        let weekday = StudioDateText.weekday(next.day)
        if let phase = recap.nextPhase {
            return String(localized: "Next week: \(StudioPhaseText.name(phase)) · first up \(weekday), \(title)")
        }
        return String(localized: "Next week: first up \(weekday), \(title)")
    }
}
/// Done of planned as a ring: the track in Charge's pale colour, the done share drawn in with a soft glow, the count
/// in the middle. It draws in once; with Reduce Motion it is simply there.
struct StudioWeekRing: View {
    let done: Int
    let planned: Int
    var good = false
    var size: CGFloat = 84
    @State private var drawn = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var fraction: Double { planned > 0 ? min(Double(done) / Double(planned), 1) : 0 }

    var body: some View {
        ZStack {
            Circle().stroke(ForgeColor.charge.opacity(0.16), lineWidth: 10)
            Circle()
                .trim(from: 0, to: drawn ? max(fraction, 0.001) : 0)
                .stroke(AngularGradient(colors: [ForgeColor.charge.opacity(0.65), ForgeColor.charge],
                                        center: .center, startAngle: .degrees(0),
                                        endAngle: .degrees(360 * max(fraction, 0.01))),
                        style: StrokeStyle(lineWidth: 10, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .opacity(fraction > 0 ? 1 : 0)
            VStack(spacing: 0) {
                if good {
                    Image(systemName: "checkmark")
                        .font(.system(.caption, weight: .heavy))
                        .foregroundStyle(ForgeColor.charge)
                        .accessibilityHidden(true)
                }
                Text(String(localized: "\(done) of \(planned)"))
                    .font(.system(.headline, design: .rounded, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(ForgeColor.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            .padding(16)
        }
        .frame(width: size, height: size)
        .onAppear {
            if reduceMotion { drawn = true } else { withAnimation(.spring(duration: 0.9, bounce: 0.1).delay(0.1)) { drawn = true } }
        }
    }
}
#endif
