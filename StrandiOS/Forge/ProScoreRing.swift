import SwiftUI
import StrandDesign

/// The Night look's score ring (PHM): a sports-tracker dial. A thin slate track, the score as one arc from the
/// top with round ends, and the figure in D-DIN with a small unit beside it. No glow, no motion: the number and
/// the arc's colour carry it.
struct ProScoreRing: View {
    /// 0...1 of the arc to fill, nil when there is no score yet.
    let fraction: Double?
    let tint: Color
    /// The figure as shown ("57", "6.6"), nil for no data.
    let figure: String?
    /// A small unit after the figure ("%"), or nil.
    let unit: String?
    let diameter: CGFloat

    static let track = Color(red: 0x2B / 255, green: 0x34 / 255, blue: 0x3A / 255)

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// 0 → 1 as the arc sweeps in on first appearance (PHM fills its dials from the top).
    @State private var sweep: Double = 0

    var body: some View {
        let line = max(5, diameter * 0.065)
        ZStack {
            Circle().stroke(Self.track, lineWidth: line)
            if let fraction {
                Circle()
                    .trim(from: 0, to: max(0.002, min(1, fraction)) * sweep)
                    .stroke(tint, style: StrokeStyle(lineWidth: line, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
            HStack(alignment: .firstTextBaseline, spacing: 1) {
                Text(figure ?? "–")
                    .font(StrandFont.rounded(diameter * 0.30, weight: .bold))
                    .foregroundStyle(.white)
                if let unit, figure != nil {
                    Text(unit)
                        .font(StrandFont.rounded(diameter * 0.14, weight: .bold))
                        .foregroundStyle(.white)
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .padding(.horizontal, line * 1.6)
        }
        .frame(width: diameter, height: diameter)
        .accessibilityHidden(true)
        .onAppear {
            guard sweep < 1 else { return }
            if reduceMotion { sweep = 1 } else {
                withAnimation(.timingCurve(0.22, 1, 0.36, 1, duration: 0.9)) { sweep = 1 }
            }
        }
    }
}

/// A sports-tracker label: small, bold, tracked capitals.
struct ProCapsLabel: View {
    let text: String
    var size: CGFloat = 12
    var color: Color = Color(red: 0xB0 / 255, green: 0xB5 / 255, blue: 0xBA / 255)

    var body: some View {
        Text(text.uppercased(with: AppLanguage.activeLocale))
            .font(.system(size: size, weight: .bold))
            .tracking(size * 0.12)
            .foregroundStyle(color)
    }
}

enum ProLook {
    /// Whether the Night look's sports-tracker layout is on.
    static var isOn: Bool { DinNumerals.enabled }
    /// The big dial of a score page.
    static let detailRing: CGFloat = 200

    static func figure(_ value: Double, decimals: Int) -> String {
        value.formatted(.number.precision(.fractionLength(decimals)).locale(AppLanguage.activeLocale))
    }
}

extension View {
    /// PHM: titles in tracked capitals under the Night look; unchanged otherwise.
    func proCaps(_ tracking: CGFloat = 1.2) -> some View {
        self.textCase(ProLook.isOn ? .uppercase : nil)
            .tracking(ProLook.isOn ? tracking : 0)
    }
}
