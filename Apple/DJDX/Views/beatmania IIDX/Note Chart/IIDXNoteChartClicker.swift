import AVFoundation

@MainActor
final class IIDXNoteChartClicker {

    private static let sampleRate = 44_100.0
    private static let chunkLength = 11_025
    private static let queuedLength = 44_100
    private static let startDelay = 0.06

    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1)!
    private var feedTask: Task<Void, Never>?
    private var isSessionActive = false

    func start(chart: IIDXNoteChart, playback: IIDXNoteChartPlayback, separatesScratches: Bool) {
        halt()
        guard playback.isPlaying, activate() else { return }
        let now = Date.now
        let startDate = now.addingTimeInterval(Self.startDelay)
        let hostTime = mach_absolute_time() + AVAudioTime.hostTime(forSeconds: Self.startDelay)
        let latency = AVAudioSession.sharedInstance().outputLatency
        let track = IIDXNoteChartClickTrack(
            chart: chart, startTime: playback.time(at: now) - Self.startDelay * playback.rate,
            anchorTime: playback.time(at: startDate) + latency * playback.rate,
            rate: playback.rate, separatesScratches: separatesScratches, sampleRate: Self.sampleRate
        )
        var scheduledFrames = 0
        func feed() {
            let playedFrames = Int(max(Date.now.timeIntervalSince(startDate), 0.0) * Self.sampleRate)
            while scheduledFrames < playedFrames + Self.queuedLength {
                schedule(track.render(frames: scheduledFrames..<(scheduledFrames + Self.chunkLength)))
                scheduledFrames += Self.chunkLength
            }
        }
        feed()
        player.play(at: AVAudioTime(hostTime: hostTime))
        feedTask = Task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(200))
                guard !Task.isCancelled else { return }
                feed()
            }
        }
    }

    func halt() {
        feedTask?.cancel()
        feedTask = nil
        if isSessionActive { player.stop() }
    }

    func shutDown() {
        halt()
        guard isSessionActive else { return }
        engine.stop()
        isSessionActive = false
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    func isUsing(_ object: Any?) -> Bool { object as? AVAudioEngine === engine }

    private func activate() -> Bool {
        if isSessionActive, engine.isRunning { return true }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, options: .mixWithOthers)
            try session.setActive(true)
            if player.engine == nil {
                engine.attach(player)
                engine.connect(player, to: engine.mainMixerNode, format: format)
            }
            isSessionActive = true
            try engine.start()
            return true
        } catch {
            debugPrint("Note clicks unavailable: \(error.localizedDescription)")
            return false
        }
    }

    private func schedule(_ samples: [Float]) {
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count)),
              let channel = buffer.floatChannelData?[0] else { return }
        buffer.frameLength = AVAudioFrameCount(samples.count)
        for (index, sample) in samples.enumerated() { channel[index] = sample }
        player.scheduleBuffer(buffer, completionHandler: nil)
    }
}
