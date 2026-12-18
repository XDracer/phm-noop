import Foundation

// Portions of this file are ported from whoop-formulas (https://github.com/majcheradam/whoop-formulas),
// Copyright (c) 2026 majcheradam, MIT License, which itself uses formulas and published constants from
// wearable5.0 (https://github.com/LeonardSEO/wearable5.0), Copyright (c) 2026 LeonardSEO, MIT License.
// Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated
// documentation files (the "Software"), to deal in the Software without restriction, including without limitation
// the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to
// permit persons to whom the Software is furnished to do so, subject to the following conditions: The above copyright
// notice and this permission notice shall be included in all copies or substantial portions of the Software.
// THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED.

/// "WHOOP-style" scores: open formulas fitted to WHOOP's published scores, opt-in from Settings.
///
/// whoop-formulas rebuilt recovery, sleep performance, sleep need, sleep debt, strain and HR zones from one wearer's
/// raw strap data and the scores WHOOP gave the same nights (660 cycles, fitted on earlier data and tested on later).
/// Against WHOOP on that wearer: recovery 4.3 points off (NOOP's Charge 13.2), sleep performance 1.6 (Rest 9.1),
/// sleep need 3 min (131), day strain 1.1 (4.7). These numbers are INHERITED from that repository, not measured here
/// (VALIDATION_PROTOCOL R7), and the constants are one person's. Closer to WHOOP is not the same as more accurate (R8):
/// this is an alternative reading, kept beside Forge's own scorers and never replacing them.
///
/// Scales: recovery and sleep performance 0-100 %, strain 0-21 (WHOOP's), sleep need and debt in minutes.
public enum WhoopStyleScores {

    // Constants from whoop-formulas constants.json (2026-12-17).
    enum K {
        static let recIntercept = 0.630701, recVs7 = 2.959245, recVs7Sq = 5.13287, recSleep = 0.196624
        static let recSleepBelow65 = 0.197666, recMedian7Below30 = -1.217057, recVs30Sq = 3.871758
        static let recVs30OverVar = 0.512569, recConsistency = -0.119744, recLogVar = -0.62106
        static let spAmplitude = 70.963977, spSteepness = 8.351301, spMidpoint = 0.448588
        static let spPerConsistency = 0.191134, spPerEfficiency = 0.373415, spOffset = -33.75389
        static let needBaseline = 469.768279, needDriftPerDay = -0.008665, needStrainFactor = 9.570884
        static let needStrainPower = -0.281572, needStrainExponent = 0.156237, debtCap = 127.8
        /// 2025-05-05 00:00 UTC, the day the sleep-need baseline was fitted from.
        static let needBaselineEpoch: TimeInterval = 1_746_403_200
        static let strainLogFactor = 8.531223, strainLoadFactor = 0.010644, strainFloor = 3.756623
        static let strainSteepness = 5.991151, strainThreshold = 0.31265, strainSoftness = 0.015
        static let defaultHRMax = 194.0
        static let zoneEdges = [0.4, 0.6, 0.7, 0.8, 0.9]
    }

    /// Nights of earlier HRV recovery needs before it reads at all.
    public static let minimumHRVHistory = 10

    static func median(_ v: [Double]) -> Double {
        let s = v.sorted(), n = s.count
        return n % 2 == 1 ? s[n / 2] : (s[n / 2 - 1] + s[n / 2]) / 2
    }

    static func sampleStdev(_ v: [Double]) -> Double {
        guard v.count > 1 else { return 0 }
        let m = v.reduce(0, +) / Double(v.count)
        return (v.reduce(0) { $0 + ($1 - m) * ($1 - m) } / Double(v.count - 1)).squareRoot()
    }

    /// Recovery, 0-100 %. `pastHRV` is the HRV (RMSSD, ms) of the nights before tonight, oldest first; the last 30
    /// are used. nil with fewer than `minimumHRVHistory` nights or a non-positive HRV. `consistency` nil or 0 counts as 80.
    public static func recovery(hrv: Double, sleepPerformance: Double, pastHRV: [Double],
                                consistency: Double? = nil) -> Double? {
        let past = pastHRV.filter { $0 > 0 && $0.isFinite }.suffix(30).map { log($0) }
        guard hrv > 0, hrv.isFinite, past.count >= minimumHRVHistory else { return nil }
        let vs7 = log(hrv) - median(Array(past.suffix(7)))
        let vs30 = log(hrv) - median(Array(past))
        let variability = max(sampleStdev(Array(past)), 1e-3)
        let sleep = (sleepPerformance - 75) / 10
        let c = (consistency ?? 0) > 0 ? consistency! : 80
        let z = K.recIntercept
            + K.recVs7 * vs7 + K.recVs7Sq * vs7 * vs7
            + K.recVs30Sq * vs30 * vs30 + K.recVs30OverVar * vs30 / variability
            + K.recMedian7Below30 * max(vs30 - vs7, 0)
            + K.recLogVar * log(variability / 0.15)
            + K.recSleep * sleep + K.recSleepBelow65 * min(sleep + 1, 0)
            + K.recConsistency * (c - 60) / 20
        return 100 / (1 + exp(-z))
    }

    /// Sleep performance, 0-100 %. Minutes asleep beyond the need add nothing. `consistency` nil or 0 counts as 80.
    public static func sleepPerformance(asleepMin: Double, needMin: Double, consistency: Double?,
                                        efficiencyPct: Double) -> Double {
        let share = needMin > 0 ? min(asleepMin / needMin, 1) : 1
        let c = (consistency ?? 0) > 0 ? consistency! : 80
        let v = K.spAmplitude / (1 + exp(-K.spSteepness * (share - K.spMidpoint)))
            + K.spPerConsistency * c + K.spPerEfficiency * efficiencyPct + K.spOffset
        return max(0, min(100, v))
    }

    /// Minutes of sleep debt carried into tonight from the previous main sleep, 0-127.8.
    public static func sleepDebt(previousNeedMin: Double, previousAsleepMin: Double,
                                 previousSleepPerformance: Double) -> Double {
        let share = previousSleepPerformance > 74 ? 9.0 / 14 : 0.5
        return max(0, min(K.debtCap, (share * (previousNeedMin - previousAsleepMin)).rounded(.down)))
    }

    /// Tonight's sleep need, minutes. `previousDayStrain` is on WHOOP's 0-21 scale.
    public static func sleepNeed(onset: Date, previousDayStrain: Double, debtMin: Double, napAsleepMin: Double = 0) -> Double {
        let s = max(previousDayStrain, 0.1)
        let days = ((onset.timeIntervalSince1970 - K.needBaselineEpoch) / 86_400).rounded(.down)
        let baseline = K.needBaseline + K.needDriftPerDay * days
        let fromStrain = K.needStrainFactor * pow(s, K.needStrainPower) * exp(K.needStrainExponent * s)
        return baseline + fromStrain + debtMin - napAsleepMin
    }

    /// Share of heart-rate reserve: 0 at resting, 1 at maximum.
    public static func reserve(_ hr: Double, rest: Double, hrMax: Double?) -> Double {
        (hr - rest) / ((hrMax ?? K.defaultHRMax) - rest)
    }

    /// Day or activity strain, 0-21, from evenly spaced heart-rate samples covering `minutes`.
    /// `rest` is the mean resting heart rate of the 28 nights before.
    public static func strain(hr: [Double], minutes: Double, rest: Double, hrMax: Double?) -> Double? {
        guard !hr.isEmpty, minutes > 0 else { return nil }
        var load = 0.0
        for h in hr {
            let x = max(-0.29, min(1.1, reserve(h, rest: rest, hrMax: hrMax)))
            let counts = 1 / (1 + exp(-max(-50, min(50, (x - K.strainThreshold) / K.strainSoftness))))
            load += exp(K.strainSteepness * (x - 0.5)) * counts
        }
        load *= minutes / Double(hr.count)
        return max(0, min(21, K.strainFloor + K.strainLogFactor * log1p(K.strainLoadFactor * load)))
    }

    /// Strain (0-21) from timestamped samples (unix seconds), each weighted by the time to the next one, capped at
    /// `maxGapSec` so time off the wrist adds nothing. The same per-minute load as `strain(hr:minutes:rest:hrMax:)`.
    public static func strain(samples: [(ts: Int, bpm: Double)], rest: Double, hrMax: Double?,
                              maxGapSec: Int = 10) -> Double? {
        guard samples.count > 1 else { return nil }
        var load = 0.0
        for i in 0..<(samples.count - 1) {
            let dt = min(max(samples[i + 1].ts - samples[i].ts, 0), maxGapSec)
            guard dt > 0 else { continue }
            let x = max(-0.29, min(1.1, reserve(samples[i].bpm, rest: rest, hrMax: hrMax)))
            let counts = 1 / (1 + exp(-max(-50, min(50, (x - K.strainThreshold) / K.strainSoftness))))
            load += exp(K.strainSteepness * (x - 0.5)) * counts * Double(dt) / 60
        }
        return max(0, min(21, K.strainFloor + K.strainLogFactor * log1p(K.strainLoadFactor * load)))
    }

    /// Where HR zones 1-5 start, in bpm: 40/60/70/80/90 % of heart-rate reserve.
    public static func zoneStarts(rest: Double, hrMax: Double) -> [Double] {
        K.zoneEdges.map { rest + $0 * (hrMax - rest) }
    }

    /// Strain on WHOOP's 0-21 scale as NOOP's 0-100 Effort scale, so the rings and history need no second scale.
    public static func effortScale(_ strain21: Double) -> Double { max(0, min(100, strain21 * 100 / 21)) }

    // MARK: - A run of nights, the way whoop-formulas' score.py walks a NOOP history

    public struct Night: Equatable, Sendable {
        public var onset: Date
        public var wake: Date
        /// Light + deep + REM minutes.
        public var asleepMin: Double
        public var efficiencyPct: Double
        public var hrv: Double?
        public var restingHR: Double?
        /// Strain (0-21) of the cycle that ended at this sleep, nil when unknown.
        public var previousDayStrain: Double?
        public var napAsleepMin: Double
        public init(onset: Date, wake: Date, asleepMin: Double, efficiencyPct: Double, hrv: Double?, restingHR: Double?,
                    previousDayStrain: Double? = nil, napAsleepMin: Double = 0) {
            self.onset = onset; self.wake = wake; self.asleepMin = asleepMin; self.efficiencyPct = efficiencyPct
            self.hrv = hrv; self.restingHR = restingHR; self.previousDayStrain = previousDayStrain
            self.napAsleepMin = napAsleepMin
        }
    }

    public struct NightScores: Equatable, Sendable {
        public let needMin: Double
        public let debtMin: Double
        public let sleepPerformance: Double
        public let recovery: Double?
        /// Mean resting HR of up to 28 earlier nights (or tonight's when there are none): strain's resting heart rate.
        public let restForStrain: Double?
    }

    /// Scores nights in order, oldest first. A night more than 36 h after the previous one starts a fresh chain
    /// (debt 0, previous strain 9), as score.py does. `consistency` is WHOOP's sleep consistency when known, else 80.
    public static func scoreNights(_ nights: [Night], priorHRV: [Double] = [], priorRestingHR: [Double] = [],
                                   consistency: Double? = nil) -> [NightScores] {
        var hrvHistory = priorHRV, rhrHistory = priorRestingHR
        var out: [NightScores] = []
        var prev: (wake: Date, need: Double, asleep: Double, sleep: Double)?
        for n in nights {
            let near = prev.map { n.onset.timeIntervalSince($0.wake) < 36 * 3600 } ?? false
            let debt = near ? sleepDebt(previousNeedMin: prev!.need, previousAsleepMin: prev!.asleep,
                                        previousSleepPerformance: prev!.sleep) : 0
            let need = sleepNeed(onset: n.onset, previousDayStrain: near ? (n.previousDayStrain ?? 9) : 9,
                                 debtMin: debt, napAsleepMin: near ? n.napAsleepMin : 0)
            let sp = sleepPerformance(asleepMin: n.asleepMin, needMin: need, consistency: consistency,
                                      efficiencyPct: n.efficiencyPct)
            let rec = n.hrv.flatMap { recovery(hrv: $0, sleepPerformance: sp, pastHRV: hrvHistory, consistency: consistency) }
            let recentRHR = rhrHistory.suffix(28)
            let rest = recentRHR.isEmpty ? n.restingHR : recentRHR.reduce(0, +) / Double(recentRHR.count)
            out.append(NightScores(needMin: need, debtMin: debt, sleepPerformance: sp, recovery: rec, restForStrain: rest))
            if let h = n.hrv, h > 0 { hrvHistory.append(h) }
            if let r = n.restingHR, r > 0 { rhrHistory.append(r) }
            prev = (n.wake, need, n.asleepMin, sp)
        }
        return out
    }
}
