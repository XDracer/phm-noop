import Foundation

// MARK: - Zepp / Zepp Life full export import
//
// Zepp → Profile → Settings → Export data sends a (password-protected) zip of CSV folders, one per
// category, under an account-id folder. Column layouts (public, read from real exports):
//
//   ACTIVITY        date,steps,distance,runDistance,calories                  (one row per day)
//   HEARTRATE_AUTO  date,time,heartRate                                        (local wall clock)
//   HEARTRATE       time,heartRate                                             (manual spot checks)
//   SLEEP           date,deepSleepTime,shallowSleepTime,wakeTime,start,stop,REMTime,naps
//                   (minutes; start/stop carry an explicit "+0000")
//   SLEEP_MINUTE    date,time,stage[,hr,respiratory_rate]                      (LIGHT|DEEP|REM|WAKE, local)
//   SPORT           type,startTime,sportTime(s),maxPace,minPace,distance(m),avgPace,calories
//   BODY            time,weight,height,bmi,fatRate,bodyWaterRate,boneMass,metabolism,muscleRate,visceralFat
//
// Everything maps onto shapes NOOP already stores: day rows and sleep sessions use the Mi Band
// import's models (Zepp Life is the same Huami ecosystem), weigh-ins the scale import's, workouts
// the activity-file import's. ACTIVITY_MINUTE / ACTIVITY_STAGE are skipped: they repeat the daily
// totals at finer grain and would double-count.

public struct ZeppWorkout: Sendable, Equatable {
    public var start: Date
    public var durationS: Int
    /// NOOP sport name ("Running", "Walking", "Cycling", "Activity").
    public var sport: String
    public var zeppType: Int
    public var distanceM: Double?
    public var energyKcal: Double?
}

/// A body-composition value beyond weight and body fat, keyed like the metric series.
public struct ZeppBodyPoint: Sendable, Equatable {
    public var day: String
    public var key: String
    public var value: Double
}

public struct ZeppExportResult: Sendable, Equatable {
    public var days: [XiaomiDailyRow]
    public var sleeps: [XiaomiSleepSession]
    public var weighIns: [ZeppWeighIn]
    public var bodyPoints: [ZeppBodyPoint]
    public var workouts: [ZeppWorkout]
    public var heartRateSamples: Int
    /// Categories found in the export, for the summary line.
    public var categories: [String]

    public var isEmpty: Bool { days.isEmpty && sleeps.isEmpty && weighIns.isEmpty && workouts.isEmpty }

    public var summary: ImportSummary {
        let dates = days.map(\.dayStart) + sleeps.map(\.wakeTime) + weighIns.map(\.takenAt) + workouts.map(\.start)
        return ImportSummary(sourceKind: .xiaomiBand,
                             recordCount: days.count + sleeps.count + weighIns.count + workouts.count,
                             earliest: dates.min(), latest: dates.max(),
                             countsByCategory: ["days": days.count, "sleepSessions": sleeps.count,
                                                "weighIns": weighIns.count, "workouts": workouts.count])
    }
}

public enum ZeppExportImporter {
    static let categories = ["ACTIVITY_MINUTE", "ACTIVITY_STAGE", "ACTIVITY", "SLEEP_MINUTE", "SLEEP",
                             "HEARTRATE_AUTO", "HEARTRATE", "BODY", "SPORT", "USER", "HEALTH_DATA"]

    // MARK: Entry points

    /// A picked file: the Zepp zip (with its password when it has one), a folder, or one CSV.
    public static func parse(url: URL, password: String?, calendar: Calendar = .current) throws -> ZeppExportResult {
        var isDir: ObjCBool = false
        if FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir), isDir.boolValue {
            let files = (FileManager.default.enumerator(at: url, includingPropertiesForKeys: nil)?
                .compactMap { $0 as? URL } ?? [])
                .filter { $0.pathExtension.lowercased() == "csv" }
            return parse(files: files.compactMap { u in
                (try? Data(contentsOf: u)).map { (u.path, $0) }
            }, calendar: calendar)
        }
        let data = try Data(contentsOf: url, options: .mappedIfSafe)
        if ZeppScaleImporter.isZip(data) {
            let zip = try ZipCryptoReader(data: data)
            var files: [(String, Data)] = []
            for entry in zip.entries where !entry.isDirectory && entry.path.lowercased().hasSuffix(".csv") {
                // macOS "__MACOSX/._x.csv" resource forks are not CSVs.
                if entry.path.contains("__MACOSX") || (entry.path as NSString).lastPathComponent.hasPrefix("._") { continue }
                files.append((entry.path, try zip.contents(of: entry, password: password)))
            }
            return parse(files: files, calendar: calendar)
        }
        return parse(files: [(url.lastPathComponent, data)], calendar: calendar)
    }

    /// Category for one CSV path: the folder it sits in, else its file-name prefix.
    static func category(of path: String) -> String? {
        let parts = path.split(separator: "/").map { String($0).uppercased() }
        for part in parts.dropLast().reversed() where categories.contains(part) { return part }
        let file = (parts.last ?? "").replacingOccurrences(of: ".CSV", with: "")
        // Longest match, so ACTIVITY_MINUTE_123.csv is not read as ACTIVITY.
        return categories.filter { file == $0 || file.hasPrefix($0 + "_") }.max { $0.count < $1.count }
    }

    public static func parse(files: [(path: String, data: Data)], calendar: Calendar = .current) -> ZeppExportResult {
        var byCategory: [String: [Data]] = [:]
        var loose: [(String, Data)] = []
        for f in files {
            if let c = category(of: f.path) { byCategory[c, default: []].append(f.data) } else { loose.append((f.path, f.data)) }
        }
        let dayFmt = DateFormatter()
        dayFmt.locale = Locale(identifier: "en_US_POSIX"); dayFmt.calendar = calendar
        dayFmt.timeZone = calendar.timeZone; dayFmt.dateFormat = "yyyy-MM-dd"
        let localFmt = DateFormatter()
        localFmt.locale = Locale(identifier: "en_US_POSIX"); localFmt.timeZone = calendar.timeZone
        localFmt.dateFormat = "yyyy-MM-dd HH:mm"

        func tables(_ c: String) -> [CSVTable] {
            (byCategory[c] ?? []).compactMap { d in
                let b = BOM.stripUTF8(d)
                return (String(data: b, encoding: .utf8) ?? String(data: b, encoding: .isoLatin1)).map { CSVTable(text: $0) }
            }
        }
        func num(_ s: String?) -> Double? { ZeppScaleImporter.number(s) }
        func local(_ date: String?, _ time: String?) -> Date? {
            guard let d = date?.trimmingCharacters(in: .whitespaces), var t = time?.trimmingCharacters(in: .whitespaces),
                  !d.isEmpty, !t.isEmpty else { return nil }
            if t.count > 5 { t = String(t.prefix(5)) }   // "HH:mm:ss" → minute grain
            return localFmt.date(from: "\(d) \(t)")
        }

        var days: [String: XiaomiDailyRow] = [:]
        func row(_ day: String) -> XiaomiDailyRow {
            if let r = days[day] { return r }
            let start = dayFmt.date(from: day) ?? Date(timeIntervalSince1970: 0)
            return XiaomiDailyRow(day: day, dayStart: start)
        }

        // ACTIVITY (daily totals)
        for t in tables("ACTIVITY") {
            for r in t.rows {
                guard let day = r["date"]?.trimmingCharacters(in: .whitespaces), dayFmt.date(from: day) != nil else { continue }
                let steps = num(r["steps"]).map { Int($0) }
                let dist = num(r["distance"])
                let kcal = num(r["calories"])
                if (steps ?? 0) == 0 && (dist ?? 0) == 0 && (kcal ?? 0) == 0 { continue }
                var x = row(day)
                x.steps = steps; x.distanceM = dist; x.activeKcal = kcal
                days[day] = x
            }
        }

        // Heart rate (all-day auto + manual)
        var hr: [(Date, Int)] = []
        for t in tables("HEARTRATE_AUTO") {
            for r in t.rows {
                guard let when = local(r["date"], r["time"]), let v = num(r["heartrate"]), v >= 25, v <= 230 else { continue }
                hr.append((when, Int(v)))
            }
        }
        for t in tables("HEARTRATE") {
            for r in t.rows {
                guard let when = ZeppScaleImporter.parseTime(r["time"]), let v = num(r["heartrate"]), v >= 25, v <= 230 else { continue }
                hr.append((when, Int(v)))
            }
        }
        hr.sort { $0.0 < $1.0 }
        var hrByDay: [String: [Int]] = [:]
        for (when, v) in hr { hrByDay[dayFmt.string(from: when), default: []].append(v) }
        for (day, values) in hrByDay where !values.isEmpty {
            var x = row(day)
            x.avgHr = Int((Double(values.reduce(0, +)) / Double(values.count)).rounded())
            x.minHr = values.min(); x.maxHr = values.max()
            days[day] = x
        }

        // Sleep stages per minute
        var minutes: [(Date, XiaomiSleepStage, Int?)] = []
        for t in tables("SLEEP_MINUTE") {
            for r in t.rows {
                guard let when = local(r["date"], r["time"]) else { continue }
                let stage: XiaomiSleepStage
                switch (r["stage"] ?? "").trimmingCharacters(in: .whitespaces).uppercased() {
                case "DEEP", "4": stage = .deep
                case "LIGHT", "SHALLOW", "5": stage = .light
                case "REM", "8": stage = .rem
                case "WAKE", "AWAKE", "7": stage = .awake
                default: continue
                }
                minutes.append((when, stage, num(r["hr"]).map { Int($0) }))
            }
        }
        minutes.sort { $0.0 < $1.0 }

        // Sleep sessions
        var sleeps: [XiaomiSleepSession] = []
        for t in tables("SLEEP") {
            for r in t.rows {
                guard let start = ZeppScaleImporter.parseTime(r["start"]), let stop = ZeppScaleImporter.parseTime(r["stop"]),
                      stop > start, stop.timeIntervalSince(start) < 20 * 3600 else { continue }
                let deep = num(r["deepsleeptime"]) ?? 0, light = num(r["shallowsleeptime"]) ?? 0
                let rem = num(r["remtime"]) ?? 0, wake = num(r["waketime"]) ?? 0
                guard deep + light + rem > 0 else { continue }   // sentinel "no sleep" row
                let inWindow = slice(minutes, from: start, to: stop) { $0.0 }
                var stages: [XiaomiSleepStageInterval] = []
                for m in inWindow {
                    let end = min(m.0.addingTimeInterval(60), stop)
                    if var last = stages.last, last.stage == m.1, abs(last.end.timeIntervalSince(m.0)) < 1 {
                        last.end = end; stages[stages.count - 1] = last
                    } else {
                        stages.append(XiaomiSleepStageInterval(stage: m.1, start: m.0, end: end))
                    }
                }
                var sleepHr = inWindow.compactMap(\.2)
                if sleepHr.isEmpty { sleepHr = slice(hr, from: start, to: stop) { $0.0 }.map(\.1) }
                let sorted = sleepHr.sorted()
                // Resting HR ≈ the mean of the lowest tenth of the night (a single minimum is noise).
                let low = sorted.prefix(max(1, sorted.count / 10))
                let rhr = low.isEmpty ? nil : Int((Double(low.reduce(0, +)) / Double(low.count)).rounded())
                let session = XiaomiSleepSession(
                    bedtime: start, wakeTime: stop, deepMin: deep, lightMin: light, remMin: rem, awakeMin: wake,
                    avgHr: sleepHr.isEmpty ? nil : Int((Double(sleepHr.reduce(0, +)) / Double(sleepHr.count)).rounded()),
                    minHr: rhr, maxHr: sorted.last, stages: stages)
                sleeps.append(session)
                // The night belongs to the morning it ends on.
                let day = dayFmt.string(from: stop)
                var x = row(day)
                x.totalSleepMin = (x.totalSleepMin ?? 0) + deep + light + rem
                x.deepMin = (x.deepMin ?? 0) + deep
                x.lightMin = (x.lightMin ?? 0) + light
                x.remMin = (x.remMin ?? 0) + rem
                x.awakeMin = (x.awakeMin ?? 0) + wake
                if let rhr { x.restingHr = min(x.restingHr ?? rhr, rhr) }
                days[day] = x
            }
        }
        var seenSleep = Set<Int>()
        sleeps = sleeps.sorted { $0.bedtime < $1.bedtime }.filter { seenSleep.insert(Int($0.bedtime.timeIntervalSince1970)).inserted }

        // Workouts
        var workouts: [ZeppWorkout] = []
        for t in tables("SPORT") {
            for r in t.rows {
                guard let start = ZeppScaleImporter.parseTime(r["starttime"]),
                      let secs = num(r["sporttime_s"] ?? r["sporttimes"] ?? r["sporttime"]), secs >= 60 else { continue }
                let type = Int(num(r["type"]) ?? 0)
                workouts.append(ZeppWorkout(start: start, durationS: Int(secs), sport: sport(forZeppType: type),
                                            zeppType: type,
                                            distanceM: num(r["distance_m"] ?? r["distancem"] ?? r["distance"]).flatMap { $0 > 0 ? $0 : nil },
                                            energyKcal: num(r["calories_kcal"] ?? r["calorieskcal"] ?? r["calories"]).flatMap { $0 > 0 ? $0 : nil }))
            }
        }

        // Body
        var weighIns: [ZeppWeighIn] = []
        var bodyPoints: [ZeppBodyPoint] = []
        let bodyData = (byCategory["BODY"] ?? []) + loose.map(\.1)
        for d in bodyData {
            guard let parsed = ZeppScaleImporter.parseCSV(d) else { continue }
            weighIns += parsed.weighIns
            let b = BOM.stripUTF8(d)
            guard let text = String(data: b, encoding: .utf8) else { continue }
            for r in CSVTable(text: text).rows {
                guard let when = ZeppScaleImporter.parseTime(r["time"] ?? r["timestamp"]),
                      let w = num(r["weight"]), w >= 20 else { continue }
                let day = dayFmt.string(from: when)
                func add(_ key: String, _ v: Double?, _ range: ClosedRange<Double>) {
                    if let v, range.contains(v) { bodyPoints.append(ZeppBodyPoint(day: day, key: key, value: v)) }
                }
                add("bmi", num(r["bmi"]), 10...70)
                add("body_water_pct", num(r["bodywaterrate"]), 20...80)
                add("bone_mass_kg", num(r["bonemass"]), 0.5...8)
                add("bmr_kcal", num(r["metabolism"]), 600...5000)
                // Mi/Amazfit scales write muscle MASS (kg) under "muscleRate"; a value that cannot be
                // a mass for this weight is read as a percentage instead.
                let muscle = num(r["musclerate"]).flatMap { m -> Double? in
                    guard m > 0, m < w else { return nil }
                    return m > w * 0.5 ? m : w * m / 100
                }
                add("muscle_mass_kg", muscle, 10...150)
                add("visceral_fat", num(r["visceralfat"]), 1...59)
            }
        }
        var seenW = Set<Int>()
        weighIns = weighIns.sorted { $0.takenAt < $1.takenAt }.filter { seenW.insert(Int($0.takenAt.timeIntervalSince1970)).inserted }
        var seenB = Set<String>()
        bodyPoints = bodyPoints.reversed().filter { seenB.insert($0.day + $0.key).inserted }.reversed()

        return ZeppExportResult(days: days.values.sorted { $0.day < $1.day }, sleeps: sleeps, weighIns: weighIns,
                                bodyPoints: bodyPoints, workouts: workouts.sorted { $0.start < $1.start },
                                heartRateSamples: hr.count, categories: byCategory.keys.sorted())
    }

    /// The rows of a time-sorted array in [from, to), by binary search: a year of minute-grain
    /// sleep stages is ~500k rows, and a linear scan per night made the import quadratic.
    static func slice<T>(_ rows: [T], from: Date, to: Date, at time: (T) -> Date) -> ArraySlice<T> {
        func lowerBound(_ d: Date) -> Int {
            var lo = 0, hi = rows.count
            while lo < hi { let mid = (lo + hi) / 2; if time(rows[mid]) < d { lo = mid + 1 } else { hi = mid } }
            return lo
        }
        return rows[lowerBound(from)..<max(lowerBound(from), lowerBound(to))]
    }

    /// Zepp/Huami sport codes checked against real exports by average speed (1 outdoor run,
    /// 8 treadmill, 6 walk, 9 outdoor ride, 10 indoor ride). Other codes stay "Activity".
    public static func sport(forZeppType code: Int) -> String {
        switch code {
        case 1, 8: return "Running"
        case 6: return "Walking"
        case 9, 10: return "Cycling"
        default: return "Activity"
        }
    }
}
