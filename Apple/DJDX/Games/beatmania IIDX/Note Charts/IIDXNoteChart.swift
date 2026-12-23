import Foundation

struct IIDXNoteChart: Sendable, Equatable {

    static let ticksPerBeat = 96.0
    static let ticksPerMeasure = 384.0

    struct Note: Sendable, Equatable {
        let lane: Int
        let tick: Double
        let endTick: Double?
        let time: Double
        let endTime: Double?
    }

    struct Tempo: Sendable, Equatable {
        let tick: Double
        let time: Double
        let bpm: Double
    }

    struct Measure: Sendable, Equatable {
        let number: Int
        let tick: Double
        let length: Double
    }

    let playType: IIDXPlayType
    let notes: [Note]
    let tempos: [Tempo]
    let measures: [Measure]
    let noteCount: Int
    let declaredNoteCount: Int

    var isVerified: Bool { noteCount == declaredNoteCount }
    var laneCount: Int { playType == .double ? 16 : 8 }
    var endTick: Double { measures.last.map { $0.tick + $0.length } ?? 0.0 }
    var duration: Double { time(atTick: endTick) }

    static func isScratch(lane: Int) -> Bool { lane % 8 == 0 }

    func tempo(atTick tick: Double) -> Tempo {
        tempos.last { $0.tick <= tick } ?? tempos[0]
    }

    func time(atTick tick: Double) -> Double {
        let tempo = tempo(atTick: tick)
        return tempo.time + (tick - tempo.tick) * 60.0 / (Self.ticksPerBeat * tempo.bpm)
    }

    func tick(atTime time: Double) -> Double {
        let tempo = tempos.last { $0.time <= time } ?? tempos[0]
        return tempo.tick + (time - tempo.time) * Self.ticksPerBeat * tempo.bpm / 60.0
    }

    func measure(atTick tick: Double) -> Measure? {
        measures.last { $0.tick <= tick } ?? measures.first
    }

    var bpmRange: ClosedRange<Double> {
        let values = tempos.map(\.bpm)
        return (values.min() ?? 0.0)...(values.max() ?? 0.0)
    }
}
