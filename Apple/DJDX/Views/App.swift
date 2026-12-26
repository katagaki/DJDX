import SwiftUI
import WidgetKit

@main
struct DJDXApp: App {

    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    @StateObject var navigationManager = NavigationManager()

    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            UnifiedView()
                .listStyle(.grouped)
                .onChange(of: scenePhase) { _, newPhase in
                    if newPhase == .active {
                        IIDXSessionLiveActivityController.shared.reconcile()
                        IIDXSessionWorkoutBridge.shared.reconcileActiveSession()
                        if UserDefaults.standard.bool(forKey: "Lamp.Enabled"), let identity = LampKeychain.load() {
                            Task { await LampClient.shared.heartbeatIfNeeded(as: identity) }
                        }
                    }
                }
        }
        .environmentObject(navigationManager)
    }

    init() {
        do {
            try ICloudBackupManager.recoverIncompleteRestoreIfNeeded()
        } catch {
            ICloudBackupManager.logger.error("Failed to recover incomplete restore: \(error, privacy: .public)")
        }
        DataMigration.runVersion334CleanupIfNeeded()
        DataMigration.runIIDXColumnMigrationIfNeeded()
        _ = IIDXPlayDataDatabase.shared
        _ = IIDXPlaySessionsDatabase.shared
        _ = SDVXPlaySessionsDatabase.shared
        _ = IIDXSessionWorkoutBridge.shared
        ICloudBackupManager.registerBackgroundTask()
        PostBackupPruneBackgroundTask.register()
        ICloudBackupManager.scheduleNextBackup()
        ICloudBackupManager.removeStaleWorkingFiles(using: .default)
        IIDXSessionOCRBackgroundTask.register()
        Task {
            await IIDXSessionCaptureProcessor.shared.recover()
            await SDVXSessionCaptureProcessor.shared.recover()
        }
        Task { @MainActor in
            IIDXSessionLiveActivityController.shared.reconcile()
            IIDXSessionWorkoutBridge.shared.reconcileActiveSession()
        }
        Task {
            let playTypeRaw = UserDefaults.standard.string(forKey: "ScoresView.PlayTypeFilter") ?? "single"
            let playType = IIDXPlayType(rawValue: playTypeRaw) ?? .single
            let versionRaw = UserDefaults.standard.integer(forKey: "Global.IIDX.Version")
            let version = IIDXVersion(rawValue: versionRaw) ?? .zinrai
            await WidgetDataPublisher.shared.publishAll(playType: playType, iidxVersion: version)
        }
    }
}
