import Foundation
import Observation

@MainActor
@Observable
final class IIDXNoteChartPlayback {

    let duration: Double
    private(set) var isPlaying: Bool = false
    private(set) var rate: Double = 1.0
    private(set) var revision: Int = 0
    private var anchorTime: Double = 0.0
    private var anchorDate: Date = .distantPast
    @ObservationIgnored private var finishTask: Task<Void, Never>?

    init(duration: Double) {
        self.duration = duration
    }

    func time(at date: Date) -> Double {
        guard isPlaying else { return anchorTime }
        return min(max(anchorTime + date.timeIntervalSince(anchorDate) * rate, 0.0), duration)
    }

    func togglePlayback() {
        if isPlaying { pause() } else { play() }
    }

    func play() {
        if anchorTime >= duration { anchorTime = 0.0 }
        anchorDate = .now
        isPlaying = true
        revision += 1
        scheduleFinish()
    }

    func pause() {
        anchorTime = time(at: .now)
        isPlaying = false
        revision += 1
        finishTask?.cancel()
    }

    func seek(to time: Double) {
        anchorTime = min(max(time, 0.0), duration)
        anchorDate = .now
        revision += 1
        if isPlaying { scheduleFinish() }
    }

    func setRate(_ newRate: Double) {
        anchorTime = time(at: .now)
        anchorDate = .now
        rate = newRate
        revision += 1
        if isPlaying { scheduleFinish() }
    }

    private func scheduleFinish() {
        finishTask?.cancel()
        let remaining = max(duration - anchorTime, 0.0) / rate
        finishTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(remaining))
            guard !Task.isCancelled else { return }
            self?.pause()
        }
    }
}
