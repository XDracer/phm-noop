import Foundation
import StrandImport
import WhoopStore
import StrandCore

// ZeppImport.swift — writing a Zepp / Zepp Life export into NOOP's stores.
//
// Days (steps, distance, calories, heart rate, sleep totals) and nights (with the minute-grain
// hypnogram) go through the Mi Band import's writer under the same `xiaomi-band` source: Zepp Life
// is the same Huami ecosystem and the rows have the same shape, so Explore, the Mi Band page and
// the correlation scan read them with no new plumbing. Workouts land beside file-imported ones
// (`activity-file`, source `zepp`), the extra body-composition values as `zepp` metric points.
//
// Weights go into the canonical weigh-in table (`bodyWeightEntry`, source `imported`) so the
// weight page, the energy model and Explore all see them; body fat goes in as a `body_fat`
// body-measurement marker under source `zepp`. Both tables upsert on their natural key
// (device + instant + source), so importing the same export twice changes nothing.
//
// One batch write rather than `logWeight` per row: a year of daily weigh-ins is hundreds of rows,
// and `logWeight` refreshes the repository and posts a Health write for each one.

extension Repository {
    struct ZeppExportOutcome: Equatable {
        var days: Int
        var sleeps: Int
        var workouts: Int
        var weights: Int
        var bodyFat: Int
    }

    /// Everything in a parsed Zepp export. Idempotent: every table upserts on a natural key.
    func importZeppExport(_ r: ZeppExportResult) async throws -> ZeppExportOutcome {
        guard let store = await storeHandle() else { throw CocoaError(.fileReadUnknown) }
        if !r.days.isEmpty || !r.sleeps.isEmpty {
            try await XiaomiImporter.persist(XiaomiImportResult(days: r.days, sleeps: r.sleeps, summary: r.summary),
                                             into: store)
        }
        if !r.bodyPoints.isEmpty {
            _ = try await store.upsertMetricSeries(r.bodyPoints.map { MetricPoint(day: $0.day, key: $0.key, value: $0.value) },
                                               deviceId: ZeppScaleImporter.sourceId)
        }
        if !r.workouts.isEmpty {
            let rows = r.workouts.map { w in
                WorkoutRow(startTs: Int(w.start.timeIntervalSince1970),
                           endTs: Int(w.start.timeIntervalSince1970) + w.durationS,
                           sport: w.sport,
                           source: ZeppScaleImporter.sourceId,
                           durationS: Double(w.durationS),
                           energyKcal: w.energyKcal,
                           avgHr: nil,
                           maxHr: nil,
                           strain: nil,                 // a summary row has no HR to price an Effort from
                           distanceM: w.distanceM,
                           zonesJSON: nil,
                           notes: "Zepp",
                           steps: nil)
            }
            _ = try await store.upsertWorkouts(rows, deviceId: ActivityFileImporter.sourceId)
        }
        let scale = try await importZeppWeighIns(r.weighIns)
        try? await store.checkpointWAL()
        if r.weighIns.isEmpty { await refresh() }
        return ZeppExportOutcome(days: r.days.count, sleeps: r.sleeps.count, workouts: r.workouts.count,
                                 weights: scale.weights, bodyFat: scale.bodyFat)
    }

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
