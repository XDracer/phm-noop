import XCTest
@testable import StrandImport

final class ZeppScaleImporterTests: XCTestCase {
    private let body = """
    time,weight,height,bmi,fatRate,bodyWaterRate,boneMass,metabolism,muscleRate,visceralFat,impedance
    1700000000,78.35,180,24.2,21.5,55.1,3.1,1700,58.2,9,500
    2023-11-15 07:30:12+0000,78.1,180,24.1,0.0,0,0,0,0,0,0
    1700100000000,78.0,180,24.0,21.0,55,3,1700,58,9,500
    1700000000,78.35,180,24.2,21.5,55.1,3.1,1700,58.2,9,500
    bad,1,,,,,,,,,
    """

    func testReadsTheBodyFileAndIgnoresTheProfileFile() throws {
        let r = try ZeppScaleImporter.parse(csvFiles: [
            ("BODY_123.csv", Data(body.utf8)),
            ("USER_123.csv", Data("time,weight\n1700000000,99".utf8)),
        ])
        XCTAssertEqual(r.filesRead, 1)
        XCTAssertEqual(r.skippedRows, 1)
        // The duplicated instant collapses to one reading.
        XCTAssertEqual(r.weighIns.count, 3)
        XCTAssertEqual(r.weighIns[0].takenAt, Date(timeIntervalSince1970: 1_700_000_000))
        XCTAssertEqual(r.weighIns[0].weightKg, 78.35)
        XCTAssertEqual(r.weighIns[0].bodyFatPct, 21.5)
        // A zero body-fat (no impedance) is no reading.
        XCTAssertNil(r.weighIns[1].bodyFatPct)
        // Milliseconds are read as milliseconds.
        XCTAssertEqual(r.weighIns[2].takenAt, Date(timeIntervalSince1970: 1_700_100_000))
    }

    func testSemicolonFileWithDecimalCommas() throws {
        let r = try ZeppScaleImporter.parse(csvFiles: [
            ("body.csv", Data("Date;Weight (kg);Body Fat (%)\n2024-01-02;80,5;22,1\n".utf8)),
        ])
        XCTAssertEqual(r.weighIns.count, 1)
        XCTAssertEqual(r.weighIns[0].weightKg, 80.5)
        XCTAssertEqual(r.weighIns[0].bodyFatPct, 22.1)
    }

    func testAFileWithoutWeighInsIsRejected() {
        XCTAssertThrowsError(try ZeppScaleImporter.parse(csvFiles: [("x.csv", Data("a,b\n1,2".utf8))])) {
            XCTAssertEqual($0 as? ZeppScaleImportError, .noBodyFile)
        }
    }
}
