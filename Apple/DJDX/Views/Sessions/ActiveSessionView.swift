import AVFoundation
import PhotosUI
import SwiftUI

struct ActiveSessionView: View {
    var store: IIDXSessionStore

    @State private var isPresentingCamera: Bool = false
    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var isShowingCameraDeniedAlert: Bool = false
    @State private var isShowingCameraUnavailableAlert: Bool = false
    @State private var photoAlert: PhotoExportAlert?
    @State private var isConfirmingExport: Bool = false
    @State private var isConfirmingEnd: Bool = false
    @State private var fileExport: SessionFileExportRequest?
    @ObservedObject private var workoutBridge = IIDXSessionWorkoutBridge.shared

    var body: some View {
        NavigationStack {
            VStack(spacing: 0.0) {
                header
                watchRecordingStatus
                Divider()
                playList
                    .safeAreaInset(edge: .bottom) {
                        captureBar
                    }
            }
            .background {
                AppBackgroundGradient()
            }
            .navigationTitle("Sessions.Active.Title")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if !store.plays.isEmpty {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("Sessions.Export.All", systemImage: "square.and.arrow.up.on.square") {
                            isConfirmingExport = true
                        }
                        .confirmationDialog(
                            "Sessions.Export.All.Confirm",
                            isPresented: $isConfirmingExport,
                            titleVisibility: .visible
                        ) {
                            Button("Sessions.Photos.Save") {
                                exportAllToPhotos()
                            }
                            Button("Sessions.Files.Save") {
                                exportAllToFiles()
                            }
                            Button("Shared.Cancel", role: .cancel) {}
                        }
                    }
                }
                if workoutBridge.isSessionActive {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            workoutBridge.setWorkoutPaused(!workoutBridge.isPaused)
                        } label: {
                            Image(systemName: workoutBridge.isPaused ? "play.fill" : "pause.fill")
                        }
                        .accessibilityLabel(workoutBridge.isPaused ? "Sessions.Resume" : "Sessions.Pause")
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(role: .close) {
                        isConfirmingEnd = true
                    }
                    .accessibilityLabel("Sessions.End")
                }
            }
        }
        .interactiveDismissDisabled()
        .fullScreenCover(isPresented: $isPresentingCamera) {
            SessionCameraView(game: store.activeSession?.game ?? .iidxArcade) { data in
                store.capture(data, source: .camera)
                isPresentingCamera = false
            } onCancel: {
                isPresentingCamera = false
            } onUnavailable: {
                isPresentingCamera = false
                isShowingCameraUnavailableAlert = true
            }
        }
        .onChange(of: pickerItems) { _, items in
            guard !items.isEmpty else { return }
            importPicked(items)
        }
        .onReceive(NotificationCenter.default.publisher(for: .capturedPlayDidChange)
            .receive(on: RunLoop.main)) { _ in
            store.refreshPlays()
        }
        .onAppear {
            let game = store.activeSession?.game
            Task.detached(priority: .userInitiated) {
                switch game {
                case .soundVoltex: await SDVXSessionCaptureProcessor.shared.prewarm()
                case .some: await IIDXSessionCaptureProcessor.shared.prewarm()
                case nil: break
                }
            }
            consumePendingCaptureRequest()
        }
        .onChange(of: store.pendingCaptureRequest) { _, _ in
            consumePendingCaptureRequest()
        }
        .alert("Sessions.Camera.Denied.Title", isPresented: $isShowingCameraDeniedAlert) {
            Button("Shared.OK", role: .cancel) {}
        } message: {
            Text("Sessions.Camera.Denied.Message")
        }
        .alert("Sessions.Camera.Unavailable.Title", isPresented: $isShowingCameraUnavailableAlert) {
            Button("Shared.OK", role: .cancel) {}
        } message: {
            Text("Sessions.Camera.Unavailable.Message")
        }
        .alert("Sessions.End.Confirm", isPresented: $isConfirmingEnd) {
            Button("Sessions.End", role: .destructive) {
                store.endSession()
            }
            Button("Sessions.Minimize") {
                store.isActiveSessionMinimized = true
            }
            Button("Shared.Cancel", role: .cancel) {}
        } message: {
            Text("Sessions.End.Confirm.Message")
        }
        .sheet(item: $fileExport) { request in
            SessionDocumentExporter(urls: request.urls) {
                fileExport = nil
            }
            .ignoresSafeArea()
        }
        .alert(item: $photoAlert) { alert in
            switch alert {
            case .saved:
                return Alert(title: Text("Sessions.Photos.Saved"), dismissButton: .default(Text("Shared.OK")))
            case .failed:
                return Alert(title: Text("Sessions.Photos.Failed"), dismissButton: .default(Text("Shared.OK")))
            case .importFailed:
                return Alert(
                    title: Text("Sessions.Photos.ImportFailed.Title"),
                    message: Text("Sessions.Photos.ImportFailed.Message"),
                    dismissButton: .default(Text("Shared.OK"))
                )
            case .denied:
                return Alert(
                    title: Text("Sessions.Photos.Denied.Title"),
                    message: Text("Sessions.Photos.Denied.Message"),
                    dismissButton: .default(Text("Shared.OK"))
                )
            }
        }
    }

    private func exportAllToPhotos() {
        let filenames = store.plays.map(\.rawImageFilename)
        Task {
            let images: [UIImage] = await Task.detached {
                filenames.compactMap { IIDXSessionImageStore.shared.image(for: $0) }
            }.value
            switch await SessionPhotoExporter.save(images) {
            case .saved: photoAlert = .saved
            case .denied: photoAlert = .denied
            case .failed: photoAlert = .failed
            }
        }
    }

    private func exportAllToFiles() {
        let filenames = store.plays.map(\.rawImageFilename)
        let date = store.activeSession?.startDate ?? .now
        let urls = SessionFileExporter.exportURLs(for: filenames, date: date)
        guard !urls.isEmpty else {
            photoAlert = .failed
            return
        }
        fileExport = SessionFileExportRequest(urls: urls)
    }

    @ViewBuilder
    private var header: some View {
        if let session = store.activeSession {
            TimelineView(.periodic(from: .now, by: 1.0)) { context in
                HStack(spacing: DesignMetrics.gap) {
                    metricCard(title: "TIME") {
                        Text(verbatim: "0:00:00")
                            .hidden()
                            .overlay(alignment: .leading) {
                                Text(verbatim: elapsedString(for: session, now: context.date))
                            }
                    }
                    .fixedSize(horizontal: true, vertical: false)
                    if workoutBridge.isWorkoutActive {
                        metricCard(title: "HEARTRATE", railColor: .red) {
                            HStack(spacing: 4.0) {
                                Image(systemName: "heart.fill")
                                    .font(.subheadline)
                                    .foregroundStyle(.red)
                                    .heartbeat(isActive: workoutBridge.heartRate > 0)
                                Text(verbatim: workoutBridge.heartRate > 0 ? "\(workoutBridge.heartRate)" : "--")
                            }
                        }
                    }
                    metricCard(title: "PLAY COUNT") {
                        Text(verbatim: "\(store.plays.count)")
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal)
                .padding(.vertical, DesignMetrics.topPadding)
            }
        }
    }

    private func metricCard(title: String, railColor: Color? = nil,
                            @ViewBuilder value: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 2.0) {
            Text(verbatim: title)
                .cardLabel()
                .foregroundStyle(.secondary)
            value()
                .font(.scoreline(size: 24.0))
                .fontWidth(.standard)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(.horizontal, DesignMetrics.cardPadding)
        .padding(.vertical, 6.0)
        .cardBackground()
        .environment(\.cardRailColor, railColor)
    }

    @ViewBuilder
    private var watchRecordingStatus: some View {
        if let issueKey = workoutBridge.recordingIssueKey {
            HStack {
                Label(LocalizedStringKey(issueKey), systemImage: "applewatch.slash")
                    .font(.caption)
                Spacer()
                Button("Sessions.Watch.Retry") { workoutBridge.retryWatchWorkout() }
            }
            .padding([.horizontal, .bottom])
            .padding(.top, 6.0)
        } else if workoutBridge.isStartingWatch {
            HStack {
                ProgressView()
                Text("Sessions.Watch.Starting").font(.caption)
            }
            .padding(.bottom)
            .padding(.top, 6.0)
        }
    }

    @ViewBuilder
    private var playList: some View {
        if store.plays.isEmpty {
            ContentUnavailableView(
                "Sessions.Empty.Title",
                systemImage: "camera.viewfinder",
                description: Text("Sessions.Empty.Message")
            )
            .frame(maxHeight: .infinity)
        } else {
            ScrollView {
                LazyVStack(spacing: 0.0) {
                    ForEach(store.plays.reversed()) { play in
                        NavigationLink {
                            switch play {
                            case .iidx(let play): CapturedPlayDetailView(store: store, play: play)
                            case .sdvx(let play): SDVXCapturedPlayDetailView(store: store, play: play)
                            }
                        } label: {
                            CapturedPlayRow(play: play)
                                .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button("Shared.Delete", systemImage: "trash", role: .destructive) {
                                store.deletePlay(play)
                            }
                        }
                        Divider()
                    }
                }
            }
            .scrollContentBackground(.hidden)
        }
    }

    private var captureBar: some View {
        HStack(spacing: 12.0) {
            captureButton
            importButton
        }
        .padding()
    }

    @ViewBuilder
    private var captureButton: some View {
        let button = Button {
            requestCameraThenPresent()
        } label: {
            Label("Sessions.Capture", systemImage: "camera.fill")
                .frame(maxWidth: .infinity)
        }
        button.buttonStyle(.glassProminent).controlSize(.large)
    }

    @ViewBuilder
    private var importButton: some View {
        let picker = PhotosPicker(selection: $pickerItems, maxSelectionCount: 1, matching: .images) {
            Label("Sessions.Import", systemImage: "photo.on.rectangle")
                .frame(maxWidth: .infinity)
        }
        picker.buttonStyle(.glass).controlSize(.large)
    }

    private func consumePendingCaptureRequest() {
        guard store.pendingCaptureRequest else { return }
        store.pendingCaptureRequest = false
        requestCameraThenPresent()
    }

    private func requestCameraThenPresent() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            isPresentingCamera = true
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { granted in
                Task { @MainActor in
                    if granted { isPresentingCamera = true } else { isShowingCameraDeniedAlert = true }
                }
            }
        default:
            isShowingCameraDeniedAlert = true
        }
    }

    private func importPicked(_ items: [PhotosPickerItem]) {
        Task {
            var didFail = false
            for item in items {
                if let data = try? await item.loadTransferable(type: Data.self) {
                    store.capture(data, source: .picker)
                } else {
                    didFail = true
                }
            }
            pickerItems = []
            if didFail { photoAlert = .importFailed }
        }
    }

    private enum PhotoExportAlert: Int, Identifiable {
        case saved, denied, failed, importFailed
        var id: Int { rawValue }
    }

    private func elapsedString(for session: IIDXPlaySession, now: Date) -> String {
        let elapsed: TimeInterval
        if workoutBridge.isPaused {
            elapsed = workoutBridge.pausedElapsed ?? 0
        } else {
            let anchor = workoutBridge.runningStart ?? session.startDate
            elapsed = now.timeIntervalSince(anchor)
        }
        let interval = Int(max(0, elapsed))
        let hours = interval / 3600
        let minutes = (interval % 3600) / 60
        let seconds = interval % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, seconds)
        }
        return String(format: "%02d:%02d", minutes, seconds)
    }
}
