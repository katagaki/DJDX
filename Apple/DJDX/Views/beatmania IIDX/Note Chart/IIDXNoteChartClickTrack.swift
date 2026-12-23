import Foundation

struct IIDXNoteChartClickTrack {

    private struct Event {
        let frame: Int
        let isScratch: Bool
    }

    private let events: [Event]
    private let keySound: [Float]
    private let scratchSound: [Float]
    private let tailLength: Int

    init(chart: IIDXNoteChart, startTime: Double, anchorTime: Double, rate: Double,
         separatesScratches: Bool, sampleRate: Double) {
        var events: [Event] = []
        for note in chart.notes.sorted(by: { $0.time < $1.time }) where note.time >= startTime {
            let frame = max(Int(((note.time - anchorTime) / rate * sampleRate).rounded()), 0)
            let isScratch = separatesScratches && IIDXNoteChart.isScratch(lane: note.lane)
            let isDuplicate = events.reversed().prefix { $0.frame == frame }.contains { $0.isScratch == isScratch }
            if !isDuplicate { events.append(Event(frame: frame, isScratch: isScratch)) }
        }
        self.events = events
        keySound = Self.keySound(sampleRate: sampleRate)
        scratchSound = Self.scratchSound(sampleRate: sampleRate)
        tailLength = max(keySound.count, scratchSound.count)
    }

    func render(frames: Range<Int>) -> [Float] {
        var output = [Float](repeating: 0.0, count: frames.count)
        var index = firstEvent(atOrAfter: frames.lowerBound - tailLength)
        while index < events.count, events[index].frame < frames.upperBound {
            let event = events[index]
            let sound = event.isScratch ? scratchSound : keySound
            let start = max(event.frame, frames.lowerBound)
            let end = min(event.frame + sound.count, frames.upperBound)
            if start < end {
                for frame in start..<end { output[frame - frames.lowerBound] += sound[frame - event.frame] }
            }
            index += 1
        }
        return output.map { min(max($0, -1.0), 1.0) }
    }

    private func firstEvent(atOrAfter frame: Int) -> Int {
        var low = 0
        var high = events.count
        while low < high {
            let middle = (low + high) / 2
            if events[middle].frame < frame { low = middle + 1 } else { high = middle }
        }
        return low
    }

    // MARK: Sounds

    private static func keySound(sampleRate: Double) -> [Float] {
        (0..<Int(sampleRate * 0.03)).map { frame in
            let time = Double(frame) / sampleRate
            let tone = sin(2.0 * .pi * 1_900.0 * time) + 0.4 * sin(2.0 * .pi * 3_800.0 * time)
            return Float(0.4 * tone * min(time / 0.0005, 1.0) * exp(-time / 0.006))
        }
    }

    private static func scratchSound(sampleRate: Double) -> [Float] {
        var seed: UInt32 = 0x2D5A
        var smoothed = 0.0
        return (0..<Int(sampleRate * 0.07)).map { frame in
            seed = seed &* 1_664_525 &+ 1_013_904_223
            let noise = Double(seed >> 16) / 32_768.0 - 1.0
            smoothed += (noise - smoothed) * 0.35
            let time = Double(frame) / sampleRate
            let tone = 0.5 * sin(2.0 * .pi * (700.0 - 4_000.0 * time) * time)
            return Float(0.6 * (smoothed + tone) * min(time / 0.002, 1.0) * exp(-time / 0.018))
        }
    }
}
