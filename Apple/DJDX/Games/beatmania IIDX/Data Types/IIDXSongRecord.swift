import Foundation

let songLevelCSVHeaders: [String] = ["BEGINNER", "NORMAL", "HYPER", "ANOTHER", "LEGGENDARIA"]

final class IIDXSongRecord: Equatable, Hashable, @unchecked Sendable {
    var version: String = ""
    var title: String = "" {
        didSet { cachedTitleCompact = title.compact }
    }
    private var cachedTitleCompact: String = ""
    var genre: String = ""
    var artist: String = ""
    var playCount: Int = 0
    var beginnerScore: IIDXLevelScore = IIDXLevelScore()
    var normalScore: IIDXLevelScore = IIDXLevelScore()
    var hyperScore: IIDXLevelScore = IIDXLevelScore()
    var anotherScore: IIDXLevelScore = IIDXLevelScore()
    var leggendariaScore: IIDXLevelScore = IIDXLevelScore()
    var playType: IIDXPlayType = IIDXPlayType.single
    var lastPlayDate: Date = Date.distantPast

    init() {}

    // Based on EPOLIS CSV format
    init(csvRowData: [String: Any], playType: IIDXPlayType? = nil) {
        self.version = csvRowData["バージョン"] as? String ?? ""
        self.title = csvRowData["タイトル"] as? String ?? ""
        self.cachedTitleCompact = self.title.compact
        self.genre = csvRowData["ジャンル"] as? String ?? ""
        self.artist = csvRowData["アーティスト"] as? String ?? ""
        self.playCount = Self.playCount(from: csvRowData)

        for songLevelCSVHeader in songLevelCSVHeaders {
            let songLevel = IIDXLevel(csvValue: songLevelCSVHeader)
            if songLevel != .unknown {
                let score = IIDXLevelScore(
                    level: songLevel,
                    difficulty: Int(csvRowData["\(songLevelCSVHeader) 難易度"] as? String ?? "0") ?? 0,
                    score: Int(csvRowData["\(songLevelCSVHeader) スコア"] as? String ?? "0") ?? 0,
                    perfectGreatCount: Int(csvRowData["\(songLevelCSVHeader) PGreat"] as? String ?? "0") ?? 0,
                    greatCount: Int(csvRowData["\(songLevelCSVHeader) Great"] as? String ?? "0") ?? 0,
                    missCount: Int(csvRowData["\(songLevelCSVHeader) ミスカウント"] as? String ?? "0") ?? 0,
                    clearType: csvRowData["\(songLevelCSVHeader) クリアタイプ"] as? String ?? "",
                    djLevel: csvRowData["\(songLevelCSVHeader) DJ LEVEL"] as? String ?? ""
                )
                switch songLevelCSVHeader {
                case "BEGINNER": self.beginnerScore = score
                case "NORMAL": self.normalScore = score
                case "HYPER": self.hyperScore = score
                case "ANOTHER": self.anotherScore = score
                case "LEGGENDARIA": self.leggendariaScore = score
                default: break
                }
            }
        }

        self.lastPlayDate = Self.lastPlayDate(from: csvRowData)

        if let playType {
            self.playType = playType
        }
    }

    private static func playCount(from csvRowData: [String: Any]) -> Int {
        if let playCount = csvRowData["プレー回数"] as? String {
            return Int(playCount) ?? 0
        }
        return songLevelCSVHeaders.reduce(0) { total, header in
            total + (Int(csvRowData["\(header) プレー回数"] as? String ?? "0") ?? 0)
        }
    }

    private static func lastPlayDate(from csvRowData: [String: Any]) -> Date {
        let dateFormatter = DateFormatter()
        dateFormatter.locale = Locale(identifier: "en_US_POSIX")
        dateFormatter.dateFormat = "yyyy-MM-dd HH:mm"
        if let lastPlayDate = csvRowData["最終プレー日時"] as? String {
            return dateFormatter.date(from: lastPlayDate) ?? .distantPast
        }
        return songLevelCSVHeaders
            .compactMap { csvRowData["\($0) 最終プレー日時"] as? String }
            .compactMap { dateFormatter.date(from: $0) }
            .max() ?? .distantPast
    }

    func scores() -> [IIDXLevelScore] {
        let scores = [beginnerScore, normalScore, hyperScore, anotherScore, leggendariaScore]
        return scores.filter({ $0.difficulty != 0 })
    }

    func score(for difficulty: IIDXDifficulty) -> IIDXLevelScore? {
        let scores = [beginnerScore, normalScore, hyperScore, anotherScore, leggendariaScore]
        return scores.first(where: { $0.difficulty == difficulty.rawValue })
    }

    func score(for level: IIDXLevel) -> IIDXLevelScore? {
        switch level {
        case .beginner: return beginnerScore
        case .normal: return normalScore
        case .hyper: return hyperScore
        case .another: return anotherScore
        case .leggendaria: return leggendariaScore
        default: return nil
        }
    }

    func titleCompact() -> String {
        return cachedTitleCompact
    }

    static func hasNewPlays(in latest: [IIDXSongRecord], since previous: [IIDXSongRecord]) -> Bool {
        let previousByKey = Dictionary(
            previous.map { ([$0.titleCompact(), $0.artist.compact], $0) }, uniquingKeysWith: { _, last in last }
        )
        return latest.contains { record in
            let old = previousByKey[[record.titleCompact(), record.artist.compact]] ?? IIDXSongRecord()
            return record.playCount != old.playCount || songLevelCSVHeaders.contains { header in
                let level = IIDXLevel(csvValue: header)
                guard let new = record.score(for: level), new.score > 0 else { return false }
                guard let old = old.score(for: level) else { return true }
                return new.score != old.score || new.clearType != old.clearType
                    || new.djLevel != old.djLevel || new.missCount != old.missCount
            }
        }
    }

    static func == (lhs: IIDXSongRecord, rhs: IIDXSongRecord) -> Bool {
        return lhs.titleCompact() == rhs.titleCompact() &&
        lhs.artist == rhs.artist &&
        lhs.beginnerScore == rhs.beginnerScore &&
        lhs.normalScore == rhs.normalScore &&
        lhs.hyperScore == rhs.hyperScore &&
        lhs.anotherScore == rhs.anotherScore &&
        lhs.leggendariaScore == rhs.leggendariaScore &&
        lhs.playType == rhs.playType
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(titleCompact())
        hasher.combine(artist)
        hasher.combine(playType)
    }
}

struct IIDXLevelScore: Codable, Equatable, Hashable {
    var level: IIDXLevel
    var difficulty: Int
    var score: Int
    var perfectGreatCount: Int
    var greatCount: Int
    var missCount: Int
    var clearType: String
    var djLevel: String

    init(level: IIDXLevel = .unknown,
         difficulty: Int = 0,
         score: Int = 0,
         perfectGreatCount: Int = 0,
         greatCount: Int = 0,
         missCount: Int = 0,
         clearType: String = "NO PLAY",
         djLevel: String = "---") {
        self.level = level
        self.difficulty = difficulty
        self.score = score
        self.perfectGreatCount = perfectGreatCount
        self.greatCount = greatCount
        self.missCount = missCount
        self.clearType = clearType
        self.djLevel = djLevel
    }

    func djLevelEnum() -> IIDXDJLevel {
        IIDXDJLevel(rawValue: djLevel) ?? .none
    }

    static func == (lhs: IIDXLevelScore, rhs: IIDXLevelScore) -> Bool {
        return lhs.level == rhs.level &&
        lhs.difficulty == rhs.difficulty &&
        lhs.score == rhs.score &&
        lhs.clearType == rhs.clearType
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(level)
        hasher.combine(difficulty)
        hasher.combine(score)
        hasher.combine(clearType)
    }
}
