import AVFoundation
import SwiftUI

struct IIDXNoteChartView: View {

    enum Mode: String {
        case player
        case sheet
    }

    private struct ClickState: Equatable {
        let revision: Int
        let isEnabled: Bool
        let separatesScratches: Bool
    }

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.scenePhase) private var scenePhase

    let request: IIDXNoteChartRequest

    @AppStorage("NoteChart.PlaySide") private var playSide: IIDXPlaySide = .side1P
    @AppStorage("NoteChart.Mode") private var mode: Mode = .player
    @AppStorage("NoteChart.HiSpeed") private var hiSpeed: Double = 3.0
    @AppStorage("NoteChart.SheetSpacing") private var sheetSpacing: Double = 1.0
    @AppStorage("NoteChart.NoteThickness") private var noteThickness: IIDXNoteChartNoteThickness = .regular
    @AppStorage("NoteChart.LaneCover") private var laneCover: Double = 0.0
    @AppStorage("NoteChart.Click") private var isClickEnabled: Bool = false
    @AppStorage("NoteChart.ClickScratch") private var isScratchClickSeparate: Bool = true
    @AppStorage(wrappedValue: IIDXVersion.zinrai, "Global.IIDX.Version") private var iidxVersion: IIDXVersion
    @State private var sourceChart: IIDXNoteChart?
    @State private var chart: IIDXNoteChart?
    @State private var keyOrder: [Int]?
    @State private var playback = IIDXNoteChartPlayback(duration: 0.0)
    @State private var clicker = IIDXNoteChartClicker()
    @State private var arrangement: IIDXNoteChartArrangement = .regular
    @State private var loadError: LocalizedStringKey?
    @State private var isLoading: Bool = false
    @State private var isPresentingSettings: Bool = false

    var body: some View {
        Group {
            if let chart {
                VStack(spacing: 0.0) {
                    switch mode {
                    case .player:
                        IIDXNoteChartPlayerView(chart: chart, playback: playback, keyOrder: keyOrder, playSide: playSide,
                                                noteThickness: noteThickness, hiSpeed: hiSpeed, laneCover: laneCover)
                    case .sheet:
                        IIDXNoteChartSheetView(chart: chart, playback: playback, playSide: playSide,
                                               noteThickness: noteThickness, spacing: sheetSpacing) {
                            mode = .player
                        }
                        Text("NoteChart.Sheet.Hint")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                            .padding(.horizontal, 16.0)
                            .padding(.bottom, 8.0)
                    }
                }
                .padding(.top, 8.0)
            } else if let loadError {
                ContentUnavailableView {
                    Label("NoteChart.Error.Title", systemImage: "music.note.list")
                } description: {
                    Text(loadError)
                } actions: {
                    Button("NoteChart.Error.Retry") {
                        Task { await load(isRefreshing: true) }
                    }
                    .disabled(isLoading)
                }
            } else {
                ProgressView("Shared.Loading")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .navigationTitle("NoteChart.Title")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) { badges }
                .sharedBackgroundVisibility(.hidden)
            ToolbarItem(placement: .principal) { title }
            ToolbarItem(placement: .topBarTrailing) { modeButton }
            if loadError == nil { bottomToolbar }
        }
        .task { await load(isRefreshing: false) }
        .onChange(of: mode) { _, newValue in
            if newValue == .sheet { playback.pause() }
        }
        .onChange(of: arrangement) {
            arrange()
        }
        .onChange(of: playback.isPlaying) { _, isPlaying in
            UIApplication.shared.isIdleTimerDisabled = isPlaying
        }
        .onChange(of: ClickState(revision: playback.revision, isEnabled: isClickEnabled,
                                 separatesScratches: isScratchClickSeparate)) {
            updateClicks()
        }
        .onChange(of: scenePhase) { _, newValue in
            if newValue == .background { playback.pause() }
        }
        .onReceive(NotificationCenter.default.publisher(for: .AVAudioEngineConfigurationChange)
            .receive(on: DispatchQueue.main)) { notification in
            if clicker.isUsing(notification.object) { updateClicks() }
        }
        .onDisappear {
            playback.pause()
            clicker.shutDown()
            UIApplication.shared.isIdleTimerDisabled = false
        }
    }

    // MARK: Header

    private var title: some View {
        VStack(spacing: 0.0) {
            caption(request.genre)
            Text(verbatim: request.songTitle)
                .font(.subheadline)
                .fontWeight(.heavy)
                .fontWidth(.compressed)
                .foregroundStyle(iidxVersion.rowTitleTextColor(for: request.songVersion, level: request.level,
                                                               colorScheme: colorScheme))
                .strokeText(color: iidxVersion.rowTitleStrokeColor(for: request.songVersion, level: request.level,
                                                                   colorScheme: colorScheme),
                            width: colorScheme == .light ? 0.5 : 0.35)
            caption(request.artist)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func caption(_ text: String) -> some View {
        if !text.isEmpty {
            Text(verbatim: text)
                .font(.caption2)
                .fontWeight(.heavy)
                .foregroundStyle(.white)
                .strokeText(color: .black.opacity(0.7), width: 0.35)
        }
    }

    private var modeButton: some View {
        Button {
            mode = mode == .player ? .sheet : .player
        } label: {
            Label(mode == .player ? "NoteChart.Mode.Sheet" : "NoteChart.Mode.Player",
                  image: mode == .player ? .notechartSheet : .notechartPlayer)
                .contentTransition(.symbolEffect(.replace))
        }
        .disabled(chart == nil)
    }

    private var badges: some View {
        VStack(alignment: .leading, spacing: 3.0) {
            LevelBadge(name: String(request.level.chartName.prefix(1)), level: String(request.difficulty),
                       tint: request.level.chartColor, layout: .compact)
                .accessibilityLabel(Text(verbatim: "\(request.level.chartName) \(request.difficulty)"))
            IIDXPlayTypeBadge(playType: request.playType, size: 8.0)
        }
        .fixedSize()
    }

    // MARK: Toolbar

    @ToolbarContentBuilder
    private var bottomToolbar: some ToolbarContent {
        switch mode {
        case .player:
            ToolbarItem(placement: .bottomBar) {
                Button {
                    playback.togglePlayback()
                } label: {
                    Label(playback.isPlaying ? "NoteChart.Pause" : "NoteChart.Play",
                          systemImage: playback.isPlaying ? "pause.fill" : "play.fill")
                }
                .disabled(chart == nil)
            }
        case .sheet:
            ToolbarItem(placement: .bottomBar) {
                Image(systemName: "slider.horizontal.3")
                    .hidden()
                    .accessibilityHidden(true)
            }
            .sharedBackgroundVisibility(.hidden)
        }
        ToolbarSpacer(.flexible, placement: .bottomBar)
        ToolbarItem(placement: .bottomBar) {
            switch mode {
            case .player: IIDXNoteChartStepper(title: "NoteChart.HiSpeed", value: $hiSpeed, range: 0.5...10.0, step: 0.25)
            case .sheet: IIDXNoteChartStepper(title: "NoteChart.SheetSpacing", value: $sheetSpacing,
                                               range: 0.5...10.0, step: 0.5)
            }
        }
        ToolbarSpacer(.flexible, placement: .bottomBar)
        ToolbarItem(placement: .bottomBar) {
            Button("NoteChart.Options", systemImage: "slider.horizontal.3") {
                isPresentingSettings = true
            }
            .popover(isPresented: $isPresentingSettings) {
                IIDXNoteChartSettings(mode: mode, playType: request.playType, playback: playback,
                                      playSide: $playSide, arrangement: $arrangement,
                                      noteThickness: $noteThickness, laneCover: $laneCover,
                                      isClickEnabled: $isClickEnabled,
                                      isScratchClickSeparate: $isScratchClickSeparate) {
                    arrange()
                }
                .presentationCompactAdaptation(.popover)
            }
        }
    }

    private func arrange() {
        guard let sourceChart else { return }
        (chart, keyOrder) = arrangement.arranged(sourceChart)
    }

    private func updateClicks() {
        guard let chart, isClickEnabled, playback.isPlaying else {
            clicker.halt()
            return
        }
        clicker.start(chart: chart, playback: playback, separatesScratches: isScratchClickSeparate)
    }

    // MARK: Loading

    private func load(isRefreshing: Bool) async {
        guard chart == nil, !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            let loaded = try await isRefreshing
                ? TextageScoreStore.shared.refreshedChart(for: request)
                : TextageScoreStore.shared.chart(for: request)
            playback = IIDXNoteChartPlayback(duration: loaded.duration)
            loadError = nil
            sourceChart = loaded
            arrange()
        } catch is CancellationError {
            return
        } catch is TextageScriptError {
            loadError = "NoteChart.Error.NoData"
        } catch TextageScoreStore.StoreError.notFound {
            loadError = "NoteChart.Error.NoData"
        } catch {
            guard !Task.isCancelled else { return }
            loadError = "NoteChart.Error.Network"
        }
    }
}
