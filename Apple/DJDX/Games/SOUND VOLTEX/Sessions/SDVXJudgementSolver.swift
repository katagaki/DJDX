import Foundation

struct SDVXJudgements: Sendable, Equatable {
    var sCritical: Int = 0
    var critical: Int = 0
    var near: Int = 0
    var error: Int = 0

    var total: Int { sCritical + critical + near + error }

    var score: Int {
        guard total > 0 else { return 0 }
        return 10_000_000 * (2 * (sCritical + critical) + near) / (2 * total)
    }
}

struct SDVXJudgementSolution: Sendable {
    var judgements: SDVXJudgements
    var score: Int
    var confidence: Double
}

enum SDVXJudgementSolver {
    private struct Candidate {
        var value: Int
        var support: Int
    }

    static func solve(values: [String: Int], score: Int?, isCrash: Bool = false) -> SDVXJudgementSolution? {
        let score = score.flatMap { (1...10_000_000).contains($0) ? $0 : nil }
        var candidates = candidates(from: values)
        if score == 10_000_000 {
            candidates[2] = [Candidate(value: 0, support: 2)]
            candidates[3] = [Candidate(value: 0, support: 2)]
        }
        let combinations = combinations(of: candidates)

        if let score {
            let exact = combinations.filter { $0.judgements.score == score }
                .map { (judgements: $0.judgements, evidence: $0.support + evidence(for: $0.judgements, in: values)) }
                .sorted { $0.evidence > $1.evidence }
            if let best = exact.first {
                let isAmbiguous = exact.dropFirst().first?.evidence == best.evidence
                return SDVXJudgementSolution(judgements: best.judgements, score: score,
                                             confidence: isAmbiguous ? 0.5 : 1.0)
            }
        }
        if let agreed = combinations.first(where: { $0.weakest >= 2 }), agreed.judgements.total > 0 {
            if isCrash {
                // A crash can end the chart early, so the displayed score also counts notes that were never judged.
                let displayed = score.flatMap { $0 < agreed.judgements.score ? $0 : nil }
                return SDVXJudgementSolution(judgements: agreed.judgements, score: displayed ?? agreed.judgements.score,
                                             confidence: displayed == nil ? 0.5 : 0.9)
            }
            return SDVXJudgementSolution(judgements: agreed.judgements, score: agreed.judgements.score,
                                         confidence: score == nil ? 0.9 : 0.8)
        }
        if !isCrash, let score, let completed = complete(candidates, score: score) {
            return completed
        }
        if let best = combinations.max(by: { $0.support < $1.support }), best.judgements.total > 0 {
            return SDVXJudgementSolution(judgements: best.judgements, score: score ?? best.judgements.score,
                                         confidence: 0.4)
        }
        return score.map { SDVXJudgementSolution(judgements: SDVXJudgements(), score: $0, confidence: 0.4) }
    }

    private static func evidence(for judgements: SDVXJudgements, in values: [String: Int]) -> Int {
        var evidence = 0
        if judgements.error == 0, values["max_chain"] == judgements.total { evidence += 2 }
        if let exScore = values["ex_score"], exScores(values: values, judgements: judgements).contains(exScore) {
            evidence += 2
        }
        return evidence
    }

    static func exScore(values: [String: Int], judgements: SDVXJudgements, recognized: Int?) -> Int {
        let computed = exScores(values: values, judgements: judgements)
        if let recognized, computed.contains(recognized) { return recognized }
        if computed.count == 2, computed[0] == computed[1] { return computed[0] }
        return recognized ?? computed.first ?? 0
    }

    private static func exScores(values: [String: Int], judgements: SDVXJudgements) -> [Int] {
        guard judgements.sCritical > 0 else { return [] }
        let hold = values["long_scritical"].flatMap { long in values["tsumami_scritical"].map { long + $0 } }
        let chips = [values["chip_scritical"], hold.map { judgements.sCritical - $0 }].compactMap { $0 }
            .filter { (0...judgements.sCritical).contains($0) }
        return chips.map {
            5 * $0 + 4 * judgements.critical + 2 * judgements.near + 2 * (judgements.sCritical - $0)
        }
    }

    // MARK: - Candidates

    private static let judgementPaths: [WritableKeyPath<SDVXJudgements, Int> & Sendable] = [
        \.sCritical, \.critical, \.near, \.error
    ]

    private static func candidates(from values: [String: Int]) -> [[Candidate]] {
        func sum(_ labels: String...) -> Int? {
            let found = labels.compactMap { values[$0] }
            return found.count == labels.count ? found.reduce(0, +) : nil
        }
        func merged(_ options: Int?...) -> [Candidate] {
            options.compactMap { $0 }.reduce(into: [Candidate]()) { result, value in
                if let index = result.firstIndex(where: { $0.value == value }) {
                    result[index].support += 1
                } else {
                    result.append(Candidate(value: value, support: 1))
                }
            }
        }
        let near = merged(values["chip_near"], sum("early_near", "late_near"))
        let error = merged(sum("chip_error", "long_error", "tsumami_error"), sum("early_error", "late_error"))
        guard values["total_critical"] == nil, values["long_critical"] == nil else {
            return [
                [Candidate(value: 0, support: 2)],
                merged(values["total_critical"], sum("chip_critical", "long_critical", "tsumami_critical")),
                near, error
            ]
        }
        return [
            merged(values["total_scritical"], sum("chip_scritical", "long_scritical", "tsumami_scritical")),
            merged(values["chip_critical"], sum("early_critical", "late_critical")),
            near, error
        ]
    }

    private static func combinations(
        of candidates: [[Candidate]]
    ) -> [(judgements: SDVXJudgements, support: Int, weakest: Int)] {
        var results = [(judgements: SDVXJudgements(), support: 0, weakest: Int.max)]
        for (path, options) in zip(judgementPaths, candidates) {
            results = results.flatMap { result in
                options.map { option in
                    var judgements = result.judgements
                    judgements[keyPath: path] = option.value
                    return (judgements, result.support + option.support, min(result.weakest, option.support))
                }
            }
        }
        return results
    }

    private static func complete(_ candidates: [[Candidate]], score: Int) -> SDVXJudgementSolution? {
        var best: (judgements: SDVXJudgements, support: Int, agreed: Int)?
        for unknown in judgementPaths.indices {
            var options = candidates
            options[unknown] = [Candidate(value: 0, support: 0)]
            for combination in combinations(of: options) {
                guard let judgements = fill(judgementPaths[unknown], in: combination.judgements, score: score) else {
                    continue
                }
                let agreed = options.indices.filter { index in
                    options[index].contains {
                        $0.support >= 2 && $0.value == combination.judgements[keyPath: judgementPaths[index]]
                    }
                }.count
                if best == nil || combination.support > best?.support ?? 0 {
                    best = (judgements, combination.support, agreed)
                }
            }
        }
        return best.map {
            SDVXJudgementSolution(judgements: $0.judgements, score: score, confidence: $0.agreed >= 2 ? 0.75 : 0.5)
        }
    }

    private static func fill(_ path: WritableKeyPath<SDVXJudgements, Int>, in judgements: SDVXJudgements,
                             score: Int) -> SDVXJudgements? {
        var judgements = judgements
        let hits = Double(judgements.sCritical + judgements.critical)
        let near = Double(judgements.near)
        let error = Double(judgements.error)
        let score2 = Double(score) * 2.0
        let estimate: Double
        switch path {
        case \.error: estimate = 10_000_000.0 * (2.0 * hits + near) / score2 - hits - near
        case \.near: estimate = (20_000_000.0 * hits - score2 * (hits + error)) / (score2 - 10_000_000.0)
        default: estimate = (score2 * (near + error) - 10_000_000.0 * near) / (20_000_000.0 - score2) - hits
        }
        guard estimate.isFinite, estimate > -1.0, estimate < 10_000.0 else { return nil }
        judgements[keyPath: path] = max(0, Int(estimate.rounded()))
        return judgements.score == score ? judgements : nil
    }
}
