import CoreGraphics
import Foundation


struct OCRLine: Sendable {
    let text: String
    let box: CGRect
}

struct IIDXSongCandidate: Sendable {
    let id: Int64
    let title: String
    let compact: String
    let visualTitle: String
    let artist: String
    let playType: IIDXPlayType
    let difficulties: [IIDXLevel: Int]
    let noteCounts: [IIDXLevel: Int]

    init(id: Int64, title: String, compact: String, playType: IIDXPlayType,
         difficulties: [IIDXLevel: Int], noteCounts: [IIDXLevel: Int] = [:], artist: String = "") {
        self.artist = artist
        self.id = id
        self.title = title
        self.compact = compact
        if title.contains(where: { $0 == "Λ" || $0 == "Π" || $0 == "Ι" || $0 == "Σ" || $0 == "0" }) {
            self.visualTitle = title.replacingOccurrences(of: "Λ", with: "A")
                .replacingOccurrences(of: "Π", with: "N")
                .replacingOccurrences(of: "Ι", with: "I")
                .replacingOccurrences(of: "Σ", with: "Z")
                .replacingOccurrences(of: "0", with: "O").compact
        } else {
            self.visualTitle = compact
        }
        self.playType = playType
        self.difficulties = difficulties
        self.noteCounts = noteCounts
    }

    func matchesChart(level: IIDXLevel, difficulty: Int, playType: IIDXPlayType) -> Bool {
        self.playType == playType && difficulties[level] == difficulty
    }
}

struct IIDXResultParse: Sendable {
    var songTitle: String?
    var matchedSongID: Int64?
    var level: IIDXLevel = .unknown
    var difficulty: Int = 0
    var playType: IIDXPlayType = .single
    var exScore: Int = 0
    var perfectGreat: Int = 0
    var great: Int = 0
    var good: Int = 0
    var bad: Int = 0
    var poor: Int = 0
    var miss: Int = 0
    var clearType: String = IIDXClearType.noPlay.rawValue
    var djLevel: String = IIDXDJLevel.none.rawValue
    var confidence: Double = 0.0
}

enum IIDXResultParser {

    private static let grades = ["AAA", "AA", "A", "B", "C", "D", "E", "F"]

    static func parse(regions: [DetectedRegion],
                      songs: [IIDXSongCandidate]) -> IIDXResultParse {
        var byLabel: [String: String] = [:]
        for region in regions {
            byLabel[region.label] = region.text
        }
        func text(_ label: String) -> String? {
            guard let value = byLabel[label]?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !value.isEmpty else { return nil }
            return value
        }

        var parse = IIDXResultParse()
        var hits = 0

        if let style = text("play_style") {
            parse.playType = detectPlayType(style)
        } else {
            parse.playType = detectPlayType(text("difficulty_label"), text("stage_label"), text("notes_count"))
        }
        var ocrDifficulty = 0
        if let (level, difficulty) = detectChart(text("difficulty_label")) {
            parse.level = level
            ocrDifficulty = difficulty
            parse.difficulty = plausibleDifficulty(
                difficulty, level: level, playType: parse.playType, songs: songs
            ) ? difficulty : 0
        }

        var noteRange: ClosedRange<Int>?
        let poorCount = headlineNumber(text("judge_poor"))
        let badCount = headlineNumber(text("judge_bad")) ?? poorCount.flatMap { poor in
            headlineNumber(text("miss_count_now")).map { $0 - poor }
        }
        let score = headlineNumber(text("score_now"))
        var greatCount = headlineNumber(text("judge_great"))
        var perfectCount = headlineNumber(text("judge_pgreat"))
        if let score {
            reconcileJudges(exScore: score, notes: nil, perfectGreat: &perfectCount, great: &greatCount)
        }
        if let perfect = perfectCount, perfect >= 0, let great = greatCount, great >= 0,
           let good = headlineNumber(text("judge_good")), let bad = badCount, bad >= 0,
           let poor = poorCount,
           [perfect, great, good, bad, poor].allSatisfy({ $0 < 10000 }),
           2 * perfect + great == score {
            let minimum = perfect + great + good + bad
            noteRange = minimum...minimum + poor
        }
        let observedNotes = headlineNumber(text("notes_count"))
        let resolved = resolveTitle(titleText: text("song_title"), artist: text("song_artist"),
                                    songs: songs, notes: observedNotes, noteRange: noteRange,
                                    level: parse.level,
                                    difficulty: parse.difficulty,
                                    playType: parse.playType)
        let chartMatch = resolved.matched.flatMap { $0.playType == parse.playType ? $0 : nil }
        if let matched = resolved.matched {
            parse.songTitle = matched.title
            parse.matchedSongID = matched.id
            if parse.level == .unknown, let chartMatch {
                let levels = chartMatch.noteCounts.filter { $0.value == observedNotes }
                if levels.count == 1, let level = levels.first?.key {
                    parse.level = level
                } else if let noteRange {
                    let candidates = chartMatch.noteCounts.filter { noteRange.contains($0.value) }
                    if candidates.count == 1, let level = candidates.first?.key { parse.level = level }
                }
            }
            if parse.level != .unknown, let known = chartMatch?.difficulties[parse.level] {
                parse.difficulty = known
            }
            hits += 1
        } else if let rawTitle = resolved.rawTitle {
            parse.songTitle = rawTitle
        }

        if ocrDifficulty == 1,
           parse.level == .another || parse.level == .leggendaria,
           chartMatch?.difficulties[parse.level] == nil {
            parse.difficulty = 11
        }

        if parse.level != .unknown { hits += 1 }

        var clearTypeAmbiguous = false
        if let resolved = text("clear_type_now").flatMap(clearTypeOf) {
            parse.clearType = resolved.value
            clearTypeAmbiguous = resolved.ambiguous
            hits += 1
        }

        let notes = chartMatch?.noteCounts[parse.level] ?? observedNotes
        if let value = headlineNumber(text("score_now")) {
            parse.exScore = sanitizedScore(value)
            hits += 1
        }
        if let value = headlineNumber(text("miss_count_now")) {
            parse.miss = value
            hits += 1
        }
        let pgRead = headlineNumber(text("judge_pgreat"))
        let greatRead = headlineNumber(text("judge_great"))
        var perfectGreat = pgRead
        var great = greatRead
        reconcileJudges(exScore: parse.exScore, notes: notes, perfectGreat: &perfectGreat, great: &great)
        if let count = notes, let perfect = perfectGreat, perfect > 0, great == nil,
           parse.exScore - perfect > count, parse.exScore <= count * 2 {
            let possible = (parse.exScore - count...parse.exScore / 2).filter {
                String($0).hasSuffix(String(perfect))
            }
            if possible.count == 1, let corrected = possible.first {
                perfectGreat = corrected
                great = parse.exScore - 2 * corrected
            }
        }
        if let perfectGreat { parse.perfectGreat = perfectGreat; hits += 1 }
        if let great { parse.great = great; hits += 1 }
        if let value = headlineNumber(text("judge_good")) { parse.good = value }
        if let value = headlineNumber(text("judge_bad")) { parse.bad = value }
        if let value = headlineNumber(text("judge_poor")) { parse.poor = value }

        if headlineNumber(text("judge_poor")) == nil, headlineNumber(text("judge_bad")) != nil,
           parse.miss >= parse.bad, parse.miss < 10000 {
            parse.poor = parse.miss - parse.bad
        }
        if let count = chartMatch?.noteCounts[parse.level], perfectGreat != nil, great != nil,
           parse.clearType == IIDXClearType.fullComboClear.rawValue,
           headlineNumber(text("judge_good")) == nil, parse.exScore == 2 * parse.perfectGreat + parse.great,
           parse.perfectGreat + parse.great <= count, parse.miss == 0 {
            parse.good = count - parse.perfectGreat - parse.great
        }
        if headlineNumber(text("judge_bad")) == nil, headlineNumber(text("judge_poor")) != nil,
           parse.miss >= parse.poor, parse.miss < 10000 {
            parse.bad = parse.miss - parse.poor
        }

        if let count = chartMatch?.noteCounts[parse.level],
           let breaks = headlineNumber(text("combo_break")), breaks >= parse.bad, breaks <= parse.miss,
           parse.exScore == 2 * parse.perfectGreat + parse.great,
           parse.clearType != IIDXClearType.failed.rawValue, text("clear_type_now") != nil {
            let expected = count - parse.perfectGreat - parse.great - breaks
            let judged = parse.perfectGreat + parse.great + parse.good
            if judged + parse.miss < count, parse.good > 0, expected / 10 == parse.good {
                parse.good = expected
            } else if judged + parse.bad > count, expected >= 0, parse.good == parse.great,
                      observedNotes == count, parse.miss == parse.bad + parse.poor {
                parse.good = expected
            }
        }
        let judgesVerified = parse.exScore > 0 && pgRead != nil && greatRead != nil
            && parse.exScore == 2 * parse.perfectGreat + parse.great
        let classified = text("dj_level_now").flatMap(gradeOf)
        let derived = derivedGrade(exScore: parse.exScore, notes: notes, parse: parse)
        let judged = parse.perfectGreat + parse.great + parse.good + parse.bad
        let notesVerified = notes.map { (judged...judged + parse.poor).contains($0) } ?? false
        let boundedGrade = noteRange.flatMap { range -> String? in
            guard parse.clearType.contains("CLEAR"), parse.good > 0,
                  parse.miss == parse.bad + parse.poor || headlineNumber(text("miss_count_now")) == nil,
                  let lower = derivedDJLevel(exScore: parse.exScore, notes: range.upperBound),
                  lower == derivedDJLevel(exScore: parse.exScore, notes: range.lowerBound) else { return nil }
            return lower
        }
        let trustedNotes = chartMatch?.noteCounts[parse.level] != nil || notesVerified
        let djResolution = resolveDJLevel(
            classified: classified, derived: derived ?? boundedGrade,
            derivedIsTrusted: judgesVerified && (trustedNotes || (derived == nil && boundedGrade != nil))
        )
        if let grade = djResolution.grade {
            parse.djLevel = grade
            hits += 1
        }
        let djLevelConflict = djResolution.conflict

        let bonus = judgesVerified ? 1.0 : 0.0
        parse.confidence = min(1.0, (Double(hits) + bonus) / 8.0)
        if djLevelConflict || clearTypeAmbiguous { parse.confidence = min(parse.confidence, 0.5) }
        return parse
    }

    // MARK: - Numbers

    private static func sanitizedScore(_ value: Int) -> Int {
        guard (10000...99999).contains(value), value % 10 == 1 else { return value }
        return value / 10
    }

    private static func reconcileJudges(exScore: Int, notes: Int?,
                                        perfectGreat: inout Int?, great: inout Int?) {
        guard exScore > 0 else { return }
        if let perfect = perfectGreat, great == nil {
            let derived = exScore - 2 * perfect
            if derived >= 0, isWithinNotes(perfect + derived, notes: notes) { great = derived }
        } else if let good = great, perfectGreat == nil {
            let remainder = exScore - good
            if remainder >= 0, remainder % 2 == 0 {
                let perfect = remainder / 2
                if isWithinNotes(perfect + good, notes: notes) { perfectGreat = perfect }
            }
        }
    }

    private static func isWithinNotes(_ total: Int, notes: Int?) -> Bool {
        guard let notes else { return true }
        return total <= notes
    }

    private static func notesArePlausible(notes: Int, parse: IIDXResultParse) -> Bool {
        guard notes > 0 else { return false }
        guard [parse.perfectGreat, parse.great, parse.good, parse.bad].allSatisfy({ $0 < 10000 }) else { return false }
        let judged = parse.perfectGreat + parse.great + parse.good + parse.bad
        return notes >= judged
    }

    private static func gradeDistance(_ lhs: String, _ rhs: String) -> Int {
        guard let left = IIDXDJLevel(rawValue: lhs).flatMap({ IIDXDJLevel.sorted.firstIndex(of: $0) }),
              let right = IIDXDJLevel(rawValue: rhs).flatMap({ IIDXDJLevel.sorted.firstIndex(of: $0) }) else {
            return 0
        }
        return abs(left - right)
    }

    private static func derivedGrade(exScore: Int, notes: Int?, parse: IIDXResultParse) -> String? {
        guard let notes, notesArePlausible(notes: notes, parse: parse) else { return nil }
        return derivedDJLevel(exScore: exScore, notes: notes)
    }

    private static func resolveDJLevel(classified: String?, derived: String?, derivedIsTrusted: Bool)
    -> (grade: String?, conflict: Bool) {
        if derivedIsTrusted, let derived { return (derived, false) }
        guard let classified else { return (derived, false) }
        let conflict = derived.map { gradeDistance(classified, $0) > 1 } ?? false
        return (classified, conflict)
    }

    private static func derivedDJLevel(exScore: Int, notes: Int?) -> String? {
        guard exScore > 0, let notes, notes > 0 else { return nil }
        let maxScore = notes * 2
        guard exScore <= maxScore else { return nil }
        let rate = Double(exScore) / Double(maxScore)
        switch rate {
        case (8.0 / 9.0)...: return IIDXDJLevel.djAAA.rawValue
        case (7.0 / 9.0)...: return IIDXDJLevel.djAA.rawValue
        case (6.0 / 9.0)...: return IIDXDJLevel.djA.rawValue
        case (5.0 / 9.0)...: return IIDXDJLevel.djB.rawValue
        case (4.0 / 9.0)...: return IIDXDJLevel.djC.rawValue
        case (3.0 / 9.0)...: return IIDXDJLevel.djD.rawValue
        case (2.0 / 9.0)...: return IIDXDJLevel.djE.rawValue
        default: return IIDXDJLevel.djF.rawValue
        }
    }

    private static func headlineNumber(_ text: String?) -> Int? {
        guard let text else { return nil }
        for line in text.split(whereSeparator: \.isNewline) {
            if let value = digits(String(line)) { return value }
        }
        return nil
    }

    private static func digits(_ text: String) -> Int? {
        let mapped = text.uppercased()
            .replacingOccurrences(of: " ", with: "")
            .map(confusedDigit)
        var best = "", current = ""
        for character in mapped {
            if character.isNumber {
                current.append(character)
            } else {
                if current.count > best.count { best = current }
                current = ""
            }
        }
        if current.count > best.count { best = current }
        return best.isEmpty || best.count > 5 ? nil : Int(best)
    }

    // MARK: - Title

    private static let nearChartThreshold = 0.40
    private static let chartCategoryThreshold = 0.28
    private static let wideTitleThreshold = 0.34

    private static func resolveTitle(titleText: String?, artist: String?,
                                     songs: [IIDXSongCandidate], notes: Int?, noteRange: ClosedRange<Int>?,
                                     level: IIDXLevel,
                                     difficulty: Int,
                                     playType: IIDXPlayType)
    -> (matched: IIDXSongCandidate?, rawTitle: String?) {
        let rawTitle = titleText.flatMap(rawTitleCandidate)
        guard !songs.isEmpty else { return (nil, rawTitle) }

        let (pool, threshold) = candidatePool(
            songs: songs, level: level, difficulty: difficulty, playType: playType
        )
        let needles = titleNeedles(titleText ?? "")
        let obscured = rawTitle?.uppercased() == "FAILED"
        if let exact = pool.first(where: { !$0.compact.isEmpty && needles.contains($0.compact) }) { return (exact, nil) }
        if let notes, level != .unknown, difficulty > 0, obscured {
            let symbols = pool.filter {
                $0.matchesChart(level: level, difficulty: difficulty, playType: playType)
                    && $0.noteCounts[level] == notes && $0.title.count == 1
            }
            if symbols.count == 1 { return (symbols.first, nil) }
        }
        if let noteRange, noteRange.lowerBound > 0 {
            let compatible = pool.filter { song in
                song.playType == playType && song.noteCounts.contains { key, count in
                    (level == .unknown || key == level) && noteRange.contains(count)
                        && (difficulty == 0 || song.difficulties[key] == difficulty)
                }
            }
            if let notes, (rawTitle ?? "").isEmpty, level != .unknown, difficulty > 0 {
                let glyphs = compatible.filter { song in
                    guard song.title.count == 1, let count = song.noteCounts[level] else { return false }
                    if count == notes { return true }
                    return !song.title.contains(where: { $0.isLetter || $0.isNumber })
                        && editRatio(String(count), String(notes)) <= 0.25
                }
                if glyphs.count == 1 { return (glyphs.first, nil) }
            }
            if let artist, artist.contains("\n") {
                let adjacent = titleNeedles(artist).filter { $0.count >= 4 }
                let matches = compatible.filter { adjacent.contains($0.compact) }
                if matches.count == 1 { return (matches.first, nil) }
            }
            let fragments = compatible.filter { song in
                needles.contains { needle in
                    if needle.count >= 5, needle.first == needle.dropFirst().first,
                       song.compact == needle.dropFirst() { return true }
                    if needle.count >= 3, needle.contains(where: { !$0.isASCII }),
                       song.compact.hasSuffix(needle) { return true }
                    if needle.count >= 7, abs(song.compact.count - needle.count) <= 1,
                       editRatio(song.compact, needle) <= 0.15 { return true }
                    guard needle.count >= 6, song.compact.count > needle.count else { return false }
                    let words = needle.split(whereSeparator: { !$0.isLetter && !$0.isNumber })
                    if words.filter({ $0.count >= 3 && song.compact.contains($0) }).count >= 2 { return true }
                    return song.compact.contains(needle) || song.compact.contains(needle.dropLast())
                        || editRatio(String(song.compact.suffix(needle.count)), needle) <= 0.2
                        || editRatio(String(song.compact.suffix(needle.count - 1)), String(needle.dropLast())) <= 0.15
                }
            }
            if fragments.count == 1 { return (fragments.first, nil) }
            if let notes, noteRange.contains(notes), level != .unknown, difficulty > 0 {
                let exact = compatible.filter { $0.noteCounts[level] == notes }
                if exact.count == 1, let candidate = exact.first,
                   needles.isEmpty || obscured || needles.contains(where: {
                       $0.count >= 5 && ($0.count == candidate.compact.count
                           || ($0.count >= 10 && candidate.compact.count >= 10
                               && $0.hasSuffix(String(candidate.compact.prefix(3).reversed())))
                           || (level == .leggendaria && !Set($0).isDisjoint(with: candidate.compact)
                               && editRatio($0, candidate.compact) <= 0.8))
                   }),
                   !songs.contains(where: { needles.contains($0.compact) }) {
                    return (candidate, nil)
                }
            }
        }
        if let rawTitle, rawTitle.filter({ !$0.isWhitespace }).precomposedStringWithCompatibilityMapping
            .range(of: "^[≡三=川][+十][≡三=川]$", options: .regularExpression) != nil {
            let matches = pool.filter { song in
                guard song.playType == playType, song.title == "≡+≡" else { return false }
                return song.noteCounts.contains { key, value in
                    (level == .unknown || level == key) && (difficulty == 0 || song.difficulties[key] == difficulty)
                        && (noteRange?.contains(value) ?? (level != .unknown && difficulty > 0))
                }
            }
            if matches.count == 1 { return (matches.first, nil) }
        }
        if let noteRange, (rawTitle?.count ?? 0) <= 1 {
            let glyph = (rawTitle ?? "").uppercased()
            let symbols = pool.filter { song in
                guard song.playType == playType else { return false }
                switch song.title {
                case "∀":
                    guard ["A", "∀", "Ɐ"].contains(glyph) else { return false }
                case "〆":
                    guard level != .unknown, ["", "〆", "メ", "乄"].contains(glyph) else { return false }
                default:
                    return false
                }
                return song.noteCounts.contains { key, value in
                    (level == .unknown || key == level) && noteRange.contains(value)
                        && (difficulty == 0 || song.difficulties[key] == difficulty)
                }
            }
            if symbols.count == 1 { return (symbols.first, nil) }
        }
        if let noteRange, let artist = artist?.components(separatedBy: .newlines).first?.compact,
           artist.count >= 3, (rawTitle?.count ?? 0) <= 3 {
            let candidates = pool.filter { song in
                song.playType == playType && song.title.count <= 3 && song.noteCounts.contains { key, value in
                    (level == .unknown || key == level) && noteRange.contains(value)
                        && (difficulty == 0 || song.difficulties[key] == difficulty)
                }
            }
            let matches = candidates.filter {
                let name = $0.artist.compact
                return name == artist || (artist.count >= 8 && editRatio(name, artist) <= 0.2)
            }
            if matches.count == 1 { return (matches.first, nil) }
        }
        if let rawTitle, rawTitle.count == 1 || !rawTitle.contains(where: { $0.isLetter || $0.isNumber }) {
            let literal = pool.filter {
                $0.playType == playType && $0.title == rawTitle
                    && (difficulty == 0 || $0.difficulties[level] == difficulty)
            }
            if literal.count == 1 { return (literal.first, nil) }
        }
        if let notes, notes > 0, level != .unknown {
            let sameNotes = pool.filter { $0.playType == playType && $0.noteCounts[level] == notes }
            let chart = sameNotes.filter { $0.difficulties[level] == difficulty }
            if let artist = artist?.compact, artist.count >= 3 {
                let matching = chart.filter {
                    let name = $0.artist.compact
                    return name == artist || (artist.count >= 5 && editRatio(name, artist) <= 0.20)
                }
                if matching.count == 1 { return (matching.first, nil) }
            }
            if noteRange?.contains(notes) == true {
                let similar = chart.filter { song in
                    let name = song.compact.replacingOccurrences(of: "æ", with: "ae").filter { $0.isLetter || $0.isNumber }
                    return needles.contains { needle in
                        let letters = needle.filter { $0.isLetter || $0.isNumber }
                        return letters.count >= 7 && editRatio(letters, name) <= 0.35
                    }
                }
                if similar.count == 1 { return (similar.first, nil) }
                let prefixes = chart.filter { song in
                    needles.contains { needle in
                        let prefix = String(needle.prefix(while: { $0.isLetter || $0.isNumber }))
                        return prefix.count >= 2 && isKanjiTitle(prefix) && song.compact.hasPrefix(prefix)
                    }
                }
                if prefixes.count == 1 { return (prefixes.first, nil) }
                let kanjiLengths = Set(needles.filter(isKanjiTitle).map(\.count))
                let matches = chart.filter { kanjiLengths.contains($0.title.count) && isKanjiTitle($0.title) }
                if matches.count == 1 { return (matches.first, nil) }
            }
            if chart.count == 1, let candidate = chart.first, noteRange?.contains(notes) == true,
               (candidate.title.count <= 3 || !candidate.title.contains(where: { $0.isLetter || $0.isNumber })),
               (rawTitle?.count ?? 0) <= 3 {
                return (candidate, nil)
            }
            if let rawTitle, !rawTitle.isEmpty, rawTitle.compact == artist?.compact,
               noteRange?.contains(notes) == true, sameNotes.count == 1 {
                return (sameNotes.first, nil)
            }
            let prefixes = sameNotes.filter { song in needles.contains { song.compact.hasPrefix($0) } }
            if prefixes.count == 1 { return (prefixes.first, nil) }
            if needles.isEmpty {
                let short = chart.filter { $0.compact.count == 1 }
                if short.count == 1, chart.count == 1 || artist?.compact.isEmpty == false {
                    return (short.first, nil)
                }
            } else if let match = bestMatch(needles: needles, pool: sameNotes, threshold: 0.55) {
                return (match, nil)
            } else if noteRange?.contains(notes) == true, sameNotes.count > 1, needles.count == 1,
                      let length = needles.first?.count, length >= 5 {
                let similar = sameNotes.filter { abs($0.compact.count - length) <= 2 }
                if similar.count == 1, similar.first?.compact.count == length { return (similar.first, nil) }
            }
        }
        guard !needles.isEmpty else { return (nil, rawTitle) }
        if let matched = bestMatch(needles: needles, pool: pool, threshold: threshold) {
            return (matched, nil)
        }
        if let noteRange {
            let possible = pool.filter {
                $0.matchesChart(level: level, difficulty: difficulty, playType: playType)
                    && noteRange.contains($0.noteCounts[level] ?? -1)
            }
            let shortMatches = possible.filter { song in
                song.compact.count == 2 && needles.contains {
                    $0.count == 2 && $0.first == song.compact.first
                }
            }
            if shortMatches.count == 1 { return (shortMatches.first, nil) }
            let reversed = needles.filter { $0.count >= 6 }.map { String($0.reversed()) }
            if let match = bestMatch(needles: reversed, pool: possible, threshold: 0.45) {
                return (match, nil)
            }
        }
        let sameType = songs.filter { $0.playType == playType }
        if sameType.count != pool.count,
           let matched = bestMatch(needles: needles, pool: sameType, threshold: wideTitleThreshold) {
            return (matched, nil)
        }
        if sameType.count != songs.count,
           let matched = bestMatch(needles: needles, pool: songs, threshold: wideTitleThreshold) {
            return (matched, nil)
        }
        return (nil, rawTitle)
    }

    private static func candidatePool(
        songs: [IIDXSongCandidate],
        level: IIDXLevel,
        difficulty: Int,
        playType: IIDXPlayType
    ) -> (pool: [IIDXSongCandidate], threshold: Double) {
        guard level != .unknown else { return (songs, chartCategoryThreshold) }
        if difficulty > 0 {
            let near = songs.filter { candidate in
                candidate.playType == playType
                && (candidate.difficulties[level].map { abs($0 - difficulty) <= 1 } ?? false)
            }
            if !near.isEmpty { return (near, nearChartThreshold) }
        }
        let category = songs.filter { $0.playType == playType && $0.difficulties[level] != nil }
        if !category.isEmpty { return (category, chartCategoryThreshold) }
        return (songs, chartCategoryThreshold)
    }

    private static func bestMatch(needles: [String],
                                  pool: [IIDXSongCandidate],
                                  threshold: Double) -> IIDXSongCandidate? {
        for needle in needles {
            if let exact = pool.first(where: { $0.compact == needle || $0.visualTitle == needle }) { return exact }
        }
        var best: (song: IIDXSongCandidate, score: Double)?
        for needle in needles where needle.count >= 3 {
            let needleChars = Array(needle)
            for song in pool where song.compact.count >= 2 {
                let primary = matchScore(needle: needle, needleChars: needleChars,
                                         candidate: song.compact, threshold: threshold)
                let score = primary ?? (song.visualTitle != song.compact
                    ? matchScore(needle: needle, needleChars: needleChars,
                                 candidate: song.visualTitle, threshold: threshold)
                    : nil)
                guard let score else { continue }
                if best == nil || score < best!.score { best = (song, score) }
            }
        }
        return best?.song
    }

    private static func matchScore(needle: String,
                                   needleChars: [Character],
                                   candidate: String,
                                   threshold: Double) -> Double? {
        let longest = max(needle.count, candidate.count)
        let drift = Double(abs(needle.count - candidate.count)) / Double(longest)
        if candidate.contains(needle) || needle.contains(candidate) {
            return drift <= 0.5 ? drift : nil
        }
        guard drift <= 0.4 else { return nil }
        let maxDistance = Int(floor(threshold * Double(longest) + 1e-9))
        guard let distance = levenshtein(needleChars, Array(candidate), maxDistance: maxDistance) else {
            return nil
        }
        let ratio = longest == 0 ? 0.0 : Double(distance) / Double(longest)
        return ratio <= threshold ? 1.0 + ratio : nil
    }

    private static func isKanjiTitle(_ title: String) -> Bool {
        !title.isEmpty && title.unicodeScalars.allSatisfy { $0.properties.isIdeographic }
    }

    private static func titleNeedles(_ text: String) -> [String] {
        var seen = Set<String>()
        var needles: [String] = []
        let lines = text.split(whereSeparator: \.isNewline).map(String.init) + [text]
        for line in lines {
            let needle = line.replacingOccurrences(of: "「([^「」『』]+)』", with: "「$1」",
                                                  options: .regularExpression).compact
            if needle.count >= 2, seen.insert(needle).inserted {
                needles.append(needle)
            }
        }
        return needles
    }

    private static func rawTitleCandidate(_ text: String) -> String? {
        let lines = text.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        return lines.max { $0.count < $1.count } ?? text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func editRatio(_ lhs: String, _ rhs: String) -> Double {
        let distance = levenshtein(Array(lhs), Array(rhs))
        let longest = max(lhs.count, rhs.count)
        return longest == 0 ? 0.0 : Double(distance) / Double(longest)
    }

    private static func levenshtein(_ lhs: [Character], _ rhs: [Character]) -> Int {
        levenshtein(lhs, rhs, maxDistance: max(lhs.count, rhs.count)) ?? max(lhs.count, rhs.count)
    }

    private static func levenshtein(_ lhs: [Character], _ rhs: [Character], maxDistance: Int) -> Int? {
        if abs(lhs.count - rhs.count) > maxDistance { return nil }
        if lhs.isEmpty { return rhs.count <= maxDistance ? rhs.count : nil }
        if rhs.isEmpty { return lhs.count <= maxDistance ? lhs.count : nil }
        var previous = Array(0...rhs.count)
        var current = [Int](repeating: 0, count: rhs.count + 1)
        for row in 1...lhs.count {
            current[0] = row
            var rowMin = row
            let leftChar = lhs[row - 1]
            for col in 1...rhs.count {
                let cost = leftChar == rhs[col - 1] ? 0 : 1
                let value = min(previous[col] + 1, current[col - 1] + 1, previous[col - 1] + cost)
                current[col] = value
                if value < rowMin { rowMin = value }
            }
            if rowMin > maxDistance { return nil }
            swap(&previous, &current)
        }
        return previous[rhs.count] <= maxDistance ? previous[rhs.count] : nil
    }

    // MARK: - Chart / play type

    private static func detectPlayType(_ texts: String?...) -> IIDXPlayType {
        let joined = texts.compactMap { $0 }.joined(separator: " ").uppercased()
        if joined.contains("DOUBLE") || joined.range(of: #"\bDP\b"#, options: .regularExpression) != nil {
            return .double
        }
        return .single
    }

    private static func plausibleDifficulty(
        _ difficulty: Int,
        level: IIDXLevel,
        playType: IIDXPlayType,
        songs: [IIDXSongCandidate]
    ) -> Bool {
        guard difficulty > 0 else { return false }
        let existing = songs.lazy
            .filter { $0.playType == playType }
            .compactMap { $0.difficulties[level] }
        guard let minimum = existing.min() else { return true }
        return difficulty >= minimum
    }

    private static func detectChart(_ text: String?) -> (IIDXLevel, Int)? {
        guard let text else { return nil }
        let labels: [(String, IIDXLevel)] = [
            ("LEGGENDARIA", .leggendaria),
            ("EGGENDARIA", .leggendaria),
            ("ANOTHER", .another),
            ("HYPER", .hyper),
            ("NORMAL", .normal),
            ("BEGINNER", .beginner)
        ]
        let upper = text.uppercased()
        var foundLevel: IIDXLevel = .unknown
        for (keyword, level) in labels where upper.contains(keyword) {
            foundLevel = level
            break
        }
        guard foundLevel != .unknown else { return nil }

        var difficulty = 0
        let parts = tokens(text)
        if Array(parts.suffix(2)) == ["I", "I"] { return (foundLevel, 11) }
        for token in parts where difficulty == 0 {
            if let value = difficultyToken(token) { difficulty = value }
        }
        return (foundLevel, difficulty)
    }

    // MARK: - Value maps

    private static let clearTypeKeywords: [(String, IIDXClearType)] = [
        ("NOPLAY", .noPlay),
        ("FULLCOMBO", .fullComboClear),
        ("FULLCONBO", .fullComboClear),
        ("FCOMBO", .fullComboClear),
        ("EXHARD", .exHardClear),
        ("EXHCLEAR", .exHardClear),
        ("EXCLEAR", .exHardClear),
        ("HARDCLEAR", .hardClear),
        ("HCLEAR", .hardClear),
        ("EASYCLEAR", .easyClear),
        ("ECLEAR", .easyClear),
        ("CCLEAR", .easyClear),
        ("ASSIST", .assistClear),
        ("ACLEAR", .assistClear),
        ("AGLEAR", .assistClear),
        ("FAILED", .failed),
        ("FAILE", .failed),
        ("NORMALCLEAR", .clear),
        ("NCLEAR", .clear)
    ]

    private static func clearTypeOf(_ text: String) -> (value: String, ambiguous: Bool)? {
        var fallback: (value: String, ambiguous: Bool)?
        for line in text.split(whereSeparator: \.isNewline).map(String.init) + [text] {
            let label = clearTypeLabel(line)
            if label == "WCLEAR" || line.uppercased() == "10-CLEAR"
                || (label == "CLEAR" && line.hasPrefix("11")) {
                return (IIDXClearType.hardClear.rawValue, false)
            }
            guard !label.isEmpty else { continue }
            for (keyword, type) in clearTypeKeywords where label.contains(keyword) {
                return (type.rawValue, false)
            }
            if fallback == nil, label.contains("CLEAR") {
                fallback = (IIDXClearType.clear.rawValue, label != "CLEAR")
            }
        }
        return fallback
    }

    private static func clearTypeLabel(_ text: String) -> String {
        String(text.uppercased().filter { $0.isLetter })
            .replacingOccurrences(of: "CLEARTYPE", with: "")
            .replacingOccurrences(of: "CLCAR", with: "CLEAR")
            .replacingOccurrences(of: "CLEAF", with: "CLEAR")
            .replacingOccurrences(of: "CLCA$", with: "CLEAR", options: .regularExpression)
            .replacingOccurrences(of: "CUEAR", with: "CLEAR")
    }

    private static func gradeOf(_ text: String) -> String? {
        let components = text.uppercased().split(whereSeparator: { $0 == " " || $0 == "\t" || $0 == "\n" })
        for grade in grades where components.contains(where: { $0 == Substring(grade) }) {
            return grade
        }
        return nil
    }

    private static func confusedDigit(_ character: Character) -> Character {
        switch character {
        case "I", "L", "|": return "1"
        case "O", "Q": return "0"
        case "S": return "5"
        case "B": return "8"
        case "Z": return "2"
        case "G": return "9"
        default: return character
        }
    }

    // MARK: - Text helpers

    private static func tokens(_ text: String) -> [String] {
        text.split(whereSeparator: { $0 == " " || $0 == "\t" || $0 == "\n" }).map(String.init)
    }

    private static func difficultyToken(_ text: String) -> Int? {
        let cleaned = text.uppercased().filter { $0.isLetter || $0.isNumber }
        guard !cleaned.isEmpty, cleaned.count <= 3 else { return nil }
        let mapped = String(cleaned.map(confusedDigit))
        guard mapped.allSatisfy({ $0.isNumber }), let value = Int(mapped) else { return nil }
        return (1...12).contains(value) ? value : nil
    }

    private static func normalize(_ text: String) -> String {
        text.uppercased()
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "-", with: "")
            .replacingOccurrences(of: ":", with: "")
            .replacingOccurrences(of: "\n", with: "")
    }
}

extension IIDXResultParser {

    static func heal(_ parse: IIDXResultParse) -> IIDXResultParse {
        var healed = parse
        let perfectGreat = healed.perfectGreat
        let great = healed.great
        if healed.exScore == 0, perfectGreat + great > 0 {
            healed.exScore = 2 * perfectGreat + great
        } else if healed.exScore > 0, great == 0, perfectGreat > 0,
                  healed.exScore - 2 * perfectGreat >= 0 {
            healed.great = healed.exScore - 2 * perfectGreat
        } else if healed.exScore > 0, perfectGreat == 0, great > 0,
                  healed.exScore - great >= 0, (healed.exScore - great) % 2 == 0 {
            healed.perfectGreat = (healed.exScore - great) / 2
        }
        if healed.miss == 0, healed.bad + healed.poor > 0 {
            healed.miss = healed.bad + healed.poor
        }
        return healed
    }
}
