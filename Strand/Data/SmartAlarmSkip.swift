import Foundation

/// "Skip the next alarm" without switching the alarm off (an Aura feature, rebuilt here).
///
/// Holds the one scheduled fire the wearer chose to skip. `NextStrapAlarm.resolve` hands it to
/// `AppModel.nextSmartAlarmDate`, which steps over that exact fire, so the strap, the backup
/// notification and every readout move to the following alarm together. Once the skipped moment has
/// passed the entry is stale and ignored, and the schedule is back as it was with nothing to undo.
enum SmartAlarmSkip {
    /// Epoch seconds of the skipped fire; 0 means nothing is skipped. Read by `@AppStorage` on the alarm screen.
    static let key = "smartAlarm.skippedFire"

    /// The skipped fire, or nil when none is set or it is already in the past.
    static func pending(now: Date = Date(), defaults: UserDefaults = .standard) -> Date? {
        let epoch = defaults.double(forKey: key)
        guard epoch > 0 else { return nil }
        let fire = Date(timeIntervalSince1970: epoch)
        return fire > now ? fire : nil
    }

    static func skip(_ fire: Date, defaults: UserDefaults = .standard) {
        defaults.set(fire.timeIntervalSince1970, forKey: key)
    }

    static func clear(defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: key)
    }
}
