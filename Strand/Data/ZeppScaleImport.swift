import Foundation
import StrandImport
import WhoopStore
import StrandCore

// ZeppScaleImport.swift — writing a Zepp / Zepp Life scale export into the body series.
//
// Weights go into the canonical weigh-in table (`bodyWeightEntry`, source `imported`) so the
// weight page, the energy model and Explore all see them; body fat goes in as a `body_fat`
// body-measurement marker under source `zepp`. Both tables upsert on their natural key
// (device + instant + source), so importing the same export twice changes nothing.
//
// One batch write rather than `logWeight` per row: a year of daily weigh-ins is hundreds of rows,
// and `logWeight` refreshes the repository and posts a Health write for each one.

extension Repository {
    struct ZeppImportOutcome: Equatable {
        var weights: Int
        var bodyFat: Int
    }

    func importZeppWeighIns(_ weighIns: [ZeppWeighIn]) async throws -> ZeppImportOutcome {
        guard !weighIns.isEmpty, let store = await storeHandle() else { return ZeppImportOutcome(weights: 0, bodyFat: 0) }
        let weightRows = weighIns.map { w -> BodyWeightRow in
            let epoch = Int(w.takenAt.timeIntervalSince1970)
            return BodyWeightRow(id: "zepp-\(epoch)",
                                 deviceId: WhoopStore.noopWeightSourceId,
                                 day: Self.localDayKey(w.takenAt),
                                 takenAt: epoch,
                                 weightKg: w.weightKg,
                                 source: BodyWeightRow.Source.imported.rawValue,
                                 note: "Zepp",
                                 waterMark: nil)
        }
        try await store.upsertBodyWeights(weightRows)
        var fatRows: [LabMarkerRow] = []
        for w in weighIns {
            guard let fat = w.bodyFatPct else { continue }
            fatRows += BodyPreparation.measurementRows(["body_fat": fat], deviceId: deviceId, takenAt: w.takenAt,
                                                       source: ZeppScaleImporter.sourceId, note: "Zepp")
        }
        if !fatRows.isEmpty { _ = try await store.upsertLabMarkers(fatRows) }
        await refresh()
        if let first = weighIns.map(\.takenAt).min() {
            scheduleEnergyRefresh(coveringStart: Int(first.timeIntervalSince1970))
        }
        return ZeppImportOutcome(weights: weightRows.count, bodyFat: fatRows.count)
    }
}
