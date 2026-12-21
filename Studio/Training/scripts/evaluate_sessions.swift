import Foundation

@main
struct EvaluateSessions {
    static func main() async throws {
        let manifest = URL(fileURLWithPath: CommandLine.arguments[1])
        let base = manifest.deletingLastPathComponent()
        let songs = try catalog(base.appendingPathComponent("charts.tsv"))
        let data = try Data(contentsOf: base.appendingPathComponent("records.json"))
        guard let records = try JSONSerialization.jsonObject(with: data) as? [String: [Any]] else {
            throw CocoaError(.fileReadCorruptFile)
        }
        let fields = ["layout", "title", "level", "difficulty", "clear", "grade", "EX", "miss",
                      "PGREAT", "GREAT", "GOOD", "BAD", "POOR"]
        var totals = [String: Int]()
        var hits = [String: Int]()
        func count(_ key: String, _ match: Bool) {
            totals[key, default: 0] += 1
            hits[key, default: 0] += match ? 1 : 0
        }
        var seen = Set<String>()
        let rows = try String(contentsOf: manifest, encoding: .utf8).split(separator: "\n")
        guard !rows.isEmpty else { throw CocoaError(.fileReadCorruptFile) }
        for row in rows {
            let parts = row.components(separatedBy: "\t")
            guard parts.count == 4, seen.insert(parts[1]).inserted,
                  ["SP 1P", "SP 2P", "DP", "-"].contains(parts[2]),
                  parts[3] == "-" || Int(parts[3]) != nil else { throw CocoaError(.fileReadCorruptFile) }
            let name = parts[1]
            let image = try Data(contentsOf: base.appendingPathComponent(name))
            let regions = try await IIDXResultReader.detect(imageData: image)
            let parsed = IIDXResultParser.heal(IIDXResultParser.parse(regions: regions, songs: songs))
            let style = regions.first { $0.label == "play_style" }?.text ?? "-"
            let layout = style == parts[2] && style != "-" && parsed.playType == (style == "DP" ? .double : .single)
            let match = layout && parsed.exScore == Int(parts[3])
            if !match { print("MISS", row, style, parsed.exScore) }
            let groups = Set(["all", parts[0], parts[2], parts[0] + " " + parts[2]])
            for key in groups { count("layout+EX " + key, match) }
            guard let expected = records[name] else { continue }
            guard expected.count == fields.count, expected[0] as? String == parts[2],
                  expected[6] as? Int == Int(parts[3]) else { throw CocoaError(.fileReadCorruptFile) }
            let actual: [Any] = [style, parsed.songTitle ?? "-", parsed.level.code(), parsed.difficulty,
                                 parsed.clearType, parsed.djLevel, parsed.exScore, parsed.miss, parsed.perfectGreat,
                                 parsed.great, parsed.good, parsed.bad, parsed.poor]
            var correct = match && parsed.matchedSongID != nil
            for index in fields.indices where !(expected[index] is NSNull) {
                let ok = String(describing: actual[index]) == String(describing: expected[index])
                if !ok { print("FIELD", name, fields[index], expected[index], "got", actual[index]) }
                count("field " + fields[index], ok)
                correct = correct && ok
            }
            if parsed.matchedSongID == nil { print("UNMATCHED", name) }
            let kind = expected.contains { $0 is NSNull } ? "partial " : "complete "
            for key in groups { count(kind + key, correct) }
        }
        for key in totals.keys.sorted() {
            let correct = hits[key, default: 0], total = totals[key, default: 0]
            print(key, correct, "/", total, String(format: "%.2f%%", Double(correct) * 100 / Double(total)))
        }
    }

    private static func catalog(_ url: URL) throws -> [IIDXSongCandidate] {
        let rows = try String(contentsOf: url, encoding: .utf8).split(separator: "\n")
        let artistURL = url.deletingLastPathComponent().appendingPathComponent("artists.json")
        let artists = FileManager.default.fileExists(atPath: artistURL.path)
            ? try JSONDecoder().decode([String: String].self, from: Data(contentsOf: artistURL)) : [:]
        var songs = [IIDXSongCandidate]()
        for (id, row) in rows.enumerated() {
            let fields = row.components(separatedBy: "\t")
            guard fields.count == 19 else { throw CocoaError(.fileReadCorruptFile) }
            for type in [IIDXPlayType.single, .double] {
                var levels = [IIDXLevel: Int](), notes = [IIDXLevel: Int]()
                for (index, level) in IIDXLevel.sorted.enumerated() {
                    if index == 0 && type == .double { continue }
                    let column = index + (type == .single ? 1 : 5)
                    if let value = Int(fields[column]), value > 0 { levels[level] = value }
                    if let value = Int(fields[column + 9]), value > 0 { notes[level] = value }
                }
                songs.append(IIDXSongCandidate(id: Int64(id), title: fields[0], compact: fields[0].compact,
                                               playType: type, difficulties: levels, noteCounts: notes,
                                               artist: artists[fields[0]] ?? ""))
            }
        }
        return songs
    }
}
