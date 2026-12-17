import Foundation

/// Nightly data trust: one 0–100 score per scored night for how far that night's data can be trusted, plus the
/// share of the bed window the strap was worn.
///
/// Ported from suprfire/noop `noopmod` (Android, `NightlyTrust.kt`, PolyForm Noncommercial 1.0.0). Pure: the
/// caller gathers the coverage counts from streams it already holds.
///
/// Components and weights (absent components drop out and the rest renormalize, so a WHOOP 4.0 night is not
/// marked down for channels it never carries):
/// - wear .30: 1 − off-wrist seconds in bed / bed seconds. Absent without a matched bed window.
/// - hr .30: wall-seconds with heart rate / window, full marks at 90 %.
/// - fill .15: how much of the covered night is PPG-derived rather than strap-reported (up to 30 % is free).
///   Absent when nothing was filled.
/// - gravity .15: span of the gravity samples over the window (full at 50 %), halved by any hole over 20 min.
/// - extras .10: skin temperature, SpO₂ and respiration presence, against one sample per 5 minutes.
public enum NightlyTrust {

    public struct Inputs: Equatable, Sendable {
        public var windowSec: Int
        /// Distinct wall-seconds carrying strap-reported heart rate.
        public var hrSecondsCovered: Int
        /// Seconds whose heart rate exists only as a PPG-derived fill.
        public var ppgFillSeconds: Int
        /// Gravity sample timestamps in Unix seconds, any order.
        public var gravityTs: [Int]
        public var skinSamples: Int
        public var spo2Samples: Int
        public var respSamples: Int
        /// Matched-sleep bed seconds; 0 when the night has no sessions.
        public var bedSec: Double
        /// Seconds of the bed window the strap reported off the wrist.
        public var wristOffSecInBed: Double

        public init(windowSec: Int, hrSecondsCovered: Int, ppgFillSeconds: Int = 0, gravityTs: [Int] = [],
                    skinSamples: Int = 0, spo2Samples: Int = 0, respSamples: Int = 0,
                    bedSec: Double = 0, wristOffSecInBed: Double = 0) {
            self.windowSec = windowSec
            self.hrSecondsCovered = hrSecondsCovered
            self.ppgFillSeconds = ppgFillSeconds
            self.gravityTs = gravityTs
            self.skinSamples = skinSamples
            self.spo2Samples = spo2Samples
            self.respSamples = respSamples
            self.bedSec = bedSec
            self.wristOffSecInBed = wristOffSecInBed
        }
    }

    public struct Result: Equatable, Sendable {
        public let score: Int
        /// Share of the bed window worn, 0–1; nil without a bed window.
        public let wearFraction: Double?
    }

    static let wearWeight = 0.30
    static let hrWeight = 0.30
    static let fillWeight = 0.15
    static let gravityWeight = 0.15
    static let extrasWeight = 0.10

    static let hrFullCoverage = 0.90
    static let fillTolerance = 0.30
    static let gravityFullSpan = 0.50
    static let gravityMaxGapSec = 20 * 60
    static let extrasTargetSec = 300.0

    public static func evaluate(_ input: Inputs) -> Result? {
        guard input.windowSec > 0 else { return nil }
        let window = Double(input.windowSec)

        let wear: Double? = input.bedSec > 0
            ? clamp(1 - input.wristOffSecInBed / input.bedSec) : nil

        // Fill seconds count toward coverage here but are judged under `fill`, so a night rebuilt entirely
        // from PPG cannot buy heart-rate coverage with what `fill` marks down.
        let covered = min(max(0, input.hrSecondsCovered) + max(0, input.ppgFillSeconds), input.windowSec)
        let hr = min(1, Double(covered) / window / hrFullCoverage)

        let fill: Double? = input.ppgFillSeconds > 0 && covered > 0
            ? clamp(1 - (Double(input.ppgFillSeconds) / Double(covered) - fillTolerance) / (1 - fillTolerance))
            : nil

        var gravity: Double?
        if input.gravityTs.count >= 2 {
            let ts = input.gravityTs.sorted()
            let span = Double(max(0, ts[ts.count - 1] - ts[0])) / window
            var largestGap = 0
            for k in 1..<ts.count { largestGap = max(largestGap, ts[k] - ts[k - 1]) }
            gravity = min(1, span / gravityFullSpan) * (largestGap > gravityMaxGapSec ? 0.5 : 1)
        }

        let target = window / extrasTargetSec
        let parts = [input.skinSamples, input.spo2Samples, input.respSamples]
            .filter { $0 > 0 }
            .map { min(1, Double($0) / target) }
        let extras: Double? = parts.isEmpty ? nil : parts.reduce(0, +) / Double(parts.count)

        var numerator = hrWeight * hr, denominator = hrWeight
        for (weight, value) in [(wearWeight, wear), (fillWeight, fill), (gravityWeight, gravity), (extrasWeight, extras)] {
            if let value { numerator += weight * value; denominator += weight }
        }
        let score = Int((100 * numerator / denominator).rounded())
        return Result(score: min(100, max(0, score)), wearFraction: wear)
    }

    private static func clamp(_ x: Double) -> Double { min(1, max(0, x)) }
}
