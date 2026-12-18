import XCTest
@testable import StrandImport

final class ZeppExportImporterTests: XCTestCase {
    private var paris: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Paris")!
        return c
    }

    private func csv(_ s: String) -> Data { Data(s.utf8) }

    func testReadsEveryCategoryOfAnExport() {
        let r = ZeppExportImporter.parse(files: [
            ("123/ACTIVITY/ACTIVITY_1.csv", csv("date,steps,distance,runDistance,calories\n2026-01-06,8000,6000,500,320\n2026-01-07,0,0,0,0\n")),
            ("123/ACTIVITY_MINUTE/ACTIVITY_MINUTE_1.csv", csv("date,time,steps\n2026-01-06,10:00,99999\n")),
            ("123/SLEEP/SLEEP_1.csv", csv("date,deepSleepTime,shallowSleepTime,wakeTime,start,stop,REMTime,naps\n2026-01-06,60,200,10,2026-01-06 22:00:00+0000,2026-01-07 05:00:00+0000,80,\n2026-01-05,0,0,0,2026-01-05 00:00:00+0000,2026-01-05 00:00:00+0000,0,\n")),
            ("123/SLEEP_MINUTE/SLEEP_MINUTE_1.csv", csv("date,time,stage,hr\n2026-01-06,23:00,LIGHT,58\n2026-01-06,23:01,LIGHT,56\n2026-01-06,23:02,DEEP,50\n")),
            ("123/HEARTRATE_AUTO/HEARTRATE_AUTO_1.csv", csv("date,time,heartRate\n2026-01-06,10:00,70\n2026-01-06,11:00,90\n")),
            ("123/BODY/BODY_1.csv", csv("time,weight,height,bmi,fatRate,bodyWaterRate,boneMass,metabolism,muscleRate,visceralFat\n2026-01-06 01:39:37+0000,78.3,180,24.2,21.5,55.1,3.1,1700,58.2,9\n")),
            ("123/SPORT/SPORT_1.csv", csv("type,startTime,sportTime(s),maxPace,minPace,distance(m),avgPace,calories(kcal)\n1,2026-01-06 17:00:00+0000,1800,0,0,5000,0,350\n")),
        ], calendar: paris)

        let jan6 = r.days.first { $0.day == "2026-01-06" }
        XCTAssertEqual(jan6?.steps, 8000)          // the daily total, not the minute file
        XCTAssertEqual(jan6?.avgHr, 80)
        let jan7 = r.days.first { $0.day == "2026-01-07" }
        XCTAssertEqual(jan7?.totalSleepMin, 340)   // the night belongs to the morning it ends on
        XCTAssertNil(jan7?.steps)                  // an all-zero activity row is no reading

        XCTAssertEqual(r.sleeps.count, 1)          // the sentinel "no sleep" row is dropped
        XCTAssertEqual(r.sleeps[0].stages.map(\.stage), [.light, .deep])
        XCTAssertEqual(r.sleeps[0].stages[0].start, Date(timeIntervalSince1970: 1_767_736_800)) // 23:00 Paris

        XCTAssertEqual(r.weighIns.first?.weightKg, 78.3)
        XCTAssertEqual(r.weighIns.first?.bodyFatPct, 21.5)
        XCTAssertTrue(r.bodyPoints.contains(ZeppBodyPoint(day: "2026-01-06", key: "muscle_mass_kg", value: 58.2)))

        XCTAssertEqual(r.workouts.first?.sport, "Running")
        XCTAssertEqual(r.workouts.first?.durationS, 1800)
        XCTAssertEqual(r.workouts.first?.distanceM, 5000)
    }

    func testCategoryPrefersTheLongestName() {
        XCTAssertEqual(ZeppExportImporter.category(of: "1/ACTIVITY_MINUTE_9.csv"), "ACTIVITY_MINUTE")
        XCTAssertEqual(ZeppExportImporter.category(of: "1/ACTIVITY_9.csv"), "ACTIVITY")
        XCTAssertEqual(ZeppExportImporter.category(of: "1/SLEEP/whatever.csv"), "SLEEP")
    }

    /// `zip -0 -P s3cret` of 1/BODY/BODY_1.csv ("time,weight\n1700000000,78.5\n"), the
    /// ZipCrypto scheme Zepp's export uses (data-descriptor flag set, as `zip` writes it).
    private let lockedZip = Data(base64Encoded: "UEsDBAoACQAAALdVkl2y1paeKAAAABwAAAARAAAAMS9CT0RZL0JPRFlfMS5jc3ap/fBHWbSuun3o4QCC+kkr6QelWWP6mQo+Y8/wSCS/Gd8XwNP8BJ3OUEsHCLLWlp4oAAAAHAAAAFBLAQIeAwoACQAAALdVkl2y1paeKAAAABwAAAARAAAAAAAAAAAAAACkgQAAAAAxL0JPRFkvQk9EWV8xLmNzdlBLBQYAAAAAAQABAD8AAABnAAAAAAA=")!

    func testZipCryptoDecryptsWithThePassword() throws {
        let zip = try ZipCryptoReader(data: lockedZip)
        XCTAssertTrue(zip.isEncrypted)
        let entry = try XCTUnwrap(zip.entries.first)
        let text = String(decoding: try zip.contents(of: entry, password: "s3cret"), as: UTF8.self)
        XCTAssertEqual(text, "time,weight\n1700000000,78.5\n")
        XCTAssertThrowsError(try zip.contents(of: entry, password: "nope")) {
            XCTAssertEqual($0 as? ZipCryptoError, .wrongPassword)
        }
        XCTAssertThrowsError(try zip.contents(of: entry, password: nil)) {
            XCTAssertEqual($0 as? ZipCryptoError, .passwordRequired)
        }
        XCTAssertThrowsError(try ZipCryptoReader(data: Data("not a zip".utf8))) {
            XCTAssertEqual($0 as? ZipCryptoError, .notAZip)
        }
    }
}
