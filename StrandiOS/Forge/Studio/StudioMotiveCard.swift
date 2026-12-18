#if os(iOS)
import SwiftUI
import StrandTraining

// The builder's "What should it bring you?" step (round-2 plan C.P2.6): up to three reasons in six groups, or the
// wearer's own words. Optional: the step can be passed with nothing picked.
//
// Analysis migration required: no.

struct StudioMotiveCard: View {
    @Binding var motives: [StudioMotive]
    @Binding var ownWhy: String
    @State private var writing = false

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text(String(localized: "Pick up to three, or write your own."))
                .font(ForgeFont.body).foregroundStyle(ForgeColor.secondary)
            ForEach(StudioMotive.Group.allCases, id: \.self) { group in
                VStack(alignment: .leading, spacing: 8) {
                    Text(StudioMotiveText.group(group)).font(ForgeFont.section).proCaps().foregroundStyle(ForgeColor.text)
                    ForgeFlowLayout(spacing: 8) {
                        ForEach(StudioMotive.allCases.filter { $0.group == group }, id: \.self) { motive in
                            chip(motive)
                        }
                    }
                }
            }
            VStack(alignment: .leading, spacing: 8) {
                Button {
                    withAnimation(.snappy) { writing.toggle() }
                } label: {
                    Label(String(localized: "In my own words"), systemImage: "pencil")
                        .font(.system(.callout, weight: .semibold)).foregroundStyle(ForgeColor.effortInk)
                        .frame(minHeight: 44)
                }
                .buttonStyle(.plain)
                if writing || !ownWhy.isEmpty {
                    TextField(String(localized: "For example: keep up with my kids"), text: $ownWhy, axis: .vertical)
                        .lineLimit(2...4)
                        .padding(12)
                        .background(RoundedRectangle(cornerRadius: ForgeRadius.inner, style: .continuous)
                            .fill(ForgeColor.raised))
                        .onChange(of: ownWhy) { _, text in
                            let clipped = StudioMotiveLogic.clipped(text)
                            if clipped != text { ownWhy = clipped }
                        }
                }
            }
        }
        .sensoryFeedback(.selection, trigger: motives)
    }

    private func chip(_ motive: StudioMotive) -> some View {
        let picked = motives.contains(motive)
        let full = StudioMotiveLogic.full(motives)
        return Button {
            StudioMotiveLogic.toggle(motive, in: &motives)
        } label: {
            Text(StudioMotiveText.title(motive))
                .font(.system(.callout, weight: picked ? .semibold : .regular))
                .padding(.horizontal, 14).frame(minHeight: 44)
                .foregroundStyle(picked ? ForgeColor.onTrainingAccent : ForgeColor.text)
                .background(Capsule().fill(picked ? ForgeColor.trainingAccent : ForgeColor.raised))
        }
        .buttonStyle(.plain)
        .disabled(!picked && full)
        .opacity(!picked && full ? 0.5 : 1)
        .accessibilityAddTraits(picked ? .isSelected : [])
    }
}

#endif
