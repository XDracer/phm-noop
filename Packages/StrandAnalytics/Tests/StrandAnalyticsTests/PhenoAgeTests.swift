import XCTest
@testable import StrandAnalytics

final class PhenoAgeTests: XCTestCase {
    /// A healthy 50-year-old with mid-range markers.
    private func typical(age: Double = 50) -> PhenoAge.Inputs {
        PhenoAge.Inputs(albuminGL: 45, creatinineUmolL: 80, glucoseMmolL: 5.0, crpMgL: 1.0,
                        lymphocytePercent: 30, mcvFL: 90, rdwPercent: 13, alkalinePhosphataseUL: 70,
                        wbc10e9L: 6, ageYears: age)
    }

    /// Mid-range markers read a few years younger than the calendar (the model is anchored on NHANES III, where
    /// the average 50-year-old carries worse markers than these): 41.9 by hand from Levine's equations.
    func testTypicalMarkersLandNearChronologicalAge() {
        let r = PhenoAge.evaluate(typical())!
        XCTAssertEqual(r.phenoAge, 41.89, accuracy: 0.05)
        XCTAssertEqual(r.difference, r.phenoAge - 50, accuracy: 1e-9)
        XCTAssertTrue((0..<1).contains(r.mortalityScore))
    }

    func testWorseMarkersAgeTheBlood() {
        var bad = typical()
        bad.crpMgL = 10; bad.rdwPercent = 15.5; bad.glucoseMmolL = 7; bad.albuminGL = 38
        XCTAssertGreaterThan(PhenoAge.evaluate(bad)!.phenoAge, PhenoAge.evaluate(typical())!.phenoAge + 5)
    }

    func testOlderPersonOlderBloodAge() {
        XCTAssertGreaterThan(PhenoAge.evaluate(typical(age: 70))!.phenoAge, PhenoAge.evaluate(typical(age: 40))!.phenoAge)
    }

    func testMissingOrNonsenseInputsGiveNil() {
        var zero = typical(); zero.wbc10e9L = 0
        XCTAssertNil(PhenoAge.evaluate(zero))
        XCTAssertNil(PhenoAge.evaluate(typical(age: 12)))
    }

    func testUnitConversions() {
        XCTAssertEqual(PhenoAge.canonical(4.5, key: "albumin", unit: "g/dL")!, 45, accuracy: 1e-9)
        XCTAssertEqual(PhenoAge.canonical(1.0, key: "creatinine", unit: "mg/dL")!, 88.42, accuracy: 1e-9)
        XCTAssertEqual(PhenoAge.canonical(90, key: "fasting_glucose", unit: "mg/dL")!, 4.995, accuracy: 0.01)
        XCTAssertEqual(PhenoAge.canonical(0.3, key: "crp", unit: "mg/dL")!, 3, accuracy: 1e-9)
        XCTAssertEqual(PhenoAge.canonical(6200, key: "wbc", unit: "/µL")!, 6.2, accuracy: 1e-9)
        XCTAssertNil(PhenoAge.canonical(1, key: "albumin", unit: "furlongs"))
    }

    func testInputsFromLatestReadingsConvertUnitsAndReportMissing() {
        var latest: [String: (value: Double, unit: String)] = [
            "albumin": (4.4, "g/dL"), "creatinine": (0.9, "mg/dL"), "fasting_glucose": (90, "mg/dL"),
            "crp": (1.0, "mg/L"), "lymphocyte_pct": (30, "%"), "mcv": (90, "fL"), "rdw": (13, "%"),
            "alp": (70, "U/L"),
        ]
        let partial = PhenoAge.inputs(latest: latest, ageYears: 40)
        XCTAssertNil(partial.inputs)
        XCTAssertEqual(partial.missing, ["wbc"])
        latest["wbc"] = (6000, "/µL")
        let full = PhenoAge.inputs(latest: latest, ageYears: 40)
        XCTAssertEqual(full.missing, [])
        XCTAssertEqual(full.inputs?.albuminGL ?? 0, 44, accuracy: 1e-9)
        XCTAssertEqual(full.inputs?.wbc10e9L ?? 0, 6, accuracy: 1e-9)
        XCTAssertNotNil(full.inputs.flatMap(PhenoAge.evaluate))
    }
}
