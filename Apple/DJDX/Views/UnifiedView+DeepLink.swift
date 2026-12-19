import SwiftUI

extension UnifiedView {
    func handleDeepLink(_ url: URL) {
        guard url.scheme == "djdx",
              let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            return
        }
        let queryItems = components.queryItems ?? []
        func value(for name: String) -> String? {
            queryItems.first { $0.name.lowercased() == name.lowercased() }?.value
        }

        switch url.host {
        case "update":
            guard value(for: "type")?.lowercased() == "datasource",
                  let id = value(for: "id"),
                  let source = ExternalDataSourceID.allCases.first(where: {
                      $0.rawValue.lowercased() == id.lowercased()
                  }) else {
                return
            }
            Task { await ExternalDataReloader.reload(source, iidxVersion: iidxVersion) }

        case "open":
            isPresentingImport = false
            let type = value(for: "type")?.lowercased()
            let game = value(for: "game")?.lowercased()
            guard let game, let target = Self.game(named: game), target.isAvailable else { return }
            if type == "detail" {
                guard let songName = value(for: "songName"), !songName.isEmpty else { return }
                let reference = ChartReference(game: target,
                                               playStyle: value(for: "style") ?? "",
                                               difficulty: value(for: "difficulty") ?? "",
                                               title: songName)
                Task { await openScoreDetail(reference) }
                return
            }
            navigationManager.popToRoot()
            appMode = .imports
            selectedGame = target
            if value(for: "view")?.lowercased() == "analytics" {
                Task { await openAnalytics(for: target) }
            }

        case "session":
            switch url.lastPathComponent.lowercased() {
            case "start":
                isPresentingImport = false
                navigationManager.popToRoot()
                selectedGame = .iidxArcade
                appMode = .sessions
                if sessionStore.activeSession == nil { sessionStore.startSession() }
            case "capture":
                if sessionStore.activeSession != nil {
                    navigationManager.popToRoot()
                    appMode = .sessions
                    sessionStore.requestCapture()
                }
            case "stop":
                if sessionStore.activeSession != nil { sessionStore.endSession() }
            case "pause":
                let bridge = IIDXSessionWorkoutBridge.shared
                if bridge.isSessionActive { bridge.setWorkoutPaused(!bridge.isPaused) }
            default:
                return
            }

        case "prune":
            Task {
                let report = await StoragePruner.prune()
                await MainActor.run {
                    storageReport = report
                    isPruneCompleted = true
                }
            }

        case "tierlist":
            guard let share = TierListShare.decode(url.absoluteString) else { return }
            tierListShare = share

        case "reonboard":
            isPresentingOnboarding = true

        default:
            break
        }
    }

    var storageReportSummary: String {
        func line(_ key: String.LocalizationValue, _ bytes: Int64) -> String {
            "\(String(localized: key)): \(bytes.formatted(.byteCount(style: .file)))"
        }
        var lines = [
            line("Alert.Prune.Freed", storageReport.freed),
            line("Alert.Prune.Total", storageReport.total),
            ""
        ]
        lines.append(contentsOf: storageReport.largest.map {
            "\($0.path)  \($0.bytes.formatted(.byteCount(style: .file)))"
        })
        return lines.joined(separator: "\n")
    }

    static func game(named name: String) -> Game? {
        switch name {
        case "iidx", "iidxarcade", "beatmania": .iidxArcade
        case "infinitas", "iidxinfinitas": .iidxInfinitas
        case "sdvx", "soundvoltex": .soundVoltex
        case "polaris", "polarischord": .polarisChord
        case "ddr", "ddrworld", "dancedancerevolution": .danceDanceRevolution
        case "gitadora", "gfdm", "guitarfreaks", "drummania": .gitadora
        default: nil
        }
    }

    func openScoreDetail(_ reference: ChartReference) async {
        if reference.game.isIIDXFamily {
            await openIIDXScoreDetail(reference)
            return
        }
        guard let entry = await ChartCatalog.entry(for: reference) else {
            debugPrint("Deep link: no \(reference.game.shortName) chart found for \(reference.title)")
            return
        }
        navigationManager.popToRoot()
        appMode = .imports
        selectedGame = reference.game
        if case .ddr(let record) = entry.record {
            ddrStyleToShow = record.styleEnum
        }
        if case .gitadora(let record) = entry.record {
            gitadoraInstrument = record.instrumentEnum
        }
        try? await Task.sleep(for: .milliseconds(150))
        switch entry.record {
        case .sdvx(let record): navigationManager.push(SDVXScoresPath.scoreViewer(songRecord: record))
        case .ddr(let record): navigationManager.push(DDRScoresPath.scoreViewer(songRecord: record))
        case .polarisChord(let record): navigationManager.push(PolarisChordScoresPath.scoreViewer(songRecord: record))
        case .gitadora(let record): navigationManager.push(GITADORAScoresPath.scoreViewer(songRecord: record))
        case .iidx: break
        }
    }

    func openIIDXScoreDetail(_ reference: ChartReference) async {
        navigationManager.popToRoot()
        appMode = .imports
        selectedGame = reference.game
        if let playType = IIDXPlayType(rawValue: reference.playStyle) {
            playTypeToShow = playType
        }
        let reader = IIDXReader()
        guard let record = await resolveIIDXSongRecord(named: reference.title, using: reader) else {
            debugPrint("Deep link: no IIDX song record found for \(reference.title)")
            return
        }
        let requestedLevel = IIDXLevel(csvValue: reference.difficulty)
        let level = requestedLevel == .unknown ? highestDifficultyLevel(for: record) : requestedLevel
        try? await Task.sleep(for: .milliseconds(150))
        navigationManager.push(ScoresPath.scoreViewer(songRecord: record, initialLevel: level))
    }

    func openAnalytics(for game: Game) async {
        try? await Task.sleep(for: .milliseconds(150))
        switch game {
        case .iidxArcade, .iidxInfinitas: navigationManager.push(AnalyticsPath.clearTypeOverviewGraph)
        case .soundVoltex: navigationManager.push(SDVXAnalyticsPath.clearBreakdownDetail)
        case .polarisChord: navigationManager.push(PolarisChordAnalyticsPath.clearBreakdownDetail)
        case .danceDanceRevolution: navigationManager.push(DDRAnalyticsPath.clearBreakdownDetail)
        case .gitadora: navigationManager.push(GITADORAAnalyticsPath.clearBreakdownDetail)
        }
    }

    func highestDifficultyLevel(for record: IIDXSongRecord) -> IIDXLevel {
        let candidates: [(IIDXLevel, Int)] = [
            (.beginner, record.beginnerScore.difficulty),
            (.normal, record.normalScore.difficulty),
            (.hyper, record.hyperScore.difficulty),
            (.another, record.anotherScore.difficulty),
            (.leggendaria, record.leggendariaScore.difficulty)
        ]
        var best: (IIDXLevel, Int)?
        for candidate in candidates where candidate.1 != 0 {
            if best == nil || candidate.1 >= best!.1 {
                best = candidate
            }
        }
        return best?.0 ?? .all
    }

    func resolveIIDXSongRecord(named songName: String, using reader: IIDXReader) async -> IIDXSongRecord? {
        if let importGroup = await reader.importGroup(for: .now, version: iidxVersion) {
            let records = await reader.songRecords(for: importGroup.id, playType: playTypeToShow)
            if let exact = records.first(where: { $0.title.compact == songName.compact }) {
                return exact
            }
            if let fuzzy = records.first(where: { $0.title.localizedCaseInsensitiveContains(songName) }) {
                return fuzzy
            }
        }
        let matching = await reader.songRecordsForSong(title: songName)
        return matching.first { $0.playType == playTypeToShow } ?? matching.first
    }
}
