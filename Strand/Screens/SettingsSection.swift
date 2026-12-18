import SwiftUI
import StrandDesign

/// A restrained settings group with one semantic icon, one title and one concise explanation.
/// On a page that holds just this one section the page already names it, so the header row is hidden
/// (`settingsSectionHeaderHidden`) rather than repeating "Training" under "Training".
struct SettingsSection<Content: View>: View {
    @Environment(\.settingsSectionHeaderHidden) private var headerHidden
    let icon: String
    let title: LocalizedStringKey
    let blurb: LocalizedStringKey
    var headerAction: (label: LocalizedStringKey, perform: () -> Void)? = nil
    /// The new design leaves the footer out when the page's own head already says the same thing.
    var forgeBlurbHidden = false
    /// One short line that stays visible under the card in the new design: only for what overwrites data,
    /// recalculates, costs battery or leaves the device.
    var note: LocalizedStringKey? = nil
    @ViewBuilder let content: Content

    var body: some View {
        if NoopVisualStyle.skin == .forge {
            // The new design's settings group: the name above the card with the explanation behind the info
            // symbol directly beside it, and the controls as the card's rows.
            VStack(alignment: .leading, spacing: NoopMetrics.space2) {
                let info = forgeBlurbHidden ? nil : Text(blurb)
                if !headerHidden || headerAction != nil {
                    SettingsGroupHeader(title: headerHidden && headerAction == nil ? nil : title, infoTitle: title,
                                        info: info, action: headerAction)
                    SettingsList { content }
                } else {
                    SettingsCardBody(infoTitle: title, info: info) { content }
                }
                if let note {
                    Text(note)
                        .settingsCaption()
                        .padding(.horizontal, 6)
                }
            }
        } else {
            standardBody
        }
    }

    private var standardBody: some View {
        StrandCard(padding: NoopMetrics.space5, cornerRadius: NoopMetrics.groupedRadius) {
            VStack(alignment: .leading, spacing: NoopMetrics.space4) {
                if !headerHidden || headerAction != nil {
                VStack(alignment: .leading, spacing: NoopMetrics.space1) {
                    #if os(macOS)
                    Text("Settings").strandOverline()
                    #endif
                    HStack(spacing: NoopMetrics.space2) {
                        if !headerHidden {
                            Image(systemName: icon)
                                .appleInspiredMenuIcon(icon)
                                .accessibilityHidden(true)
                            Text(title)
                                .font(StrandFont.title2)
                                .textCase(DinNumerals.enabled ? .uppercase : nil)
                                .tracking(DinNumerals.enabled ? 1.5 : 0)
                                .foregroundStyle(StrandPalette.textPrimary)
                        }
                        if let headerAction {
                            Spacer(minLength: NoopMetrics.space2)
                            Button(headerAction.label, action: headerAction.perform)
                                .buttonStyle(NoopButtonStyle(.tertiary))
                        }
                    }
                }
                }
                Text(blurb)
                    .font(StrandFont.subhead)
                    .foregroundStyle(StrandPalette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                content
            }
        }
    }
}

private struct SettingsSectionHeaderHiddenKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// Set by a Settings page whose only section carries the page's own title.
    var settingsSectionHeaderHidden: Bool {
        get { self[SettingsSectionHeaderHiddenKey.self] }
        set { self[SettingsSectionHeaderHiddenKey.self] = newValue }
    }
}

/// The text size of a setting's label in the new design: the app's body token, which Android's Forge
/// Settings read from the same generated scale, so both platforms label a setting at one size.
enum SettingsRowFont {
    static var value: Font { NoopVisualStyle.skin == .forge ? StrandFont.body : StrandFont.subhead }
    /// The same size where the classic look used its larger body text for a label.
    static var title: Font { StrandFont.body }
    /// How tall one setting's row is at least: roomier in the new design.
    static var rowHeight: CGFloat { NoopVisualStyle.skin == .forge ? 52 : 44 }
}

/// The explanation that sits under a setting or a group: secondary text that wraps instead of clipping.
private struct SettingsCaptionStyle: ViewModifier {
    func body(content: Content) -> some View {
        content
            .font(NoopVisualStyle.skin == .forge ? StrandFont.footnote : StrandFont.caption)
            .foregroundStyle(StrandPalette.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}

extension Text {
    /// A blank line between two explanations joined into one footer.
    static var paragraphBreak: Text {
        let gap = "\n\n"
        return Text(verbatim: gap)
    }
}

extension View {
    /// Styles a line of explanation under a setting (see `SettingsCaptionStyle`).
    func settingsCaption() -> some View { modifier(SettingsCaptionStyle()) }
}

/// A group on a Settings subpage in the new design, built like `SettingsSection` but without its icon and
/// blurb: an optional upper-case header above the card, the controls on the card and an optional plain
/// explanation as the footer under it. Subpages draw this only in the forge skin and keep their own classic
/// layout otherwise.
struct SettingsSubGroup<Content: View>: View {
    var title: LocalizedStringKey? = nil
    var footer: Text? = nil
    /// One short line that stays visible under the card (see `SettingsSection.note`).
    var note: Text? = nil
    var spacing: CGFloat = NoopMetrics.space3
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: NoopMetrics.space2) {
            if title != nil {
                SettingsGroupHeader(title: title, infoTitle: title, info: footer)
                SettingsList { content }
            } else {
                SettingsCardBody(infoTitle: title, info: footer) { content }
            }
            if let note {
                note
                    .settingsCaption()
                    .padding(.horizontal, 6)
            }
        }
    }
}

/// A switch row on a `SettingsSubGroup` card: the label at the setting size, with an optional hint under it.
struct SettingsSubToggle: View {
    var icon: SettingsIcon? = nil
    let title: LocalizedStringKey
    var hint: Text? = nil
    @Binding var isOn: Bool

    var body: some View {
        SettingsToggleRow(icon: icon, title: title, info: hint, isOn: $isOn)
    }
}

/// The label of a tappable row on a `SettingsSubGroup` card: title at the setting size, an optional hint
/// under it, an optional value and a chevron.
struct SettingsSubRowLabel: View {
    var icon: SettingsIcon? = nil
    let title: LocalizedStringKey
    var hint: Text? = nil
    var value: String? = nil
    var isDestructive = false

    var body: some View {
        SettingsLinkLabel(icon: icon,
                          title: isDestructive ? Text(title).foregroundColor(StrandPalette.statusCritical) : Text(title),
                          info: hint, value: value)
    }
}

/// A tappable row on a `SettingsSubGroup` card (see `SettingsSubRowLabel`).
struct SettingsSubAction: View {
    let title: LocalizedStringKey
    var hint: Text? = nil
    var value: String? = nil
    var role: ButtonRole? = nil
    let action: () -> Void

    var body: some View {
        Button(role: role, action: action) {
            SettingsSubRowLabel(title: title, hint: hint, value: value, isDestructive: role == .destructive)
        }
        .buttonStyle(.plain)
    }
}

/// A row on a `SettingsSubGroup` card that opens a page.
struct SettingsSubLink<Destination: View>: View {
    let title: LocalizedStringKey
    var hint: Text? = nil
    @ViewBuilder var destination: () -> Destination

    var body: some View {
        NavigationLink {
            destination()
        } label: {
            SettingsSubRowLabel(title: title, hint: hint)
        }
        .buttonStyle(.plain)
    }
}

/// The head of a settings group in the new design: the upper-case title, an optional action and the info
/// symbol that holds the group's explanation. Draws nothing when it has none of the three.
struct SettingsGroupHeader: View {
    var title: LocalizedStringKey? = nil
    var infoTitle: LocalizedStringKey? = nil
    var info: Text? = nil
    var action: (label: LocalizedStringKey, perform: () -> Void)? = nil

    var body: some View {
        if title != nil || info != nil || action != nil {
            HStack(alignment: .center, spacing: 2) {
                if let title {
                    Text(title)
                        .font(.system(.subheadline, weight: .semibold))
                        .foregroundStyle(StrandPalette.textSecondary)
                        .accessibilityAddTraits(.isHeader)
                }
                if let info {
                    SettingsInfoButton(title: infoTitle.map { Text($0) }, text: info)
                }
                Spacer(minLength: NoopMetrics.space2)
                if let action {
                    Button(action.label, action: action.perform)
                        .font(StrandFont.body.weight(.semibold))
                        .foregroundStyle(StrandPalette.accent)
                        .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 6)
        }
    }
}

/// A card without a name above it. Its info symbol sits in the card's top corner, over the first row's end.
struct SettingsCardBody<Content: View>: View {
    var infoTitle: LocalizedStringKey? = nil
    var info: Text? = nil
    @ViewBuilder let content: Content

    var body: some View {
        SettingsList {
            if let info {
                SettingsRowLabel(title: Text(infoTitle ?? "More information"), info: info)
            }
            content
        }
    }
}

/// The info symbol that keeps an explanation off the page until it is asked for.
struct SettingsInfoButton: View {
    var title: Text? = nil
    let text: Text
    @State private var shown = false

    var body: some View {
        Button { shown = true } label: {
            Image(systemName: "info.circle")
                .font(.system(.callout))
                .foregroundStyle(StrandPalette.textSecondary)
                .frame(width: 30, height: 24)
                .contentShape(Rectangle().inset(by: -10))
        }
        .buttonStyle(.borderless)
        .accessibilityLabel(Text("More information"))
        .popover(isPresented: $shown) {
            SettingsInfoBubble(title: title, text: text)
        }
    }
}

/// The explanation in a small bubble beside its symbol; it scrolls when it is long.
private struct SettingsInfoBubble: View {
    let title: Text?
    let text: Text

    var body: some View {
        ViewThatFits(in: .vertical) {
            words
            ScrollView { words }
        }
        .frame(width: 300)
        .frame(maxHeight: 420)
        .modifier(SettingsBubbleStaysSmall())
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let title {
                title.font(StrandFont.body.weight(.semibold)).foregroundStyle(StrandPalette.textPrimary)
            }
            text.font(StrandFont.subhead).foregroundStyle(StrandPalette.textSecondary)
        }
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
        .padding(NoopMetrics.space4)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// On a phone a popover would become a sheet; this keeps the bubble. The Mac has no such adaptation.
private struct SettingsBubbleStaysSmall: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 16.4, macOS 13.3, *) {
            content.presentationCompactAdaptation(.popover)
        } else {
            content
        }
    }
}
