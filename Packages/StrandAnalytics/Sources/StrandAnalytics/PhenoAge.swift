import Foundation

/// Blood age: Levine's Phenotypic Age from nine routine blood markers and chronological age.
///
/// Levine ME et al. (2018), "An epigenetic biomarker of aging for lifespan and healthspan", Aging 10(4):573-591,
/// supplementary equations. The markers are combined into a 10-year mortality score, which is mapped back to the
/// age at which an average person carries that score. An orientation figure for a personal logbook, not a
/// diagnosis.
///
/// Inputs are in SI units as the Lab Book stores them; `Inputs.converting` accepts the common US units too.
public enum PhenoAge {

    public struct Inputs: Equatable, Sendable {
        /// Albumin, g/L.
        public var albuminGL: Double
        /// Creatinine, µmol/L.
        public var creatinineUmolL: Double
        /// Fasting glucose, mmol/L.
        public var glucoseMmolL: Double
        /// C-reactive protein, mg/L.
        public var crpMgL: Double
        /// Lymphocytes, % of white cells.
        public var lymphocytePercent: Double
        /// Mean corpuscular volume, fL.
        public var mcvFL: Double
        /// Red cell distribution width, %.
        public var rdwPercent: Double
        /// Alkaline phosphatase, U/L.
        public var alkalinePhosphataseUL: Double
        /// White blood cells, 10⁹/L (= 1000 cells/µL).
        public var wbc10e9L: Double
        /// Chronological age in years.
        public var ageYears: Double

        public init(albuminGL: Double, creatinineUmolL: Double, glucoseMmolL: Double, crpMgL: Double,
                    lymphocytePercent: Double, mcvFL: Double, rdwPercent: Double, alkalinePhosphataseUL: Double,
                    wbc10e9L: Double, ageYears: Double) {
            self.albuminGL = albuminGL
            self.creatinineUmolL = creatinineUmolL
            self.glucoseMmolL = glucoseMmolL
            self.crpMgL = crpMgL
            self.lymphocytePercent = lymphocytePercent
            self.mcvFL = mcvFL
            self.rdwPercent = rdwPercent
            self.alkalinePhosphataseUL = alkalinePhosphataseUL
            self.wbc10e9L = wbc10e9L
            self.ageYears = ageYears
        }
    }

    public struct Result: Equatable, Sendable {
        /// Phenotypic (blood) age in years.
        public let phenoAge: Double
        /// Blood age minus chronological age: negative is younger.
        public let difference: Double
        /// The model's 10-year mortality score, 0–1.
        public let mortalityScore: Double
    }

    /// The marker keys the Lab Book uses, in the order of `Inputs`.
    public static let markerKeys = ["albumin", "creatinine", "fasting_glucose", "crp", "lymphocyte_pct",
                                    "mcv", "rdw", "alp", "wbc"]

    static let gamma = 0.0076927

    public static func evaluate(_ i: Inputs) -> Result? {
        let values = [i.albuminGL, i.creatinineUmolL, i.glucoseMmolL, i.crpMgL, i.lymphocytePercent, i.mcvFL,
                      i.rdwPercent, i.alkalinePhosphataseUL, i.wbc10e9L, i.ageYears]
        guard values.allSatisfy({ $0.isFinite && $0 > 0 }), i.ageYears >= 18, i.ageYears <= 110,
              i.lymphocytePercent <= 100 else { return nil }
        // CRP enters as ln(mg/dL); a reading below the assay floor is clamped so the log stays finite.
        let crpMgDL = max(i.crpMgL / 10, 0.01)
        let xb = -19.907
            - 0.0336 * i.albuminGL
            + 0.0095 * i.creatinineUmolL
            + 0.1953 * i.glucoseMmolL
            + 0.0954 * log(crpMgDL)
            - 0.0120 * i.lymphocytePercent
            + 0.0268 * i.mcvFL
            + 0.3306 * i.rdwPercent
            + 0.00188 * i.alkalinePhosphataseUL
            + 0.0554 * i.wbc10e9L
            + 0.0804 * i.ageYears
        let mortality = 1 - exp(-exp(xb) * (exp(120 * gamma) - 1) / gamma)
        guard mortality > 0, mortality < 1 else { return nil }
        let age = 141.50225 + log(-0.00553 * log(1 - mortality)) / 0.090165
        guard age.isFinite else { return nil }
        return Result(phenoAge: age, difference: age - i.ageYears, mortalityScore: mortality)
    }

    /// Converts a reading to the unit `Inputs` expects, or nil when the unit is not recognised.
    public static func canonical(_ value: Double, key: String, unit: String) -> Double? {
        let u = unit.lowercased().replacingOccurrences(of: " ", with: "").replacingOccurrences(of: "μ", with: "µ")
        switch key {
        case "albumin":
            if u == "g/l" { return value }
            if u == "g/dl" { return value * 10 }
        case "creatinine":
            if u == "µmol/l" || u == "umol/l" { return value }
            if u == "mg/dl" { return value * 88.42 }
        case "fasting_glucose":
            if u == "mmol/l" { return value }
            if u == "mg/dl" { return value / 18.016 }
            if u == "g/l" { return value * 1000 / 18.016 / 10 }
        case "crp":
            if u == "mg/l" { return value }
            if u == "mg/dl" { return value * 10 }
        case "lymphocyte_pct", "rdw":
            if u == "%" || u.isEmpty { return value }
        case "mcv":
            if u == "fl" || u == "µm3" || u == "µm³" || u.isEmpty { return value }
        case "alp":
            if u == "u/l" || u == "iu/l" || u == "ui/l" { return value }
        case "wbc":
            if u == "10^9/l" || u == "10⁹/l" || u == "g/l" || u == "x10^9/l" || u == "10^3/µl" || u == "10³/µl"
                || u == "k/µl" || u == "giga/l" { return value }
            if u == "/µl" || u == "/mm3" || u == "/mm³" { return value / 1000 }
        default:
            break
        }
        return nil
    }

    /// Builds the inputs from the latest reading of each marker (value plus the unit it was logged in).
    /// `missing` lists the marker keys that are absent or in a unit that cannot be converted, in `markerKeys` order.
    public static func inputs(latest: [String: (value: Double, unit: String)],
                              ageYears: Double) -> (inputs: Inputs?, missing: [String]) {
        var v: [String: Double] = [:]
        var missing: [String] = []
        for key in markerKeys {
            if let r = latest[key], let c = canonical(r.value, key: key, unit: r.unit) { v[key] = c } else { missing.append(key) }
        }
        guard missing.isEmpty else { return (nil, missing) }
        return (Inputs(albuminGL: v["albumin"]!, creatinineUmolL: v["creatinine"]!, glucoseMmolL: v["fasting_glucose"]!,
                       crpMgL: v["crp"]!, lymphocytePercent: v["lymphocyte_pct"]!, mcvFL: v["mcv"]!,
                       rdwPercent: v["rdw"]!, alkalinePhosphataseUL: v["alp"]!, wbc10e9L: v["wbc"]!,
                       ageYears: ageYears), [])
    }
}
