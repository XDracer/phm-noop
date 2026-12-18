#if os(iOS)
import SwiftUI
import StrandDesign

// The parts every Today tile is built from (owner 2026-12-07: "schön, grafisch aufwendig, aber nicht overwhelming").
// One header, one figure style, and graphics that glow the way the rings above them do, so a tile reads as part of
// the same instrument rather than as a form. Each part carries no data rule of its own: the tiles hand in what their
// pages already resolved.

/// How strongly a tile's mark glows: not at all since the calm-chrome round (owner 2026-12-14). Only the score rings
/// keep their light; a glow on every bar and line spread the colour over the frame instead of the data.
enum ForgeGlow {
    static func opacity(_ scheme: ColorScheme) -> Double { 0 }
    static let radius: CGFloat = 5
}

/// A tile's head: its symbol in the tile's colour, its name, and on the right an optional short figure and the
/// chevron that says the whole tile opens its page.
struct ForgeTileHeader: View {
    let symbol: String
    let title: String
    let tint: Color
    var trailing: String? = nil
    var chevron = true

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: symbol)
                .font(.system(.subheadline, weight: .semibold))
                .foregroundStyle(tint)
                .frame(minWidth: 20)
                .accessibilityHidden(true)
            if ProLook.isOn {
                // PHM: tile names in small tracked capitals.
                Text(verbatim: title)
                    .font(.system(size: 13, weight: .bold))
                    .tracking(1.4)
                    .textCase(.uppercase)
                    .foregroundStyle(ForgeColor.text)
                    .lineLimit(1)
            } else {
                Text(verbatim: title)
                    .font(.system(.subheadline, weight: .semibold))
                    .foregroundStyle(ForgeColor.text)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            if let trailing {
                Text(verbatim: trailing)
                    .font(ForgeFont.caption.weight(.medium).monospacedDigit())
                    .foregroundStyle(ForgeColor.secondary)
                    .lineLimit(1)
            }
            if chevron {
                Image(systemName: "chevron.right")
                    .font(.system(.footnote, weight: .semibold))
                    .foregroundStyle(ForgeColor.tertiary)
                    .accessibilityHidden(true)
            }
        }
    }
}

/// A ring drawn as the head rings are: a quiet track, the share in the tile's colour with a soft glow, round ends.
/// Anything placed inside sits at its centre.
struct ForgeGlowRing<Center: View>: View {
    let fraction: Double
    let tint: Color
    var lineWidth: CGFloat = 5
    @ViewBuilder var center: () -> Center
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let share = min(max(fraction, 0), 1)
        ZStack {
            Circle().stroke(tint.opacity(0.16), lineWidth: lineWidth)
            if share > 0 {
                Circle()
                    .trim(from: 0, to: share)
                    .stroke(AngularGradient(colors: [tint.opacity(0.65), tint], center: .center,
                                            startAngle: .degrees(0), endAngle: .degrees(360 * share)),
                            style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .shadow(color: tint.opacity(ForgeGlow.opacity(scheme)), radius: ForgeGlow.radius)
            }
            center()
        }
        .padding(lineWidth / 2)
        .accessibilityHidden(true)
    }
}

extension ForgeGlowRing where Center == EmptyView {
    init(fraction: Double, tint: Color, lineWidth: CGFloat = 5) {
        self.init(fraction: fraction, tint: tint, lineWidth: lineWidth) { EmptyView() }
    }
}

/// A share as a bar: a quiet track, the filled part in the tile's colour brightening to its end, which glows. An
/// optional mark shows where the wearer should stand by now.
struct ForgeGlowBar: View {
    let fraction: Double
    let tint: Color
    var height: CGFloat = 8
    /// Where the pace says the wearer should be, as a share of the whole.
    var mark: Double? = nil
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let share = min(max(fraction, 0), 1)
            ZStack(alignment: .leading) {
                Capsule().fill(tint.opacity(0.14)).frame(height: height)
                if share > 0 {
                    Capsule()
                        .fill(LinearGradient(colors: [tint.opacity(0.55), tint], startPoint: .leading, endPoint: .trailing))
                        .frame(width: max(height, width * share), height: height)
                        .shadow(color: tint.opacity(ForgeGlow.opacity(scheme)), radius: ForgeGlow.radius - 1)
                }
                if let mark {
                    Capsule()
                        .fill(ForgeColor.text.opacity(0.55))
                        .frame(width: 2, height: height + 6)
                        .offset(x: min(max(width * mark - 1, 0), width - 2))
                }
            }
            .frame(maxHeight: .infinity)
        }
        .frame(height: height + 6)
        .accessibilityHidden(true)
    }
}

/// One day of a week strip: done glows in the colour, planned is ringed in it, today carries a dot under its letter.
struct ForgeWeekDay: Identifiable {
    enum State { case done, planned, open }
    let id: String
    let letter: String
    let state: State
    let isToday: Bool
}

/// A week as seven columns: a short pill per day, so the strip reads as a week at a glance.
struct ForgeWeekStrip: View {
    let days: [ForgeWeekDay]
    let tint: Color
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        HStack(spacing: 8) {
            ForEach(days) { day in
                VStack(spacing: 6) {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(fill(day.state))
                        .overlay {
                            if day.state == .planned {
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .strokeBorder(tint, style: StrokeStyle(lineWidth: 1.5, dash: [3, 3]))
                            }
                        }
                        .frame(height: 22)
                        .shadow(color: day.state == .done ? tint.opacity(ForgeGlow.opacity(scheme)) : .clear, radius: 4)
                    Text(verbatim: day.letter)
                        .font(ForgeFont.caption.weight(day.isToday ? .bold : .regular))
                        .foregroundStyle(day.isToday ? ForgeColor.text : ForgeColor.secondary)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .accessibilityHidden(true)
    }

    private func fill(_ state: ForgeWeekDay.State) -> AnyShapeStyle {
        switch state {
        case .done: return AnyShapeStyle(LinearGradient(colors: [tint, tint.opacity(0.7)], startPoint: .top, endPoint: .bottom))
        case .planned: return AnyShapeStyle(tint.opacity(0.10))
        case .open: return AnyShapeStyle(ForgeColor.fill.opacity(0.6))
        }
    }
}

/// What an empty tile says: its symbol on a soft disc of its colour and one line, so an empty tile reads as waiting
/// rather than as broken.
struct ForgeTileEmpty: View {
    let symbol: String
    let text: String
    let tint: Color

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(.subheadline, weight: .semibold))
                // In the measure's colour without a disc (calm-chrome round, 2026-12-14).
                .foregroundStyle(tint)
                .frame(width: 24, height: 36)
                .accessibilityHidden(true)
            Text(verbatim: text)
                .font(ForgeFont.caption)
                .foregroundStyle(ForgeColor.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
    }
}

/// A small coloured word for a state ("On track", "Behind"): its colour washed behind it, so the word carries the
/// verdict without shouting in a strong yellow.
struct ForgeStateChip: View {
    let text: String
    var symbol: String? = nil
    let tint: Color

    var body: some View {
        HStack(spacing: 4) {
            if let symbol { Image(systemName: symbol).font(.system(.caption2, weight: .bold)) }
            Text(verbatim: text).font(.system(.caption, weight: .semibold))
        }
        .foregroundStyle(tint)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(Capsule().fill(tint.opacity(ForgeOpacity.wash)))
        .lineLimit(1)
    }
}
#endif
