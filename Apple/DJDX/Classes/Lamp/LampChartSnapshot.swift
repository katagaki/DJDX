import Foundation

struct LampChartSnapshot: Equatable, Sendable {
    static let minimumSampleSize = 5
    static let lampOrder: [String] = [
        "FAILED", "ASSIST CLEAR", "EASY CLEAR", "CLEAR", "HARD CLEAR", "EX HARD CLEAR", "FULLCOMBO CLEAR"
    ]

    let players: Int
    let lamps: [Int]
    let scores: [LampScoreBucket]
    let maxScore: Int
    let generatedAt: Int?

    static let clearRateWeights: [Double] = [0.0, 0.6, 0.8, 1.0, 1.0, 1.0, 1.0]

    var clearRate: Double {
        let weighted = zip(lamps, Self.clearRateWeights).reduce(0.0) { $0 + Double($1.0) * $1.1 }
        return weighted / Double(max(players, 1))
    }

    var rates: [Double] {
        lamps.indices.map { index in
            Double(lamps[index...].reduce(0, +)) / Double(max(players, 1))
        }
    }

    func rate(orBetter clearType: String) -> Double? {
        guard let index = Self.lampOrder.firstIndex(of: clearType) else { return nil }
        return rates[index]
    }

    func share(of clearType: String) -> Double {
        guard let index = Self.lampOrder.firstIndex(of: clearType) else { return 0 }
        return Double(lamps[index]) / Double(max(players, 1))
    }

    func quantileScore(_ quantile: Double) -> Int {
        var seen = 0
        for bucket in scores {
            seen += bucket.count
            if Double(seen) >= Double(players) * quantile { return bucket.start }
        }
        return scores.last?.start ?? 0
    }
}

struct LampScoreBucket: Equatable, Sendable {
    let start: Int
    let count: Int
}

extension LampChartSnapshot {
    init?(chart: LampSnapshotFile.Chart, lampOrder: [String], bucketWidth: Int,
          noteCount: Int?, generatedAt: Int?) {
        guard chart.n >= Self.minimumSampleSize else { return nil }
        var lamps = Array(repeating: 0, count: Self.lampOrder.count)
        for (index, name) in lampOrder.enumerated() where index < chart.lamps.count {
            if let target = Self.lampOrder.firstIndex(of: name) { lamps[target] = chart.lamps[index] }
        }
        let scores = chart.scores.compactMap { pair in
            pair.count == 2 ? LampScoreBucket(start: pair[0], count: pair[1]) : nil
        }
        let observedMax = (scores.last?.start ?? 0) + bucketWidth
        self.init(players: chart.n, lamps: lamps, scores: scores,
                  maxScore: noteCount.map { $0 * 2 } ?? observedMax, generatedAt: generatedAt)
    }
}

#if DEBUG
extension LampChartSnapshot {
    static var usesSampleData: Bool { UserDefaults.standard.bool(forKey: "LampSampleData") }

    static func sample(title: String, level: IIDXLevel, difficulty: Int, noteCount: Int?) -> LampChartSnapshot {
        var generator = SampleGenerator(seed: fnv("\(title)|\(level.rawValue)"))
        let players = 180 + Int(generator.next() % 1800)
        let ease = min(max(1.45 - Double(difficulty) * 0.07 + generator.unit() * 0.2 - 0.1, 0.08), 0.98)
        let weights: [Double] = [
            (1 - ease) * 0.7 + 0.03,
            (1 - ease) * 0.06 + 0.01,
            (1 - ease) * 0.18 + 0.05,
            ease * 0.4,
            pow(ease, 2) * 0.28,
            pow(ease, 3) * 0.1,
            pow(ease, 5) * 0.07
        ]
        let total = weights.reduce(0, +)
        var lamps = weights.map { Int(($0 / total * Double(players)).rounded()) }
        lamps[3] += players - lamps.reduce(0, +)

        let maxScore = (noteCount ?? 900 + difficulty * 110) * 2
        let mean = 0.6 + ease * 0.2
        let deviation = 0.085
        let bucketWidth = max((maxScore / 36 / 10) * 10, 10)
        var raw: [(start: Int, weight: Double)] = []
        var start = 0
        while start <= maxScore {
            let center = (Double(start) + Double(bucketWidth) / 2) / Double(maxScore)
            raw.append((start, exp(-pow(center - mean, 2) / (2 * pow(deviation, 2)))))
            start += bucketWidth
        }
        let weightTotal = raw.reduce(0) { $0 + $1.weight }
        var scores: [LampScoreBucket] = []
        var carry = 0
        var carryStart: Int?
        for bucket in raw {
            let count = Int((bucket.weight / weightTotal * Double(players)).rounded()) + carry
            let bucketStart = carryStart ?? bucket.start
            if count >= 3 {
                scores.append(LampScoreBucket(start: bucketStart, count: count))
                carry = 0
                carryStart = nil
            } else {
                carry = count
                carryStart = bucketStart
            }
        }
        if carry > 0, let last = scores.popLast() {
            scores.append(LampScoreBucket(start: last.start, count: last.count + carry))
        }
        let scoreTotal = scores.reduce(0) { $0 + $1.count }
        if let peak = scores.indices.max(by: { scores[$0].count < scores[$1].count }) {
            scores[peak] = LampScoreBucket(start: scores[peak].start, count: scores[peak].count + players - scoreTotal)
        }
        return LampChartSnapshot(players: players, lamps: lamps, scores: scores,
                                 maxScore: maxScore, generatedAt: nil)
    }

    private static func fnv(_ string: String) -> UInt64 {
        string.utf8.reduce(UInt64(0xcbf29ce484222325)) { ($0 ^ UInt64($1)) &* 0x100000001b3 }
    }
}

private struct SampleGenerator {
    var state: UInt64

    init(seed: UInt64) { state = seed }

    mutating func next() -> UInt64 {
        state &+= 0x9e3779b97f4a7c15
        var value = state
        value = (value ^ (value >> 30)) &* 0xbf58476d1ce4e5b9
        value = (value ^ (value >> 27)) &* 0x94d049bb133111eb
        return value ^ (value >> 31)
    }

    mutating func unit() -> Double {
        Double(next() % 10_000) / 10_000
    }
}
#endif
