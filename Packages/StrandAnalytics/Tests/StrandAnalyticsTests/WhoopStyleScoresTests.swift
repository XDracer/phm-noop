import XCTest
@testable import StrandAnalytics

/// Reference values are the outputs of whoop-formulas' own `python3 formulas.py` and README examples (2026-12-17),
/// so the Swift port cannot drift from the formulas it carries.
final class WhoopStyleScoresTests: XCTestCase {
    private let past: [Double] = Array(repeating: [48.0, 50, 47, 52, 49, 51, 50], count: 5).flatMap { $0 }

    func testMatchesTheReferenceImplementation() throws {
        XCTAssertEqual(try XCTUnwrap(WhoopStyleScores.recovery(hrv: 55, sleepPerformance: 85, pastHRV: past)), 97.2, accuracy: 0.05)
        XCTAssertEqual(WhoopStyleScores.sleepPerformance(asleepMin: 450, needMin: 500, consistency: 60, efficiencyPct: 92), 81.4, accuracy: 0.05)
        let debt = WhoopStyleScores.sleepDebt(previousNeedMin: 510, previousAsleepMin: 420, previousSleepPerformance: 70)
        XCTAssertEqual(debt, 45)
        let onset = Date(timeIntervalSince1970: 1_796_083_200)   // 2026-12-01 00:00 UTC
        XCTAssertEqual(WhoopStyleScores.sleepNeed(onset: onset, previousDayStrain: 12, debtMin: debt), 540.8, accuracy: 0.05)
        XCTAssertEqual(try XCTUnwrap(WhoopStyleScores.strain(hr: Array(repeating: 65, count: 1440), minutes: 1440, rest: 63, hrMax: nil)), 3.8, accuracy: 0.05)
        let withWorkout = Array(repeating: 65.0, count: 1380) + Array(repeating: 160.0, count: 60)
        XCTAssertEqual(try XCTUnwrap(WhoopStyleScores.strain(hr: withWorkout, minutes: 1440, rest: 63, hrMax: nil)), 14.9, accuracy: 0.05)
        XCTAssertEqual(try XCTUnwrap(WhoopStyleScores.strain(hr: Array(repeating: 150, count: 45), minutes: 45, rest: 60, hrMax: 190)), 11.6, accuracy: 0.05)
        XCTAssertEqual(WhoopStyleScores.zoneStarts(rest: 60, hrMax: 190), [112, 138, 151, 164, 177])
    }

    func testRecoveryWaitsForTenNightsOfHistory() {
        XCTAssertNil(WhoopStyleScores.recovery(hrv: 50, sleepPerformance: 80, pastHRV: Array(past.prefix(9))))
        XCTAssertNotNil(WhoopStyleScores.recovery(hrv: 50, sleepPerformance: 80, pastHRV: Array(past.prefix(10))))
    }

    func testANightRunCarriesDebtAndHistory() {
        var nights: [WhoopStyleScores.Night] = []
        for i in 0..<12 {
            let onset = Date(timeIntervalSince1970: 1_796_083_200 + Double(i) * 86_400 - 3600)
            nights.append(.init(onset: onset, wake: onset.addingTimeInterval(7.5 * 3600), asleepMin: 400,
                                efficiencyPct: 90, hrv: 50, restingHR: 55, previousDayStrain: 10))
        }
        let scores = WhoopStyleScores.scoreNights(nights)
        XCTAssertEqual(scores.count, 12)
        XCTAssertEqual(scores[0].debtMin, 0)
        XCTAssertGreaterThan(scores[1].debtMin, 0)
        XCTAssertNil(scores[9].recovery)
        XCTAssertNotNil(scores[10].recovery)
        XCTAssertEqual(scores[11].restForStrain ?? 0, 55, accuracy: 1e-9)
    }
}
