import Foundation
import StrandDesign

/// PHM build defaults: the data features of the app start on. `register(defaults:)` never overrides a choice the
/// wearer made, so every switch still turns off from Settings and stays off.
enum PHMDefaults {
    static let values: [String: Any] = [
        PuffinExperiment.whoopStyleScoresKey: true,          // WHOOP-style recovery, Rest and Effort
        PuffinExperiment.stressPersonalBaselineKey: true,    // Lab: personal stress baseline
        PuffinExperiment.exerciseVO2maxKey: true,            // Lab: training-based VO2max
        PuffinExperiment.effortStrengthBonusKey: true,       // Lab: rated strength sessions in Effort
        PuffinExperiment.whoop4Spo2CandidateKey: true,       // Lab: blood oxygen on a WHOOP 4.0 (marked unconfirmed)
        RhythmAgeFeature.defaultsKey: true,                  // Lab: daily rhythm
        PuffinExperiment.motionAwareWakeKey: true,           // motion-aware wake detection
        PuffinExperiment.autoDetectWorkoutsKey: true,        // detect workouts automatically
        PuffinExperiment.keepRealtimeForDataKey: true,       // continuous HRV capture...
        PuffinExperiment.continuousHrvOvernightOnlyKey: true, // ...overnight only, to spare the strap's battery
        HydrationStore.enabledKey: true,                     // hydration tracking
        ChartStyle.storageKey: ChartStyle.pro.rawValue,      // the Pro data colours of the Night look
        UnitPrefs.effortScaleKey: EffortScale.whoop.rawValue, // Effort on the 0–21 axis, as on PHM
    ]

    static func register(_ defaults: UserDefaults = .standard) {
        defaults.register(defaults: values)
    }
}
