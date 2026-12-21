import Foundation

extension AnalyticsModel {
    struct SessionSnapshot: Sendable {
        let date: Date
        let clearTypes: [Int: [String: Int]]
        let grades: [Int: [String: Int]]
        let entries: NewEntrySet
        let suggestions: IIDXSuggestionSet?
    }

    nonisolated static func sessionSnapshots(
        after group: ImportGroup?, playType: IIDXPlayType, filters: FilterOptions?
    ) async -> [SessionSnapshot] {
        let plays = IIDXPlaySessionsDatabase.shared.reviewedPlays(playType: playType)
        guard !plays.isEmpty else { return [] }
        let reader = IIDXReader()
        let metadata = await reader.songMetadata()
        var records = await loadRecords(for: group, playType: playType)
        let cutoff = group?.importDate ?? .distantPast
        let batches = Dictionary(grouping: plays) { $0.captureDate <= cutoff ? "" : $0.sessionID }
            .values.sorted { $0[0].captureDate < $1[0].captureDate }
        var snapshots: [SessionSnapshot] = []
        for (index, batch) in batches.enumerated() {
            let merged = IIDXUnifiedScores.merge(imports: records, plays: batch, metadata: metadata)
            guard !merged.provisional.isEmpty || batch[0].captureDate > cutoff else { continue }
            let entries = computeNewEntries(latestRecords: merged.records, previousRecords: records, filters: filters)
            records = merged.records
            var lamps: [Int: [String: Int]] = [:]
            var grades: [Int: [String: Int]] = [:]
            for record in records {
                if let filters, !filters.versions.isEmpty, !filters.versions.contains(record.version) { continue }
                for value in record.scores() where value.score > 0 {
                    if let filters, !score(value, level: value.level, matches: filters) { continue }
                    lamps[value.difficulty, default: [:]][value.clearType, default: 0] += 1
                    grades[value.difficulty, default: [:]][value.djLevel, default: 0] += 1
                }
            }
            let suggestions = index == batches.count - 1 ? computeSuggestions(
                records: records, songs: await reader.songCompactTitles(), playType: playType, filters: filters
            ) : nil
            snapshots.append(SessionSnapshot(date: max(cutoff, batch[0].captureDate), clearTypes: lamps,
                                             grades: grades, entries: entries, suggestions: suggestions))
        }
        return snapshots
    }

    func applySession(_ snapshot: SessionSnapshot) {
        clearTypePerDifficulty = buildOrderedClearType(from: snapshot.clearTypes)
        djLevelPerDifficulty = convertToEnumKeyed(buildOrderedDJLevel(from: snapshot.grades))
        clearTypePerImportGroup[snapshot.date] = clearTypePerDifficulty
        djLevelPerImportGroup[snapshot.date] = buildOrderedDJLevel(from: snapshot.grades)
        if progressPerImportGroup.last?.date != snapshot.date {
            progressPerImportGroup.append(IIDXProgressPoint(
                date: snapshot.date, newClears: snapshot.entries.clearLamps, newHighScores: snapshot.entries.scoreUpdates
            ))
            applyNewEntries(snapshot.entries)
        }
        if let suggestions = snapshot.suggestions {
            djLevelSuggestions = suggestions.djLevels
            clearLampSuggestionCandidates = suggestions.clearLamps
            longUnplayedSuggestions = suggestions.longUnplayed
        }
    }
}
