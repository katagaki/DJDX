import Foundation

enum TextageScoreDecoder {

    private static let base64 = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/".utf8)
    private static let base64Values = Dictionary(uniqueKeysWithValues: base64.enumerated().map { ($1, $0) })
    private static let ticksPerPixel = 3.0
    private static let defaultHoldPixels = 30.0

    private static let repeatedSteps: [Character: (offset: Int, stride: Int)] = [
        "C": (0, 192), "c": (96, 192), "R": (0, 96), "r": (48, 96), "P": (0, 48), "p": (24, 48)
    ]
    private static let packedSteps: [Character: (offset: Int, stride: Int)] = [
        "B": (0, 192), "b": (96, 192), "Q": (0, 96), "q": (48, 96), "O": (0, 48), "o": (24, 48),
        "X": (0, 24), "x": (12, 24), "Z": (0, 12), "S": (0, 64), "s": (32, 64), "T": (0, 32),
        "t": (16, 32), "U": (0, 16)
    ]

    private struct Hold {
        let lane: Int
        let start: Double
        let end: Double
        let isStart: Bool
        let isEnd: Bool
    }

    private struct LaneTick: Hashable {
        let lane: Int
        let tick: Double
    }

    // MARK: Decoding

    static func chart(html: String, level: IIDXLevel, playType: IIDXPlayType) throws -> IIDXNoteChart {
        var interpreter = try TextageScriptInterpreter(source: script(in: html),
                                                       variables: variables(level: level, playType: playType))
        try interpreter.run()
        let variables = interpreter.variables
        func value(_ name: String) -> TextageScriptValue { variables[name] ?? .null }

        let measureCount = Int(value("measure").number ?? 0.0)
        guard (1...2000).contains(measureCount) else { throw TextageScriptError.noNotes }
        let defaultLength = value("LNDEF").number ?? IIDXNoteChart.ticksPerMeasure
        let firstNumber = Int(value("gap").number ?? 0.0)
        let sides = playType == .double ? [("sp", "c1"), ("dp", "c2")] : [("sp", "c1")]

        var measures: [IIDXNoteChart.Measure] = []
        var taps: [LaneTick] = []
        var holds: [Hold] = []
        var tempos: [(tick: Double, bpm: Double)] = []
        var start = 0.0
        for index in 0...measureCount {
            let declaredLength = value("ln")[index].number ?? defaultLength
            let length = declaredLength > 0.0 ? declaredLength : defaultLength
            measures.append(.init(number: index + firstNumber, tick: start, length: length))
            for change in value("tc")[index].array {
                guard let text = change.string, let bpm = Double(text.prefix(3).trimmingCharacters(in: .whitespaces)),
                      bpm > 0.0 else { continue }
                tempos.append((start + (Double(text.dropFirst(3)) ?? 0.0) * ticksPerPixel, bpm))
            }
            for (side, names) in sides.enumerated() {
                let laneOffset = side * 8
                for tap in try notes(in: value(names.0)[index].string ?? "", length: length) {
                    taps.append(LaneTick(lane: tap.lane + laneOffset, tick: start + tap.tick))
                }
                for hold in value(names.1)[index].array {
                    holds += Self.holds(hold, measureStart: start, laneOffset: laneOffset)
                }
            }
            start += length
        }

        let noteCount = taps.count + holds.reduce(0) { $0 + ($1.isStart ? 1 : 0) + ($1.isEnd ? 1 : 0) }
        guard noteCount > 0 else { throw TextageScriptError.noNotes }

        let origin = origin(measures: measures, taps: taps, holds: holds)
        let segments = tempoSegments(tempos, declaredBPM: value("bpm").string ?? "", origin: origin)
        let timing = IIDXNoteChart(playType: playType, notes: [], tempos: segments, measures: [],
                                   noteCount: 0, declaredNoteCount: 0)
        func note(lane: Int, tick: Double, endTick: Double?) -> IIDXNoteChart.Note {
            let end = endTick.map { $0 - origin }
            return .init(lane: lane, tick: tick - origin, endTick: end,
                         time: timing.time(atTick: tick - origin), endTime: end.map(timing.time(atTick:)))
        }
        let notes = taps.map { note(lane: $0.lane, tick: $0.tick, endTick: nil) }
            + joinedHolds(holds).map { note(lane: $0.lane, tick: $0.start, endTick: $0.end) }
        return IIDXNoteChart(
            playType: playType,
            notes: notes.sorted { ($0.tick, $0.lane) < ($1.tick, $1.lane) },
            tempos: segments,
            measures: measures.filter { $0.tick >= origin }
                .map { .init(number: $0.number, tick: $0.tick - origin, length: $0.length) },
            noteCount: noteCount,
            declaredNoteCount: Int(value("notes").number ?? 0.0)
        )
    }

    private static func script(in html: String) throws -> String {
        guard let body = html.range(of: "<body", options: .caseInsensitive),
              let open = html.range(of: "<!--", range: body.upperBound..<html.endIndex) else {
            throw TextageScriptError.missingScript
        }
        let rest = html[open.upperBound...]
        let end = rest.range(of: "//-->") ?? rest.range(of: "</script>", options: .caseInsensitive)
        return String(rest[..<(end?.lowerBound ?? rest.endIndex)])
    }

    private static func variables(level: IIDXLevel, playType: IIDXPlayType) -> [String: TextageScriptValue] {
        var flags: [String: Double] = ["key": playType == .double ? 14 : 7, "k": playType == .double ? 0 : 1,
                                       "gap": 1, "hs": 1, "lnln": 4, "LNDEF": IIDXNoteChart.ticksPerMeasure]
        switch level {
        case .beginner: flags.merge(["l": 1, "hps": 1, "g": 1, "pty": 1]) { $1 }
        case .normal: flags.merge(["l": 1, "hps": 1]) { $1 }
        case .hyper: flags["hps"] = 1
        case .another: flags["a"] = 1
        case .leggendaria: flags.merge(["a": 1, "kuro": 1]) { $1 }
        default: break
        }
        return flags.mapValues { .number($0) }
    }

    // MARK: Timing

    private static func origin(measures: [IIDXNoteChart.Measure], taps: [LaneTick], holds: [Hold]) -> Double {
        guard measures.count > 1, measures[0].number == 0 else { return 0.0 }
        let second = measures[1].tick
        let hasEarlyNotes = taps.contains { $0.tick < second } || holds.contains { $0.start < second }
        return hasEarlyNotes ? 0.0 : second
    }

    private static func tempoSegments(_ changes: [(tick: Double, bpm: Double)], declaredBPM: String,
                                      origin: Double) -> [IIDXNoteChart.Tempo] {
        let ordered = changes.sorted { $0.tick < $1.tick }
        let initial = ordered.last { $0.tick <= origin }?.bpm
            ?? Double(declaredBPM.trimmingCharacters(in: .whitespaces))
            ?? ordered.first?.bpm ?? 120.0
        var segments = [IIDXNoteChart.Tempo(tick: 0.0, time: 0.0, bpm: initial > 0.0 ? initial : 120.0)]
        for change in ordered where change.tick > origin {
            let previous = segments[segments.count - 1]
            let tick = change.tick - origin
            let time = previous.time + (tick - previous.tick) * 60.0 / (IIDXNoteChart.ticksPerBeat * previous.bpm)
            segments.append(.init(tick: tick, time: time, bpm: change.bpm))
        }
        return segments
    }

    // MARK: Holds

    private static func holds(_ entry: TextageScriptValue, measureStart: Double, laneOffset: Int) -> [Hold] {
        guard let code = entry[0].number.map({ Int($0) }), let pixel = entry[1].number, code >= 0 else { return [] }
        let length = entry[2].number ?? defaultHoldPixels
        let flags = Int(entry[3].number ?? 3.0)
        let start = measureStart + pixel * ticksPerPixel
        let lanes = code < 10 ? [code] : [code % 10, code / 10]
        return lanes.filter { $0 < 8 }.map { lane in
            Hold(lane: lane + laneOffset, start: start, end: start + length * ticksPerPixel,
                 isStart: flags & 1 != 0, isEnd: flags & 2 != 0)
        }
    }

    private static func joinedHolds(_ holds: [Hold]) -> [(lane: Int, start: Double, end: Double)] {
        var open: [Int: (start: Double, end: Double)] = [:]
        var joined: [(lane: Int, start: Double, end: Double)] = []
        for hold in holds.sorted(by: { ($0.start, $0.lane) < ($1.start, $1.lane) }) {
            let start = hold.isStart ? hold.start : open[hold.lane]?.start ?? hold.start
            if hold.isEnd {
                open[hold.lane] = nil
                joined.append((hold.lane, start, hold.end))
            } else {
                open[hold.lane] = (start, hold.end)
            }
        }
        joined += open.map { ($0.key, $0.value.start, $0.value.end) }
        return joined
    }

    // MARK: Taps

    private static func notes(in text: String, length: Double) throws -> [LaneTick] {
        guard let first = text.first else { return [] }
        return first == "#" ? try compressedNotes(Array(text.dropFirst()), length: length)
            : try hexNotes(Array(text), length: length)
    }

    private static func hexNotes(_ text: [Character], length: Double) throws -> [LaneTick] {
        func hex(_ range: Range<Int>) throws -> Int {
            guard range.upperBound <= text.count, let value = Int(String(text[range]), radix: 16) else {
                throw TextageScriptError.syntax(String(text))
            }
            return value
        }
        var index = 0
        var divisions = Double(text.count)
        if text[0] == "x" {
            divisions = Double(try hex(1..<4))
            index = 4
        }
        guard divisions > 0.0 else { throw TextageScriptError.syntax(String(text)) }
        var division = 0.0
        var notes: [LaneTick] = []
        while index < text.count {
            while index < text.count, text[index] == "@" {
                division += Double(try hex((index + 1)..<(index + 3))) * 2.0
                index += 3
            }
            guard index < text.count else { break }
            let keys = try hex(index..<(index + 2))
            for lane in 0..<8 where keys >> lane & 1 == 1 {
                notes.append(LaneTick(lane: lane, tick: length * division / divisions))
            }
            index += 2
            division += 2.0
        }
        return notes
    }

    private static func compressedNotes(_ text: [Character], length: Double) throws -> [LaneTick] {
        let malformed = TextageScriptError.syntax(String(text))
        func sixBits(_ index: Int) throws -> Int {
            guard index < text.count, let byte = text[index].asciiValue, let value = base64Values[byte] else {
                throw malformed
            }
            return value
        }
        func tick(_ index: Int) throws -> Double {
            Double(try sixBits(index) * 64 + sixBits(index + 1))
        }
        let limit = Int(length.rounded(.up))
        var notes: [LaneTick] = []
        var isScratch = false
        var index = 0
        while index < text.count {
            let code = text[index]
            index += 1
            if code == "-" {
                isScratch = true
            } else if code == "_" {
                guard index < text.count else {
                    notes.append(LaneTick(lane: 0, tick: 0.0))
                    break
                }
                while index + 1 < text.count {
                    notes.append(LaneTick(lane: 0, tick: try tick(index)))
                    index += 2
                }
                break
            } else if let step = repeatedSteps[code] {
                var lane = 0
                if !isScratch {
                    guard index < text.count, let digit = text[index].wholeNumberValue, digit < 8 else { throw malformed }
                    lane = digit
                    index += 1
                }
                guard isScratch || lane > 0 else { continue }
                for position in stride(from: step.offset, to: limit, by: step.stride) {
                    notes.append(LaneTick(lane: lane, tick: Double(position)))
                }
            } else if let step = packedSteps[code] {
                let symbols = Int(((isScratch ? 1.0 : 3.0) * length / 6.0 / Double(step.stride)).rounded(.up))
                var lanes: [Int] = []
                for position in index..<min(index + symbols, text.count) {
                    let value = try sixBits(position)
                    lanes += isScratch ? (0..<6).reversed().map { value >> $0 & 1 } : [value >> 3, value & 7]
                }
                index += symbols
                for (lane, position) in zip(lanes, stride(from: step.offset, to: limit, by: step.stride))
                where lane != 0 {
                    notes.append(LaneTick(lane: isScratch ? 0 : lane, tick: Double(position)))
                }
            } else if let lane = code.wholeNumberValue, (1...7).contains(lane) {
                notes.append(LaneTick(lane: lane, tick: try tick(index)))
                index += 2
            } else if code == "8" || code == "9" {
                let keys = try sixBits(index)
                let position = try tick(index + 1)
                if code == "9" { notes.append(LaneTick(lane: 1, tick: position)) }
                for bit in 0..<6 where keys >> bit & 1 == 1 {
                    notes.append(LaneTick(lane: bit + 2, tick: position))
                }
                index += 3
            } else {
                throw malformed
            }
        }
        return notes
    }
}
