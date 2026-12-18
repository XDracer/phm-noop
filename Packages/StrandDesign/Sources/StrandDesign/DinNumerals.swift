import SwiftUI
#if canImport(CoreText)
import CoreText
#endif

/// PHM "Pro" look: score figures in D-DIN, the DIN-1451 face sports trackers set their numbers in.
/// D-DIN is © 2017 Datto Inc., SIL Open Font License 1.1 (Resources/Fonts/D-DIN-OFL.txt); it is bundled
/// unmodified under its Reserved Font Name.
///
/// Registered from this package's bundle at first use, so no Info.plist entry is needed and a missing
/// file just falls back to SF Rounded.
public enum DinNumerals {
    /// The Night look (PHM) writes its figures in D-DIN; every other look keeps SF Rounded.
    public static var enabled: Bool { NoopVisualStyle.skin == .forge && NoopVisualStyle.forgeProfile == .night }

    private static let registered: Bool = {
        #if canImport(CoreText)
        var ok = false
        for name in ["D-DIN", "D-DIN-Bold"] {
            if let url = Bundle.module.url(forResource: name, withExtension: "otf", subdirectory: "Fonts")
                ?? Bundle.module.url(forResource: name, withExtension: "otf") {
                CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
                ok = true
            }
        }
        return ok
        #else
        return false
        #endif
    }()

    /// D-DIN at `size` when the look asks for it (bold from semibold up), else nil.
    static func font(_ size: CGFloat, weight: Font.Weight) -> Font? {
        guard enabled, registered else { return nil }
        // Large figures are set bold, as on a sports tracker's score screen; small ones follow the weight.
        let bold = size >= 24 || weight == .semibold || weight == .bold || weight == .heavy || weight == .black
        return .custom(bold ? "D-DIN-Bold" : "D-DIN", fixedSize: size)
    }
}
