import Foundation

@main
struct ImportValidationTests {
    static func main() throws {
        try testSDVXValidation()
        try testIIDXAndTowerValidation()
        testDDRAndPolarisValidation()
        testExternalDataCompleteness()
        print("Import validation and completeness tests passed")
    }

    private static func testSDVXValidation() throws {
        expect(ImportValidation.validSDVXRecords(from: "楽曲名,備考\nSong,Test\n").isEmpty,
               "SDVX CSV missing score columns must be rejected")
        let header = "楽曲名,難易度,楽曲レベル,クリアランク,ハイスコア"
        expect(ImportValidation.validSDVXRecords(from: "\(header)\nSong,EXHAUST,16,COMPLETE,not_a_number\n").isEmpty,
               "SDVX CSV with non-numeric score must be rejected")
        expect(ImportValidation.validSDVXRecords(from: "\(header)\nSong,EXHAUST\n").isEmpty,
               "SDVX CSV with truncated row must be rejected")

        let sample = try String(contentsOfFile: "DJDX/SampleDataSDVX.csv", encoding: .utf8)
        let records = ImportValidation.validSDVXRecords(from: sample)
        expect(records.count == 994, "Real SampleDataSDVX.csv must parse all 994 rows (got \(records.count))")
    }

    private static func testIIDXAndTowerValidation() throws {
        expect(ImportValidation.validIIDXRecords(from: "タイトル,備考\nSong,Test\n").isEmpty,
               "IIDX CSV missing score columns must be rejected")
        let header = "タイトル,NORMAL スコア,NORMAL クリアタイプ,HYPER スコア,HYPER クリアタイプ,ANOTHER スコア,ANOTHER クリアタイプ"
        expect(ImportValidation.validIIDXRecords(from: "\(header)\nSong,bad,CLEAR,0,NO PLAY,0,NO PLAY\n").isEmpty,
               "IIDX CSV with non-numeric score must be rejected")
        expect(ImportValidation.validIIDXRecords(from: "\(header)\nSong,100,,0,NO PLAY,0,NO PLAY\n").isEmpty,
               "IIDX CSV with empty clear type must be rejected")

        let arcade = try String(contentsOfFile: "DJDX/SampleData.csv", encoding: .utf8)
        let arcadeRecords = ImportValidation.validIIDXRecords(from: arcade)
        expect(arcadeRecords.count == 1563, "Real SampleData.csv must parse all 1563 rows (got \(arcadeRecords.count))")

        let infinitas = try String(contentsOfFile: "DJDX/SampleDataInfinitas.csv", encoding: .utf8)
        let infinitasRecords = ImportValidation.validIIDXRecords(from: infinitas)
        expect(infinitasRecords.count == 34, "Real SampleDataInfinitas.csv must parse all 34 rows (got \(infinitasRecords.count))")

        expect(ImportValidation.validIIDXTowerEntries(from: "プレー日,メモ\n2026/01/01,Test\n").isEmpty,
               "Tower CSV missing key/scratch columns must be rejected")
        let tower = ImportValidation.validIIDXTowerEntries(from: "プレー日,鍵盤,スクラッチ\n2026/01/01,500,50\n")
        expect(tower.count == 1, "Valid Tower CSV must parse")
    }

    private static func testDDRAndPolarisValidation() {
        let invalidDDR = DDRScrapedRow(
            songIndex: "1", title: "Song", jacket: "", style: "UNKNOWN",
            difficulty: "EXPERT", score: "950000", rank: "", clearKind: "", flareSkill: "", flareRank: ""
        )
        let validDDR = DDRScrapedRow(
            songIndex: "1", title: "Song", jacket: "", style: "SINGLE",
            difficulty: "EXPERT", score: "950000", rank: "", clearKind: "", flareSkill: "", flareRank: ""
        )
        expect(ImportValidation.validDDRRecords(from: [invalidDDR]).isEmpty, "Invalid DDR style must be rejected")
        expect(ImportValidation.validDDRRecords(from: [validDDR]).count == 1, "Valid DDR row must parse")

        expect(ImportValidation.validPolarisChordRecords(from: [["title": "Song"]]).isEmpty,
               "Polaris Chord row missing score fields must be rejected")
        let validPolaris: [[String: Any]] = [[
            "title": "Song", "difficulty": 2, "rate": 9850, "score": 985000, "clearStatus": 2
        ]]
        expect(ImportValidation.validPolarisChordRecords(from: validPolaris).count == 1,
               "Valid Polaris Chord row must parse")
    }

    private static func testExternalDataCompleteness() {
        let newSong = IIDXSong()
        newSong.title = "New Song"
        let oldSong = IIDXSong()
        oldSong.title = "Old Song"
        let latest = [newSong]
        let existing = [oldSong]
        let levels: [String: IIDXSongLevels] = [
            "New Song".compact: IIDXSongLevels(single: [.another: 11], double: [:])
        ]

        expect(ImportValidation.mergedWikiIIDXSongs(latestSongs: [], existingSongs: existing, levels: levels) == nil,
               "Empty latestSongs array must reject replacement")
        expect(ImportValidation.mergedWikiIIDXSongs(latestSongs: latest, existingSongs: [], levels: levels) == nil,
               "Empty existingSongs array must reject replacement")
        expect(ImportValidation.mergedWikiIIDXSongs(latestSongs: latest, existingSongs: existing, levels: [:]) == nil,
               "Empty levels dictionary must reject replacement")
        let mergedIIDX = ImportValidation.mergedWikiIIDXSongs(latestSongs: latest, existingSongs: existing, levels: levels)
        expect(mergedIIDX?.count == 2, "Complete IIDX wiki datasets must merge")

        let oldDDR = [DDRSongMeta(title: "Old DDR", version: 1, levelStrings: ["1","2","3","4","5","2","3","4","5"])]
        let newDDR = [DDRSongMeta(title: "New DDR", version: 20, levelStrings: ["1","2","3","4","5","2","3","4","5"])]
        expect(ImportValidation.mergedDDRSongMetas(oldSongs: oldDDR, newSongs: []) == nil,
               "Empty newSongs array must reject DDR replacement")
        expect(ImportValidation.mergedDDRSongMetas(oldSongs: [], newSongs: newDDR) == nil,
               "Empty oldSongs array must reject DDR replacement")
        expect(ImportValidation.mergedDDRSongMetas(oldSongs: oldDDR, newSongs: newDDR)?.count == 2,
               "Complete DDR wiki datasets must merge")
    }

    private static func expect(_ condition: Bool, _ message: String) {
        guard !condition else { return }
        print("FAILED: \(message)")
        exit(1)
    }
}
