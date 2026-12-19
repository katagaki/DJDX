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
    @AppStorage(wrappedValue: PopnVersion.highCheers, "Global.Popn.Version") var popnVersion: PopnVersion
    @AppStorage(wrappedValue: DDRPlayStyle.single, "Global.DDR.Style") var ddrStyleToShow: DDRPlayStyle
    @AppStorage(wrappedValue: .single, "ScoresView.PlayTypeFilter") var playTypeToShow: IIDXPlayType
    @AppStorage(wrappedValue: true, "More.General.ShowProfileHeader") var showProfileHeader: Bool
    @AppStorage(wrappedValue: AppMode.imports, "Global.AppMode") var appMode: AppMode

    @AppStorage(wrappedValue: false, "Review.IsPrompted", store: .standard) var hasReviewBeenPrompted: Bool
    @AppStorage(wrappedValue: 0, "Review.LaunchCount", store: .standard) var launchCount: Int
    @AppStorage(wrappedValue: false, ICloudBackupManager.restorePromptCompletedKey)
    var hasCompletedRestorePrompt: Bool
    @AppStorage(wrappedValue: "", "Onboarding.LastSeenVersion") var lastSeenOnboardingVersion: String
    @AppStorage(wrappedValue: false, "Popn.HasSeenNotice") var hasSeenPopnNotice: Bool

    @State var isPresentingImport: Bool = false
    @State var isPresentingOnboarding: Bool = false
    @State var isEditingAnalytics: Bool = false
    @State var hasDDRMetadata: Bool = true

    @State var availableBackupDate: Date?
    @State var isPromptingBackupRestore: Bool = false
    @State var isPromptingBackupRestoreInOnboarding: Bool = false
    @State var pendingRestoreAfterOnboarding: Bool = false
    @State var isBackupRestoreCompleted: Bool = false
    @State var isBackupRestoreFailed: Bool = false
    @State var isPruneCompleted: Bool = false
    @State var isPresentingPopnNotice: Bool = false
    @State var storageReport = StorageReport()
    @State var tierListShare: TierListShare?

    @State var migrationProgress = ProgressReporter()
    @State var deepLinkRouter = DeepLinkRouter.shared

    @State var analyticsModel = AnalyticsModel()
    @State var sdvxAnalyticsModel = SDVXAnalyticsModel()
    @State var polarisChordAnalyticsModel = PolarisChordAnalyticsModel()
    @State var ddrAnalyticsModel = DDRAnalyticsModel()
    @State var popnAnalyticsModel = PopnAnalyticsModel()
    @State var sessionStore: IIDXSessionStore
    @State var sessionAnalyticsModel: AnalyticsModel

    init() {
        let store = IIDXSessionStore()
        _sessionStore = State(initialValue: store)
        _sessionAnalyticsModel = State(initialValue: AnalyticsModel(sessionStore: store))
    }

    @Namespace var analyticsNamespace
    @Namespace var sdvxAnalyticsNamespace
    @Namespace var polarisChordAnalyticsNamespace
    @Namespace var ddrAnalyticsNamespace
    @Namespace var popnAnalyticsNamespace
    @Namespace var towerNamespace
    @Namespace var importNamespace

    var isSessionsMode: Bool {
        appMode == .sessions && selectedGame.supportsSessions
    }

    var body: some View {
        NavigationStack(path: $navigationManager.path) {
            ZStack {
                if isSessionsMode {
                    SessionsView(store: sessionStore,
                                 analyticsModel: sessionAnalyticsModel,
                                 isEditingAnalytics: $isEditingAnalytics,
                                 analyticsNamespace: analyticsNamespace,
                                 towerNamespace: towerNamespace)
                } else if selectedGame == .soundVoltex {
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
                } else if selectedGame == .popn {
                    PopnScoresView(isEditingAnalytics: $isEditingAnalytics) {
                        popnHeader
                    }
                } else {
                    IIDXScoresView(isEditingAnalytics: $isEditingAnalytics) {
                        iidxHeader
                    }
                    .id(selectedGame)
                }
            }
            .navigationTitle(isSessionsMode ? "ViewTitle.Sessions" : "ViewTitle.Scores")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .principal) {
                    gameMenu
                }
                ToolbarItemGroup(placement: .topBarLeading) {
                    if selectedGame.supportsSessions {
                        Menu {
                            Picker("ViewTitle.Mode", selection: $appMode) {
                                Label("ViewTitle.Scores", systemImage: "music.note.list").tag(AppMode.imports)
                                Label("ViewTitle.Sessions.Beta", systemImage: "figure.walk").tag(AppMode.sessions)
                            }
                        } label: {
                            Image(systemName: appMode == .sessions ? "figure.walk" : "music.note.list")
                        }
                    }
                }
                ToolbarSpacer(.fixed, placement: .topBarLeading)
                ToolbarItemGroup(placement: .topBarLeading) {
                    if isSessionsMode {
                        sessionButton
                    } else {
                        Button("Shared.Import", systemImage: "arrow.down.circle.dotted") {
                            isPresentingImport = true
                        }
                        .popoverTip(ImportMovedTip(), arrowEdge: .top)
                        .matchedTransitionSource(id: "Import", in: importNamespace)
                    }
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
                    model: isSessionsMode ? sessionAnalyticsModel : analyticsModel,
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
            .navigationDestination(for: PopnAnalyticsPath.self) { path in
                PopnAnalyticsDestinationView(model: popnAnalyticsModel, path: path, namespace: popnAnalyticsNamespace)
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
                } else if selectedGame == .popn {
                    PopnImportView()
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
        .onChange(of: selectedGame) { _, newValue in
            if !newValue.supportsSessions {
                appMode = .imports
            }
            if newValue == .popn && !hasSeenPopnNotice {
                isPresentingPopnNotice = true
            }
        }
        .onChange(of: appMode) { _, _ in
            isEditingAnalytics = false
        }
        .onReceive(NotificationCenter.default.publisher(for: .startSessionRequested)
            .receive(on: RunLoop.main)) { notification in
            if sessionStore.activeSession == nil {
                appMode = .sessions
                if let requestedID = notification.object as? String {
                    sessionStore.adoptRemoteSession(id: requestedID)
                } else {
                    sessionStore.startSession()
                }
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
            Text("Alert.ICloudBackup.RestoreCompleted.Subtitle")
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
        .alert("Alert.PopnNotice.Title", isPresented: $isPresentingPopnNotice) {
            Button("Shared.OK", role: .cancel) {
                hasSeenPopnNotice = true
            }
        } message: {
            Text("Alert.PopnNotice.Subtitle")
        }
    }
}

