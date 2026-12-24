import Foundation

struct SDVXSongCandidate: Sendable {
    let title: String
    let key: String
    var levels: [String: String]

    init(title: String, key: String? = nil, levels: [String: String] = [:]) {
        self.title = title
        self.key = key ?? SongTitleMatcher.key(for: title)
        self.levels = levels
    }
}

struct SDVXResultParse: Sendable {
    var songTitle: String?
    var isSongMatched: Bool = false
    var difficulty: SDVXDifficulty = .unknown
    var level: String = ""
    var score: Int = 0
    var exScore: Int = 0
    var judgements = SDVXJudgements()
    var maxChain: Int = 0
    var clearType: SDVXClearType = .unknown
    var confidence: Double = 0.0
}

enum SDVXResultParser {

    static func parse(regions: [DetectedRegion], songs: [SDVXSongCandidate]) -> SDVXResultParse {
        var parse = SDVXResultParse()
        guard !regions.isEmpty else { return parse }
        let texts = Dictionary(regions.map { ($0.label, $0.text) }) { first, _ in first }
        let values = texts.compactMapValues { Int($0) }

        let solution = SDVXJudgementSolver.solve(values: values, score: headlineNumber(texts["score_now"], digits: 8),
                                                 isCrash: isCrash(banner: texts["clear_type"]))
        if let solution {
            parse.judgements = solution.judgements
            parse.score = solution.score
        }
        if parse.judgements.sCritical > 0 {
            parse.exScore = SDVXJudgementSolver.exScore(
                values: values, judgements: parse.judgements,
                recognized: headlineNumber(texts["ex_score"], digits: 5)
            )
        }
        let total = parse.judgements.total
        if total > 0, parse.judgements.error == 0 {
            parse.maxChain = total
        } else if let chain = values["max_chain"], total == 0 || chain <= total {
            parse.maxChain = chain
        }

        parse.clearType = clearType(banner: texts["clear_type"], gauge: texts["rate_type"],
                                    rate: texts["rate_value"], judgements: parse.judgements,
                                    isReliable: (solution?.confidence ?? 0.0) >= 0.7)

        let label = chartLabel(texts["difficulty_label"], level: texts["level"])
        parse.difficulty = label.difficulty
        parse.level = label.levels.first ?? ""
        let title = matchTitle(texts["song_title"], label: label, songs: songs)
        if let match = title.song {
            parse.songTitle = match.title
            parse.isSongMatched = true
            resolveChart(&parse, readings: label.levels, levels: match.levels)
        } else {
            parse.songTitle = texts["song_title"]?.components(separatedBy: "\n").first
        }
        parse.confidence = min(solution?.confidence ?? 0.0, title.confidence)
        let isChartRead = label.difficulty != .unknown && !parse.level.isEmpty
        if !isChartRead || parse.clearType == .unknown || !isChainPlausible(parse) {
            parse.confidence = min(parse.confidence, 0.5)
        }
        return parse
    }

    private static func isChainPlausible(_ parse: SDVXResultParse) -> Bool {
        let error = parse.judgements.error
        let hits = parse.judgements.total - error
        return parse.maxChain <= hits && parse.maxChain * (error + 1) >= hits
    }

    // MARK: - Chart

    private static func chartLabel(_ text: String?, level digits: String?)
    -> (difficulty: SDVXDifficulty, levels: [String]) {
        let match = difficulty(in: text ?? "")
        let rest = String(match.rest.map { digitConfusions[$0] ?? $0 })
        let bare = match.difficulty == .unknown ? bareLevel(in: text ?? "") : nil
        let candidates = [level(in: rest), bare].compactMap { $0 }
        let measured = digits.flatMap(level).map { [$0] } ?? []
        return (match.difficulty, measured + candidates.filter { $0.contains(".") }
                + candidates.filter { !$0.contains(".") })
    }

    static func difficulty(in text: String) -> (difficulty: SDVXDifficulty, ratio: Double, rest: String) {
        let words = latinized(text).replacingOccurrences(of: ",", with: ".").components(separatedBy: " ")
        var best: (difficulty: SDVXDifficulty, ratio: Double, rest: String) = (.unknown, 0.5, "")
        for index in words.indices {
            let letters = String(words[index].prefix(3))
            guard letters.count == 3 else { continue }
            for difficulty in SDVXDifficulty.allCases where difficulty != .all && difficulty != .unknown {
                let ratio = letters.editRatio(to: difficulty.abbreviation)
                guard ratio < best.ratio else { continue }
                best = (difficulty, ratio, words[index...].joined().dropFirst(3).description)
            }
        }
        return best
    }

    static func bareLevel(in text: String) -> String? {
        text.components(separatedBy: " ").last { $0.contains(".") }.flatMap(level)
    }

    private static func level(in text: String) -> String? {
        let suffix = String(text.drop { !$0.isNumber }.filter { $0.isNumber || $0 == "." })
        let digits = suffix.filter(\.isNumber)
        guard let whole = Int(digits.prefix(2)), (1...20).contains(whole) else { return nil }
        guard digits.count == 3 else { return digits.count <= 2 ? String(whole) : nil }
        return "\(whole).\(digits.suffix(1))"
    }

    private static func resolveChart(_ parse: inout SDVXResultParse, readings: [String],
                                     levels: [String: String]) {
        if parse.difficulty == .unknown, !parse.level.isEmpty {
            let slots = levels.filter { wholeLevel($0.value) == wholeLevel(parse.level) }.map(\.key)
            if slots.count == 1 {
                parse.difficulty = [.novice, .advanced, .exhaust, .maximum, .ultimate]
                    .first { $0.sdvxInSlot == slots[0] } ?? .unknown
            }
        }
        if let known = levels[parse.difficulty.sdvxInSlot],
           let reading = readings.first(where: { wholeLevel($0) == wholeLevel(known) }) {
            parse.level = reading
        } else if let known = levels[parse.difficulty.sdvxInSlot],
                  let knownLevel = wholeLevel(known), let readLevel = wholeLevel(parse.level),
                  abs(knownLevel - readLevel) > 1 {
            parse.level = known
        }
        guard !parse.level.contains("."), let known = levels[parse.difficulty.sdvxInSlot],
              parse.difficulty != .unknown,
              parse.level.isEmpty || wholeLevel(known) == wholeLevel(parse.level) else { return }
        parse.level = known
    }

    static func wholeLevel(_ level: String) -> Int? {
        Double(level).map { Int($0) }
    }

    // MARK: - Title

    private static func matchTitle(
        _ text: String?, label: (difficulty: SDVXDifficulty, levels: [String]), songs: [SDVXSongCandidate]
    ) -> (song: SDVXSongCandidate?, confidence: Double) {
        let needles = Set((text ?? "").components(separatedBy: "\n").map(SongTitleMatcher.key).filter { !$0.isEmpty })
        guard !needles.isEmpty else { return (nil, 0.0) }
        let readings = Set(label.levels.compactMap(wholeLevel))

        var ranked: [(song: SDVXSongCandidate, ratio: Double, cost: Double)] = []
        for song in songs where !song.key.isEmpty {
            let ratio = needles.map { distance(needle: $0, title: song.key) }.min() ?? 1.0
            guard ratio <= 0.4 else { continue }
            var cost = ratio
            if !readings.isEmpty, label.difficulty != .unknown {
                if let known = song.levels[label.difficulty.sdvxInSlot].flatMap(wholeLevel) {
                    cost += readings.contains(known) ? -0.1 : 0.1
                } else if !song.levels.isEmpty {
                    cost += 0.05
                }
            }
            ranked.append((song, ratio, cost))
        }
        ranked.sort { ($0.cost, $0.song.title) < ($1.cost, $1.song.title) }
        guard let best = ranked.first, best.cost <= 0.3 else { return (nil, 0.3) }
        let isAmbiguous = ranked.dropFirst().first.map {
            $0.cost - best.cost < 0.04 && $0.song.key != best.song.key
        } ?? false
        let isUnsupported = best.song.key.count == 1 && best.cost >= best.ratio
        return (best.song, isAmbiguous || isUnsupported ? 0.5 : 1.0 - best.ratio)
    }

    private static func distance(needle: String, title: String) -> Double {
        if needle == title { return 0.0 }
        let shorter = min(needle.count, title.count)
        let longer = max(needle.count, title.count)
        if shorter >= 6, longer > shorter {
            let prefix = String(title.prefix(needle.count))
            if needle.count < title.count, prefix.editRatio(to: needle) <= 0.1 { return 0.2 }
        }
        guard Double(longer - shorter) / Double(longer) <= 0.4 else { return 1.0 }
        return needle.editRatio(to: title)
    }

    // MARK: - Clear Type

    private enum Banner: String, CaseIterable {
        case complete = "COMPLETE"
        case ultimateChain = "ULTIMATECHAIN"
        case perfect = "PERFECT"
        case crash = "CRASH"
        case trackCrash = "TRACKCRASH"
    }

    private enum Gauge: String, CaseIterable {
        case effective = "EFFECTIVE"
        case excessive = "EXCESSIVE"
        case maxxive = "MAXXIVE"
        case permissive = "PERMISSIVE"
        case blastive = "BLASTIVE"
    }

    private static func clearType(banner: String?, gauge: String?, rate: String?, judgements: SDVXJudgements,
                                  isReliable: Bool) -> SDVXClearType {
        let banner: Banner? = closest(to: banner)
        let gauge = gaugeType(gauge)
        if isCrash(banner) { return .played }
        if isReliable, judgements.total > 0, judgements.error == 0 {
            return judgements.near == 0 ? .perfectUltimateChain : .ultimateChain
        }
        if banner == .perfect { return .perfectUltimateChain }
        if banner == .ultimateChain { return .ultimateChain }
        let percentage = rate.flatMap { Double($0.filter { $0.isNumber || $0 == "." }) }
        if banner == nil, let percentage, let gauge {
            let isCleared = gauge == .effective ? percentage >= 70.0 : percentage > 0.0
            guard isCleared else { return .played }
        } else if banner == nil {
            return .unknown
        }
        switch gauge {
        case .excessive: return .excessive
        case .maxxive: return .maxxive
        case .effective, .permissive, .blastive: return .complete
        case nil: return .unknown
        }
    }

    private static func isCrash(banner text: String?) -> Bool { isCrash(closest(to: text)) }

    private static func isCrash(_ banner: Banner?) -> Bool { banner == .crash || banner == .trackCrash }

    static func isGauge(_ text: String) -> Bool { gaugeType(text) != nil }

    static func hasBanner(_ text: String) -> Bool {
        let banner: Banner? = closest(to: text)
        return banner != nil
    }

    static func needsGauge(banner text: String) -> Bool {
        let banner: Banner? = closest(to: text)
        return banner == nil || banner == .complete
    }

    private static func gaugeType(_ text: String?) -> Gauge? {
        closest(to: text?.components(separatedBy: " ").first)
    }

    private static func closest<Word: RawRepresentable & CaseIterable>(
        to text: String?
    ) -> Word? where Word.RawValue == String {
        guard let letters = text.map(latinized)?.filter(\.isLetter), letters.count >= 4 else { return nil }
        return Word.allCases
            .map { (word: $0, ratio: letters.editRatio(to: $0.rawValue)) }
            .filter { $0.ratio <= 0.34 }
            .min { $0.ratio < $1.ratio }?.word
    }

    // MARK: - Characters

    private static func latinized(_ text: String) -> String {
        let lookalikes: [Character: Character] = [
            "А": "A", "В": "B", "Е": "E", "Н": "H", "І": "I", "К": "K", "М": "M", "О": "O",
            "Р": "P", "С": "C", "Т": "T", "Х": "X", "×": "X", "Б": "6"
        ]
        return String(text.replacingOccurrences(of: "ı", with: "1").uppercased().map { lookalikes[$0] ?? $0 })
    }

    private static let digitConfusions: [Character: Character] = [
        "O": "0", "o": "0", "D": "0", "Q": "0", "I": "1", "l": "1", "|": "1", "Z": "2",
        "S": "5", "s": "5", "B": "8", "G": "6", "g": "9", "q": "9", "A": "4"
    ]

    private static func headlineNumber(_ text: String?, digits count: Int) -> Int? {
        guard let text else { return nil }
        let digits = text.split(separator: " ").joined().map { digitConfusions[$0] ?? $0 }.filter(\.isNumber)
        guard digits.count <= count, digits.count >= count - 1 else { return nil }
        return Int(String(digits))
    }
}
