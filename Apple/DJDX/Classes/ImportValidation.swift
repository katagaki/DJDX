import Foundation

struct DDRScrapedRow: Decodable {
    let songIndex: String
    let title: String
    let jacket: String
    let style: String
    let difficulty: String
    let score: String
    let rank: String
    let clearKind: String
    let flareSkill: String
    let flareRank: String
}

enum ImportValidation {

    static let requiredSDVXCSVHeaders: Set<String> = [
        "楽曲名", "難易度", "楽曲レベル", "クリアランク", "ハイスコア"
    ]

    static let requiredIIDXCSVHeaders: Set<String> = [
        "タイトル",
        "NORMAL スコア", "NORMAL クリアタイプ",
        "HYPER スコア", "HYPER クリアタイプ",
        "ANOTHER スコア", "ANOTHER クリアタイプ"
    ]

    static let requiredIIDXTowerCSVHeaders: Set<String> = [
        "プレー日", "鍵盤", "スクラッチ"
    ]

    private static let requiredIIDXScoreLevels = ["NORMAL", "HYPER", "ANOTHER"]

    static func validSDVXRecords(from csvString: String) -> [SDVXSongRecord] {
        let sanitized = csvString.hasPrefix("\u{FEFF}") ? String(csvString.dropFirst()) : csvString
        let parsedCSV = CSwiftV(with: sanitized)
        let headers = Set(parsedCSV.headers.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) })
        guard requiredSDVXCSVHeaders.isSubset(of: headers),
              let keyedRows = parsedCSV.keyedRows else { return [] }
        return keyedRows.compactMap { row in
            guard let title = row["楽曲名"], !title.isEmpty,
                  let difficulty = row["難易度"], !difficulty.isEmpty,
                  let level = row["楽曲レベル"], !level.isEmpty,
                  let clearType = row["クリアランク"], !clearType.isEmpty,
                  let highScoreText = row["ハイスコア"],
                  let highScore = Int(highScoreText), highScore >= 0 else {
                return nil
            }
            return SDVXSongRecord(csvRowData: row)
        }
    }

    static func validIIDXRecords(from csvString: String) -> [IIDXSongRecord] {
        let sanitized = csvString.hasPrefix("\u{FEFF}") ? String(csvString.dropFirst()) : csvString
        let parsedCSV = CSwiftV(with: sanitized)
        let headers = Set(parsedCSV.headers.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) })
        guard requiredIIDXCSVHeaders.isSubset(of: headers),
              let keyedRows = parsedCSV.keyedRows else { return [] }
        return keyedRows.compactMap { row in
            guard let title = row["タイトル"], !title.isEmpty else { return nil }
            for level in requiredIIDXScoreLevels {
                guard let scoreText = row["\(level) スコア"],
                      let score = Int(scoreText), score >= 0,
                      let clearType = row["\(level) クリアタイプ"], !clearType.isEmpty else {
                    return nil
                }
            }
            return IIDXSongRecord(csvRowData: row)
        }
    }

    static func validIIDXTowerEntries(from csvString: String) -> [Double: IIDXTowerEntry] {
        let sanitized = csvString.hasPrefix("\u{FEFF}") ? String(csvString.dropFirst()) : csvString
        let parsedCSV = CSwiftV(with: sanitized)
        let headers = Set(parsedCSV.headers.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) })
        guard requiredIIDXTowerCSVHeaders.isSubset(of: headers),
              let keyedRows = parsedCSV.keyedRows else { return [:] }

        let dateFormatter = DateFormatter()
        dateFormatter.locale = Locale(identifier: "en_US_POSIX")
        dateFormatter.dateFormat = "yyyy/MM/dd"

        var entriesByDate: [Double: IIDXTowerEntry] = [:]
        for keyedRow in keyedRows {
            guard let playDateString = keyedRow["プレー日"],
                  let playDate = dateFormatter.date(from: playDateString),
                  let keyCountString = keyedRow["鍵盤"],
                  let keyCount = Int(keyCountString), keyCount >= 0,
                  let scratchCountString = keyedRow["スクラッチ"],
                  let scratchCount = Int(scratchCountString), scratchCount >= 0 else {
                continue
            }
            entriesByDate[playDate.timeIntervalSince1970] = IIDXTowerEntry(
                playDate: playDate, keyCount: keyCount, scratchCount: scratchCount
            )
        }
        return entriesByDate
    }

    static func validDDRRecords(from rows: [DDRScrapedRow]) -> [DDRSongRecord] {
        rows.compactMap { row in
            guard !row.songIndex.isEmpty,
                  !row.title.isEmpty,
                  let style = DDRPlayStyle(rawValue: row.style),
                  let difficulty = DDRDifficulty(rawValue: row.difficulty) else { return nil }
            let record = DDRSongRecord()
            record.songIndex = row.songIndex
            record.title = row.title
            record.jacketPath = row.jacket
            record.style = style.rawValue
            record.difficulty = difficulty.rawValue
            record.score = parseDDRScore(row.score)
            record.rank = strippedDDRStem(row.rank, prefix: "rank_s_")
            record.clearKind = strippedDDRStem(row.clearKind, prefix: "cl_")
            record.flareSkill = parseDDRScore(row.flareSkill)
            record.flareRank = strippedDDRStem(row.flareRank, prefix: "flare_")
            return record
        }
    }

    static func strippedDDRStem(_ stem: String, prefix: String) -> String {
        var token = stem
        if token.hasPrefix(prefix) {
            token.removeFirst(prefix.count)
        }
        if token == "none" || token == "nodisp" || token.isEmpty {
            return ""
        }
        return token
    }

    static func parseDDRScore(_ text: String) -> Int {
        Int(text.filter(\.isNumber)) ?? 0
    }

    static func validPolarisChordRecords(from jsonRows: [[String: Any]]) -> [PolarisChordSongRecord] {
        jsonRows.compactMap { row in
            guard let title = row["title"] as? String, !title.isEmpty,
                  row["difficulty"] != nil, !(row["difficulty"] is NSNull),
                  row["score"] != nil, !(row["score"] is NSNull),
                  row["rate"] != nil, !(row["rate"] is NSNull),
                  row["clearStatus"] != nil, !(row["clearStatus"] is NSNull) else {
                return nil
            }
            let record = PolarisChordSongRecord(jsonRow: row)
            guard record.difficultyEnum != .unknown else { return nil }
            return record
        }
    }

    static func mergedWikiIIDXSongs(
        latestSongs: [IIDXSong]?,
        existingSongs: [IIDXSong]?,
        levels: [String: IIDXSongLevels]?
    ) -> [IIDXSong]? {
        guard let latestSongs, !latestSongs.isEmpty,
              let existingSongs, !existingSongs.isEmpty,
              let levels, !levels.isEmpty else {
            return nil
        }
        let iidxSongs = latestSongs + existingSongs
        for song in iidxSongs {
            if let entry = levels[song.title.compact] {
                song.spLevels = entry.single
                song.dpLevels = entry.double
            }
        }
        return iidxSongs
    }

    static func mergedDDRSongMetas(
        oldSongs: [DDRSongMeta]?,
        newSongs: [DDRSongMeta]?
    ) -> [DDRSongMeta]? {
        guard let oldSongs, !oldSongs.isEmpty,
              let newSongs, !newSongs.isEmpty else {
            return nil
        }
        return oldSongs + newSongs
    }
}
