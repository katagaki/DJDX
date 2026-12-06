import SwiftUI

struct LampCommunitySections: View {
    var songTitle: String
    var level: IIDXLevel
    var difficulty: Int
    var playType: IIDXPlayType
    var clearType: String
    var score: Int
    var snapshot: LampChartSnapshot
    var source: String

    private var reportSheetBuilder: (() -> LampReportSheet)? {
        guard let difficultyKey = LampServer.difficultyKey(for: level) else { return nil }
        #if DEBUG
        let allowed = LampChartSnapshot.usesSampleData || LampClient.isAvailable
        #else
        let allowed = LampClient.isAvailable
        #endif
        guard allowed else { return nil }
        return {
            LampReportSheet(
                source: source,
                songTitle: songTitle,
                level: level,
                difficulty: difficulty,
                playType: playType,
                difficultyKey: difficultyKey,
                snapshotAt: snapshot.generatedAt
            )
        }
    }

    var body: some View {
        LampClearRateSection(snapshot: snapshot, yourLamp: clearType)
        if snapshot.scores.count >= 2 {
            LampScoreDistributionSection(
                snapshot: snapshot,
                yourScore: score,
                reportSheet: reportSheetBuilder
            )
        }
    }
}

extension View {
    func loadLampSnapshot(
        songTitle: String?,
        level: IIDXLevel,
        difficulty: Int,
        playType: IIDXPlayType,
        noteCount: Int?,
        snapshot: Binding<LampChartSnapshot?>,
        source: Binding<String>
    ) -> some View {
        let currentSource = LampServer.currentSource
        let taskID = "\(songTitle ?? "")|\(level.rawValue)|\(playType.rawValue)|\(noteCount ?? 0)|\(currentSource)"
        return task(id: taskID) {
            source.wrappedValue = currentSource
            guard let songTitle, !songTitle.isEmpty, level != .unknown else {
                snapshot.wrappedValue = nil
                return
            }
            #if DEBUG
            if LampChartSnapshot.usesSampleData {
                snapshot.wrappedValue = .sample(title: songTitle, level: level,
                                                difficulty: difficulty, noteCount: noteCount)
                return
            }
            #endif
            snapshot.wrappedValue = await LampSnapshotStore.shared.snapshot(
                title: songTitle, level: level, playType: playType,
                noteCount: noteCount, source: currentSource
            )
        }
    }
}
