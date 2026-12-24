import SwiftUI

enum IIDXNoteChartArrangement: String, CaseIterable, Identifiable {
    case regular
    case mirror
    case random
    case rRandom
    case sRandom

    var id: Self { self }

    var label: LocalizedStringResource {
        switch self {
        case .regular: "NoteChart.Arrangement.Regular"
        case .mirror: "NoteChart.Arrangement.Mirror"
        case .random: "NoteChart.Arrangement.Random"
        case .rRandom: "NoteChart.Arrangement.RRandom"
        case .sRandom: "NoteChart.Arrangement.SRandom"
        }
    }

    var isRandomized: Bool {
        switch self {
        case .regular, .mirror: false
        case .random, .rRandom, .sRandom: true
        }
    }

    func arranged(_ chart: IIDXNoteChart) -> (chart: IIDXNoteChart, keyOrder: [Int]?) {
        let notes: [IIDXNoteChart.Note]
        var keyOrder: [Int]?
        switch self {
        case .regular:
            return (chart, nil)
        case .sRandom:
            notes = Self.scattered(chart.notes)
        case .mirror, .random, .rRandom:
            let laneMap = laneMap()
            notes = chart.notes.map { $0.moved(to: laneMap[$0.lane]) }
            if isRandomized {
                keyOrder = laneMap.indices.map { lane in (laneMap.firstIndex(of: lane) ?? lane) % 8 }
            }
        }
        let arranged = IIDXNoteChart(playType: chart.playType, notes: notes, tempos: chart.tempos,
                                     measures: chart.measures, noteCount: chart.noteCount,
                                     declaredNoteCount: chart.declaredNoteCount)
        return (arranged, keyOrder)
    }

    private func laneMap() -> [Int] {
        [0, 8].flatMap { offset in
            let keys = Array(1...7)
            let arranged: [Int] = switch self {
            case .regular, .sRandom: keys
            case .mirror: keys.reversed()
            case .random: keys.shuffled()
            case .rRandom: Self.rotated(Bool.random() ? keys : keys.reversed(), by: Int.random(in: 1...6))
            }
            return ([0] + arranged).map { $0 + offset }
        }
    }

    private static func rotated(_ keys: [Int], by distance: Int) -> [Int] {
        Array(keys[distance...] + keys[..<distance])
    }

    // MARK: S-RANDOM

    private static let repeatInterval = 0.125

    private static func scattered(_ notes: [IIDXNoteChart.Note]) -> [IIDXNoteChart.Note] {
        var lastNotes: [Int: IIDXNoteChart.Note] = [:]
        return notes.map { note in
            guard !IIDXNoteChart.isScratch(lane: note.lane) else { return note }
            let offset = note.lane / 8 * 8
            let free = (1...7).map { $0 + offset }.filter { lane in
                guard let last = lastNotes[lane] else { return true }
                return last.tick < note.tick && (last.endTick ?? last.tick) <= note.tick
            }
            func releaseTime(_ lane: Int) -> Double {
                lastNotes[lane].map { $0.endTime ?? $0.time } ?? -.infinity
            }
            let rested = free.filter { note.time - releaseTime($0) > repeatInterval }
            let lane = rested.randomElement()
                ?? free.shuffled().min { releaseTime($0) < releaseTime($1) }
                ?? note.lane
            let moved = note.moved(to: lane)
            lastNotes[lane] = moved
            return moved
        }
    }
}

private extension IIDXNoteChart.Note {
    func moved(to lane: Int) -> Self {
        Self(lane: lane, tick: tick, endTick: endTick, time: time, endTime: endTime)
    }
}
