import AppIntents
import Foundation
import StrandCore
import WhoopStore

/// Records a weigh-in sent from Shortcuts. Built for scales that only talk to their own app (the Amazfit /
/// Zepp Smart Scale): Zepp writes the weigh-in to Apple Health, and a Shortcut ("Find Health Samples" →
/// "Log a Weigh-in") hands it to NOOP. Shortcuts reads Health itself, so this works on a sideloaded build signed
/// with a free Apple ID, where NOOP's own HealthKit access is unavailable.
///
/// Sending the same sample twice is harmless: a reading with the same weight within two minutes of one already
/// stored for that day is skipped, so the Shortcut can simply run every time the Zepp app closes.
@available(macOS 13.0, *)
struct LogWeighInIntent: AppIntent {
    static var title: LocalizedStringResource = "Log a Weigh-in"
    static var description = IntentDescription("Save a weight in kilograms, for example the latest one your Zepp scale wrote to Apple Health.")
    /// The live `AppModel` (and its store) exists only in the app's own process, so the app opens to save it.
    static var openAppWhenRun = true

    @Parameter(title: "Weight (kg)")
    var kilograms: Double

    @Parameter(title: "Measured at")
    var measuredAt: Date?

    static var parameterSummary: some ParameterSummary {
        Summary("Log \(\.$kilograms) kg") { \.$measuredAt }
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let model = AppModel.shared else { return .result(dialog: "Open the app once, then run this again.") }
        guard kilograms >= 20, kilograms <= 400 else { return .result(dialog: "That weight looks wrong (kg).") }
        let at = measuredAt ?? Date()
        let kg = (kilograms * 100).rounded() / 100
        let repo = model.repo
        if let store = await repo.storeHandle() {
            let day = Repository.localDayKey(at)
            let stored = (try? await store.bodyWeights(deviceId: WhoopStore.noopWeightSourceId, from: day, to: day)) ?? []
            let stamp = Int(at.timeIntervalSince1970)
            if stored.contains(where: { abs($0.weightKg - kg) < 0.05 && abs($0.takenAt - stamp) <= 120 }) {
                return .result(dialog: "Already saved.")
            }
        }
        guard await repo.logWeight(kg: kg, at: at, note: "Zepp", source: .manual) != nil else {
            return .result(dialog: "The weigh-in could not be saved.")
        }
        return .result(dialog: "Weigh-in saved.")
    }
}
