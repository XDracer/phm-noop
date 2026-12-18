import Foundation
#if canImport(ZIPFoundation)
import ZIPFoundation
#endif

// MARK: - Zepp / Zepp Life smart-scale import (source "zepp")
//
// The Zepp app (Amazfit scales) and Zepp Life (Mi scales) export the account's data from
// Profile → Settings → Export data. The body file (`BODY_<id>.csv` / `BODY.csv`) holds one row per
// weigh-in: a time, the weight in kg and the scale's body-composition estimates
// (`time,weight,height,bmi,fatRate,bodyWaterRate,boneMass,metabolism,muscleRate,visceralFat,...`).
//
// The parser is deliberately loose about the exact shape, since the header has changed across app
// versions: it looks for any CSV with a time-like column and a weight column, reads the time as
// epoch seconds, epoch milliseconds or a date string, and the optional body-fat percentage. Rows
// with no usable weight are skipped and counted, never fatal.
//
// Zepp's export zip is usually password-protected (the password is shown in the app). An encrypted
// zip cannot be read here, so the user unzips it first and picks the CSV (or a plain zip of it).

/// One weigh-in from a Zepp body export.
public struct ZeppWeighIn: Sendable, Equatable {
    public var takenAt: Date
    public var weightKg: Double
    /// Body fat, percent (nil when the scale had no impedance reading).
    public var bodyFatPct: Double?

    public init(takenAt: Date, weightKg: Double, bodyFatPct: Double? = nil) {
        self.takenAt = takenAt
        self.weightKg = weightKg
        self.bodyFatPct = bodyFatPct
    }
}

public struct ZeppScaleImportResult: Sendable, Equatable {
    public var weighIns: [ZeppWeighIn]
    public var skippedRows: Int
    public var filesRead: Int

    public var earliest: Date? { weighIns.map(\.takenAt).min() }
    public var latest: Date? { weighIns.map(\.takenAt).max() }
}

public enum ZeppScaleImportError: Error, LocalizedError, Equatable {
    /// The zip is encrypted (Zepp's export password) or unreadable.
    case unreadableZip
    /// No CSV with a time and a weight column was found.
    case noBodyFile

    public var errorDescription: String? {
        switch self {
        case .unreadableZip:
            return "The zip could not be opened. Zepp protects its export with a password: unzip it first, then pick the BODY .csv."
        case .noBodyFile:
            return "No weigh-ins found. Pick the BODY .csv from the Zepp export."
        }
    }
}

public enum ZeppScaleImporter {
    /// Storage source token for rows written from this import.
    public static let sourceId = "zepp"

    static let timeKeys = ["time", "timestamp", "date", "datetime", "date_time", "measure_time",
                           "measurement_time", "generated_time", "generatedtime", "time_stamp"]
    static let weightKeys = ["weight", "weight_kg", "weightkg", "body_weight", "body_weight_kg"]
    static let weightLbKeys = ["weight_lb", "weight_lbs", "weightlb"]
    static let fatKeys = ["fatrate", "fat_rate", "body_fat", "body_fat_pct", "bodyfat", "fat_pct",
                          "body_fat_rate", "bodyfatrate"]

    // MARK: Entry points

    /// Reads a picked file: a CSV, or a plain (unencrypted) zip holding the export.
    public static func parse(url: URL) throws -> ZeppScaleImportResult {
        var isDir: ObjCBool = false
        if FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir), isDir.boolValue {
            let files = (FileManager.default.enumerator(at: url, includingPropertiesForKeys: nil)?
                .compactMap { $0 as? URL } ?? [])
                .filter { $0.pathExtension.lowercased() == "csv" }
            return try parse(csvFiles: files.compactMap { u in (try? Data(contentsOf: u)).map { (u.lastPathComponent, $0) } })
        }
        let data = try Data(contentsOf: url)
        if isZip(data) {
            return try parse(csvFiles: try zipCSVs(url: url))
        }
        return try parse(csvFiles: [(url.lastPathComponent, data)])
    }

    /// Parses named CSV payloads and keeps the ones that look like a body file. A file whose name
    /// says BODY is preferred, so a profile file that also carries a weight never doubles in.
    public static func parse(csvFiles: [(name: String, data: Data)]) throws -> ZeppScaleImportResult {
        let named = csvFiles.filter { $0.name.lowercased().contains("body") }
        let candidates = named.isEmpty ? csvFiles : named
        var all: [ZeppWeighIn] = []
        var skipped = 0
        var used = 0
        for file in candidates {
            guard let one = parseCSV(file.data) else { continue }
            all += one.weighIns
            skipped += one.skippedRows
            used += 1
        }
        guard used > 0 else { throw ZeppScaleImportError.noBodyFile }
        // One reading per instant (the same file picked twice, or BODY + a copy).
        var seen = Set<Int>()
        let unique = all.sorted { $0.takenAt < $1.takenAt }.filter {
            seen.insert(Int($0.takenAt.timeIntervalSince1970)).inserted
        }
        guard !unique.isEmpty else { throw ZeppScaleImportError.noBodyFile }
        return ZeppScaleImportResult(weighIns: unique, skippedRows: skipped, filesRead: used)
    }

    /// One CSV. Nil when it has no time + weight columns (not a body file).
    static func parseCSV(_ data: Data) -> (weighIns: [ZeppWeighIn], skippedRows: Int)? {
        let bytes = BOM.stripUTF8(data)
        guard let text = String(data: bytes, encoding: .utf8) ?? String(data: bytes, encoding: .isoLatin1) else { return nil }
        let table = CSVTable(text: text)
        let headers = Set(table.normalizedHeaders)
        guard let timeKey = timeKeys.first(where: headers.contains) else { return nil }
        let kgKey = weightKeys.first(where: headers.contains)
        let lbKey = weightLbKeys.first(where: headers.contains)
        guard kgKey != nil || lbKey != nil else { return nil }
        let fatKey = fatKeys.first(where: headers.contains)

        var out: [ZeppWeighIn] = []
        var skipped = 0
        for row in table.rows {
            guard let when = parseTime(row[timeKey]) else { skipped += 1; continue }
            var kg: Double?
            if let k = kgKey { kg = number(row[k]) }
            if kg == nil, let l = lbKey, let lb = number(row[l]) { kg = lb * 0.45359237 }
            guard let weight = kg, weight >= 20, weight <= 350 else { skipped += 1; continue }
            var fat: Double?
            if let f = fatKey, let v = number(row[f]), v > 1, v < 75 { fat = v }
            out.append(ZeppWeighIn(takenAt: when, weightKg: (weight * 100).rounded() / 100, bodyFatPct: fat))
        }
        return (out, skipped)
    }

    // MARK: Cells

    static func number(_ raw: String?) -> Double? {
        guard var s = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty else { return nil }
        s = s.replacingOccurrences(of: ",", with: ".")
        guard let v = Double(s), v.isFinite else { return nil }
        return v
    }

    /// Epoch seconds, epoch milliseconds, or a date string (local time when it carries no zone).
    static func parseTime(_ raw: String?) -> Date? {
        guard let s = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty else { return nil }
        if let v = Double(s), v > 0 {
            let seconds = v > 100_000_000_000 ? v / 1000 : v
            // 2000-01-01 ... 2100-01-01: anything else is not a timestamp.
            guard seconds > 946_684_800, seconds < 4_102_444_800 else { return nil }
            return Date(timeIntervalSince1970: seconds)
        }
        let iso = ISO8601DateFormatter()
        if let d = iso.date(from: s) { return d }
        for format in dateFormats {
            let f = DateFormatter()
            f.locale = Locale(identifier: "en_US_POSIX")
            f.timeZone = .current
            f.dateFormat = format
            if let d = f.date(from: s) { return d }
        }
        return nil
    }

    static let dateFormats = [
        "yyyy-MM-dd HH:mm:ssZ", "yyyy-MM-dd HH:mm:ss Z", "yyyy-MM-dd HH:mm:ssXXXXX",
        "yyyy-MM-dd'T'HH:mm:ss.SSSZ", "yyyy-MM-dd'T'HH:mm:ssZ",
        "yyyy-MM-dd HH:mm:ss", "yyyy-MM-dd'T'HH:mm:ss", "yyyy-MM-dd HH:mm",
        "yyyy/MM/dd HH:mm:ss", "yyyy/MM/dd HH:mm", "dd/MM/yyyy HH:mm:ss", "dd/MM/yyyy HH:mm",
        "yyyy-MM-dd", "yyyy/MM/dd", "dd/MM/yyyy",
    ]

    // MARK: Zip

    static func isZip(_ data: Data) -> Bool {
        data.count >= 4 && data.prefix(4).elementsEqual([0x50, 0x4B, 0x03, 0x04])
    }

    static func zipCSVs(url: URL) throws -> [(name: String, data: Data)] {
        #if canImport(ZIPFoundation)
        let archive: Archive
        do { archive = try Archive(url: url, accessMode: .read) } catch { throw ZeppScaleImportError.unreadableZip }
        var files: [(name: String, data: Data)] = []
        for entry in archive where entry.type == .file && entry.path.lowercased().hasSuffix(".csv") {
            var buffer = Data()
            do {
                _ = try archive.extract(entry, skipCRC32: false) { buffer.append($0) }
            } catch {
                // An encrypted entry fails here (ZIPFoundation has no password support).
                throw ZeppScaleImportError.unreadableZip
            }
            files.append(((entry.path as NSString).lastPathComponent, buffer))
        }
        return files
        #else
        throw ZeppScaleImportError.unreadableZip
        #endif
    }
}
