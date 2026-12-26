import CoreSpotlight
import StoreKit
import SwiftUI
import TipKit

struct UnifiedView: View {

    @Environment(\.requestReview) var requestReview

    @EnvironmentObject var navigationManager: NavigationManager

    @AppStorage(wrappedValue: Game.iidxArcade, "Global.SelectedGame") var selectedGame: Game
    @AppStorage(wrappedValue: IIDXVersion.zinrai, "Global.IIDX.Version") var iidxVersion: IIDXVersion
    @AppStorage(wrappedValue: SDVXVersion.nabla, "Global.SDVX.Version") var sdvxVersion: SDVXVersion
    @AppStorage(wrappedValue: PolarisChordVersion.polarisChord, "Global.PolarisChord.Version")
    var polarisChordVersion: PolarisChordVersion
    @AppStorage(wrappedValue: DDRVersion.world, "Global.DDR.Version") var ddrVersion: DDRVersion
    @AppStorage(wrappedValue: DDRPlayStyle.single, "Global.DDR.Style") var ddrStyleToShow: DDRPlayStyle
    @AppStorage(wrappedValue: .single, "ScoresView.PlayTypeFilter") var playTypeToShow: IIDXPlayType
    @AppStorage(wrappedValue: true, "More.General.ShowProfileHeader") var showProfileHeader: Bool

    @AppStorage(wrappedValue: false, "Review.IsPrompted", store: .standard) var hasReviewBeenPrompted: Bool
    @AppStorage(wrappedValue: 0, "Review.LaunchCount", store: .standard) var launchCount: Int
    @AppStorage(wrappedValue: false, ICloudBackupManager.restorePromptCompletedKey)
    var hasCompletedRestorePrompt: Bool
    @AppStorage(wrappedValue: "", "Onboarding.LastSeenVersion") var lastSeenOnboardingVersion: String

    @State var isPresentingImport: Bool = false
    @State var isPresentingOnboarding: Bool = false
    @State var isEditingAnalytics: Bool = false
    @State var hasDDRMetadata: Bool = true

    @State var availableBackupDate: Date?
    @State var isPromptingBackupRestore: Bool = false
    @State var isPromptingBackupRestoreInOnboarding: Bool = false
    @State var pendingRestoreAfterOnboarding: Bool = false
    @State var isBackupRestoreCompleted: Bool = false
    @State var isBackupRestoreCanceled: Bool = false
    @State var isBackupRestoreFailed: Bool = false
    @State var backupRestoreResult = ICloudBackupManager.RestoreResult()
    @State var isPruneCompleted: Bool = false
    @State var storageReport = StorageReport()
    @State var tierListShare: TierListShare?

    @State var migrationProgress = ProgressReporter()
    @State var deepLinkRouter = DeepLinkRouter.shared

    @State var analyticsModel = AnalyticsModel()
    @State var sdvxAnalyticsModel = SDVXAnalyticsModel()
    @State var polarisChordAnalyticsModel = PolarisChordAnalyticsModel()
    @State var ddrAnalyticsModel = DDRAnalyticsModel()
    @State var sessionStore = IIDXSessionStore()

    @Namespace var analyticsNamespace
    @Namespace var sdvxAnalyticsNamespace
    @Namespace var polarisChordAnalyticsNamespace
    @Namespace var ddrAnalyticsNamespace
    @Namespace var towerNamespace
    @Namespace var importNamespace

    var body: some View {
        NavigationStack(path: $navigationManager.path) {
            ZStack {
                if selectedGame == .soundVoltex {
                    SDVXScoresView(isEditingAnalytics: $isEditingAnalytics) {
                        sdvxHeader
                    }
                } else if selectedGame == .polarisChord {
                    PolarisChordScoresView(isEditingAnalytics: $isEditingAnalytics) {
                        polarisChordHeader
                    }
                } else if selectedGame == .danceDanceRevolution {
                    DDRScoresView(isEditingAnalytics: $isEditingAnalytics) {
                        ddrHeader
                    }
                } else {
                    IIDXScoresView(isEditingAnalytics: $isEditingAnalytics) {
                        iidxHeader
                    }
                    .id(selectedGame)
                }
            }
            .navigationTitle("ViewTitle.Scores")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .principal) {
                    gameMenu
                }
                ToolbarItemGroup(placement: .topBarLeading) {
                    if selectedGame.supportsSessions && sessionStore.activeSession != nil {
                        Button("Sessions.InProgress", systemImage: "figure.walk") {
                            sessionStore.isActiveSessionMinimized = false
                        }
                    }
                    Button("Shared.Import", systemImage: "arrow.down.circle.dotted") {
                        isPresentingImport = true
                    }
                    .popoverTip(ImportMovedTip(), arrowEdge: .top)
                    .matchedTransitionSource(id: "Import", in: importNamespace)
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button {
                        withAnimation(.smooth.speed(2.0)) { isEditingAnalytics.toggle() }
                    } label: {
                        if isEditingAnalytics {
                            Label("Shared.Done", systemImage: "checkmark")
                        } else {
                            Label("Shared.Edit", systemImage: "pencil")
                        }
                    }
                }
                ToolbarSpacer(.fixed, placement: .topBarTrailing)
                ToolbarItemGroup(placement: .topBarTrailing) {
                    MoreMenu()
                }
            }
            .navigationDestination(for: MorePath.self) { viewPath in
                switch viewPath {
                case .moreExternalDataSources: MoreExternalDataSources()
                }
            }
            .navigationDestination(for: AnalyticsPath.self) { viewPath in
                AnalyticsDestinationView(
                    model: analyticsModel,
                    path: viewPath,
                    analyticsNamespace: analyticsNamespace
                )
            }
            .navigationDestination(for: TowerPath.self) { path in
                TowerDetailContainer(path: path)
                    .navigationTransition(.zoom(
                        sourceID: path == .recent ? "Tower.Recent" : "Tower.Totals",
                        in: towerNamespace
                    ))
            }
            .navigationDestination(for: SDVXAnalyticsPath.self) { path in
                SDVXAnalyticsDestinationView(
                    model: sdvxAnalyticsModel,
                    path: path,
                    namespace: sdvxAnalyticsNamespace
                )
            }
            .navigationDestination(for: PolarisChordAnalyticsPath.self) { path in
                PolarisChordAnalyticsDestinationView(
                    model: polarisChordAnalyticsModel,
                    path: path,
                    namespace: polarisChordAnalyticsNamespace
                )
            }
            .navigationDestination(for: DDRAnalyticsPath.self) { path in
                DDRAnalyticsDestinationView(model: ddrAnalyticsModel, path: path, namespace: ddrAnalyticsNamespace)
            }
            .navigationDestination(for: AnalyticsGoalPath.self) { path in
                switch path {
                case .detail(let id):
                    AnalyticsGoalDetailView(goalID: id)
                        .appBackgroundGradient()
                        .navigationBarTitleDisplayMode(.inline)
                }
            }
        }
        .sheet(isPresented: $isPresentingImport) {
            Group {
                if selectedGame == .soundVoltex {
                    SDVXImportView()
                } else if selectedGame == .polarisChord {
                    PolarisChordImportView()
                } else if selectedGame == .danceDanceRevolution {
                    DDRImportView()
                } else {
                    IIDXImportView()
                }
            }
            .navigationTransition(.zoom(sourceID: "Import", in: importNamespace))
            .presentationDetents([.large])
            .interactiveDismissDisabled()
        }
        .sheet(isPresented: $isPresentingOnboarding) {
            OnboardingView {
                lastSeenOnboardingVersion = OnboardingView.appVersion
                isPresentingOnboarding = false
                if pendingRestoreAfterOnboarding {
                    pendingRestoreAfterOnboarding = false
                    Task { @MainActor in
                        try? await Task.sleep(for: .seconds(0.6))
                        restoreFromBackup()
                    }
                } else {
                    ImportMovedTip.isOnboardingComplete = true
                }
            }
            .alert("Alert.ICloudBackup.Restore.Title", isPresented: $isPromptingBackupRestoreInOnboarding) {
                Button("Alert.ICloudBackup.Restore.Confirm") {
                    pendingRestoreAfterOnboarding = true
                }
                Button("Alert.ICloudBackup.Restore.Decline", role: .cancel) {
                    hasCompletedRestorePrompt = true
                }
            } message: {
                Text("Alert.ICloudBackup.Restore.Subtitle.\(availableBackupDate ?? .now, format: .dateTime)")
            }
        }
        .sheet(item: $tierListShare) { share in
            NavigationStack {
                TierListView(game: selectedGame, playType: playTypeToShow, initialShare: share)
            }
        }
        .progressCover(migrationProgress)
        .onOpenURL { url in
#if DEBUG
            if url.scheme == "djdx", url.host == "max300" {
                Task { await runFakeMigration() }
                return
            }
#endif
            handleDeepLink(url)
        }
        .onChange(of: deepLinkRouter.pendingURL, initial: true) { _, url in
            guard let url else { return }
            deepLinkRouter.pendingURL = nil
            handleDeepLink(url)
        }
        .onContinueUserActivity(CSSearchableItemActionType) { activity in
            guard let identifier = activity.userInfo?[CSSearchableItemActivityIdentifier] as? String,
                  let reference = ChartReference(identifier: identifier) else { return }
            handleDeepLink(reference.deepLinkURL)
        }
        .onReceive(NotificationCenter.default.publisher(for: .dataImported)) { _ in
            Task.detached(priority: .utility) { await SpotlightIndexer.shared.refresh() }
        }
        .onChange(of: selectedGame) { _, _ in
            isEditingAnalytics = false
        }
        .onAppear { sessionStore.bootstrap() }
        .environment(sessionStore)
        .fullScreenCover(isPresented: Binding(
            get: { sessionStore.activeSession != nil && !sessionStore.isActiveSessionMinimized },
            set: { sessionStore.isActiveSessionMinimized = !$0 }
        )) {
            ActiveSessionView(store: sessionStore)
        }
        .onReceive(NotificationCenter.default.publisher(for: .startSessionRequested)
            .receive(on: RunLoop.main)) { notification in
            if sessionStore.activeSession == nil {
                isEditingAnalytics = false
                let session = if let requestedID = notification.object as? String {
                    sessionStore.adoptRemoteSession(id: requestedID)
                } else {
                    sessionStore.startSession()
                }
                selectedGame = session.game
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .endSessionRequested)
            .receive(on: RunLoop.main)) { notification in
            let requestedID = notification.object as? String
            if let active = sessionStore.activeSession,
               requestedID == nil || requestedID == active.id {
                sessionStore.endSession()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .externalDataChanged)
            .receive(on: RunLoop.main)) { _ in
            Task {
                hasDDRMetadata = await DDRMetadataImporter().songMetaCount() > 0
            }
            Task.detached(priority: .utility) { await SpotlightIndexer.shared.refresh() }
        }
        .task {
            hasDDRMetadata = await DDRMetadataImporter().songMetaCount() > 0
            Task.detached(priority: .utility) { await SpotlightIndexer.shared.refresh() }
            try? Tips.configure([
                .displayFrequency(.immediate),
                .datastoreLocation(.applicationDefault)
            ])
            launchCount += 1
            if OnboardingView.shouldShow(
                currentVersion: OnboardingView.appVersion,
                lastSeenVersion: lastSeenOnboardingVersion
            ) {
                isPresentingOnboarding = true
            } else {
                ImportMovedTip.isOnboardingComplete = true
            }
            if launchCount > 2 && !hasReviewBeenPrompted && !isPresentingOnboarding {
                requestReview()
                hasReviewBeenPrompted = true
            }
            if !hasCompletedRestorePrompt {
                if await hasExistingPlayData() {
                    hasCompletedRestorePrompt = true
                } else {
                    let backupDate = await ICloudBackupManager.existingBackupDate()
                    // Re-check: the user may have made their own backup while the check was in flight.
                    if let backupDate, !hasCompletedRestorePrompt {
                        availableBackupDate = backupDate
                        if isPresentingOnboarding {
                            isPromptingBackupRestoreInOnboarding = true
                        } else {
                            isPromptingBackupRestore = true
                        }
                    }
                }
            }
        }
        .alert("Alert.ICloudBackup.Restore.Title", isPresented: $isPromptingBackupRestore) {
            Button("Alert.ICloudBackup.Restore.Confirm") {
                restoreFromBackup()
            }
            Button("Alert.ICloudBackup.Restore.Decline", role: .cancel) {
                hasCompletedRestorePrompt = true
            }
        } message: {
            Text("Alert.ICloudBackup.Restore.Subtitle.\(availableBackupDate ?? .now, format: .dateTime)")
        }
        .alert("Alert.ICloudBackup.RestoreCompleted.Title", isPresented: $isBackupRestoreCompleted) {
            Button("Shared.OK", role: .cancel) {
                isBackupRestoreCompleted = false
                ImportMovedTip.isOnboardingComplete = true
            }
        } message: {
            if backupRestoreResult.missingImageCount > 0 {
                Text("Alert.ICloudBackup.RestoreCompleted.MissingPhotos.\(backupRestoreResult.missingImageCount)")
            } else if backupRestoreResult.failedLegacyImagesArchive {
                Text("Alert.ICloudBackup.RestoreCompleted.MissingLegacyPhotos")
            } else {
                Text("Alert.ICloudBackup.RestoreCompleted.Subtitle")
            }
        }
        .alert("Alert.ICloudBackup.RestoreCanceled.Title", isPresented: $isBackupRestoreCanceled) {
            Button("Shared.OK", role: .cancel) {
                isBackupRestoreCanceled = false
                ImportMovedTip.isOnboardingComplete = true
            }
        } message: {
            Text("Alert.ICloudBackup.RestoreCanceled.Subtitle")
        }
        .alert("Alert.ICloudBackup.RestoreFailed.Title", isPresented: $isBackupRestoreFailed) {
            Button("Shared.OK", role: .cancel) {
                isBackupRestoreFailed = false
                ImportMovedTip.isOnboardingComplete = true
            }
        } message: {
            Text("Alert.ICloudBackup.RestoreFailed.Subtitle")
        }
        .alert("Alert.Prune.Completed.Title", isPresented: $isPruneCompleted) {
            Button("Shared.OK", role: .cancel) {
                isPruneCompleted = false
            }
        } message: {
            Text(storageReportSummary)
        }
    }
}

