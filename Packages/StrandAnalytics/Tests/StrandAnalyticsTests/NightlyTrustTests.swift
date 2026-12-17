import XCTest
@testable import StrandAnalytics

/// Mirrors suprfire/noop's `NightlyTrustTest.kt`: off-wrist nights, PPG-rebuilt nights, gravity dropouts and
/// channels a device never carries.
final class NightlyTrustTests: XCTestCase {
    private let win = 3600 * 10

    private func clean() -> NightlyTrust.Inputs {
        NightlyTrust.Inputs(windowSec: win, hrSecondsCovered: Int(Double(win) * 0.97), ppgFillSeconds: 0,
                            gravityTs: Array(0...win), skinSamples: win / 60, spo2Samples: win / 300,
                            respSamples: win / 60, bedSec: Double(win) * 0.9, wristOffSecInBed: 0)
    }

    private func score(_ i: NightlyTrust.Inputs) -> Int { NightlyTrust.evaluate(i)!.score }

    func testCleanNightScoresHigh() {
        let r = NightlyTrust.evaluate(clean())!
        XCTAssertGreaterThanOrEqual(r.score, 95)
        XCTAssertEqual(r.wearFraction!, 1, accuracy: 0.001)
    }

    func testNoWindowReturnsNil() {
        var i = clean(); i.windowSec = 0
        XCTAssertNil(NightlyTrust.evaluate(i))
    }

    func testOffWristNightLowersScoreAndReportsWearFraction() {
        var i = clean(); i.wristOffSecInBed = Double(win) * 0.45
        let r = NightlyTrust.evaluate(i)!
        XCTAssertEqual(r.wearFraction!, 0.5, accuracy: 0.001)
        XCTAssertLessThan(r.score, score(clean()) - 10)
    }

    func testNoSessionsLeavesWearNilNotZero() {
        var i = clean(); i.bedSec = 0
        let r = NightlyTrust.evaluate(i)!
        XCTAssertNil(r.wearFraction)
        XCTAssertGreaterThanOrEqual(r.score, 95)
    }

    func testPpgOnlyNightScoresLowerThanSensorNight() {
        var heavy = clean()
        heavy.hrSecondsCovered = Int(Double(win) * 0.10)
        heavy.ppgFillSeconds = Int(Double(win) * 0.87)
        XCTAssertLessThan(score(heavy), score(clean()) - 5)
    }

    func testFillInsideToleranceIsFree() {
        var tol = clean()
        tol.hrSecondsCovered = Int(Double(win) * 0.70)
        tol.ppgFillSeconds = Int(Double(win) * 0.27)
        XCTAssertGreaterThanOrEqual(score(tol), score(clean()) - 1)
    }

    func testLongGravityGapCostsTrust() {
        var hole = clean(); hole.gravityTs = Array(0...win).filter { !(4000...5800).contains($0) }
        XCTAssertLessThan(score(hole), score(clean()) - 3)
    }

    func testSparseGravitySpanScoresLower() {
        var sparse = clean(); sparse.gravityTs = Array(0...(win / 60))
        XCTAssertLessThan(score(sparse), score(clean()) - 3)
    }

    func testDeviceWithoutThermalChannelsIsNotPenalized() {
        var strapOnly = clean(); strapOnly.skinSamples = 0; strapOnly.spo2Samples = 0
        XCTAssertGreaterThanOrEqual(score(strapOnly), score(clean()) - 1)
    }

    func testPresentButSparseExtrasCostLessThanDense() {
        var sparse = clean(); sparse.skinSamples = 2; sparse.spo2Samples = 1; sparse.respSamples = 3
        XCTAssertLessThan(score(sparse), score(clean()))
    }

    func testWearFractionIsClamped() {
        var i = clean(); i.wristOffSecInBed = Double(win)
        let w = NightlyTrust.evaluate(i)!.wearFraction!
        XCTAssertTrue((0...1).contains(w))
    }

    func testZeroCoverageStaysInRange() {
        let r = NightlyTrust.evaluate(.init(windowSec: win, hrSecondsCovered: 0, gravityTs: [0, win]))!
        XCTAssertTrue((0...100).contains(r.score))
    }

    func testSingleGravitySampleIsAsUninformativeAsNone() {
        var none = clean(); none.gravityTs = []
        var one = clean(); one.gravityTs = [1000]
        XCTAssertEqual(score(none), score(one))
    }
}
