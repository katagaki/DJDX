import SwiftUI

@MainActor
private final class RestoreCancelState {
    var isCancelled = false
    var hasStartedSwap = false
    var work: Task<ICloudBackupManager.RestoreResult, Error>?
}

extension UnifiedView {
    func hasExistingPlayData() async -> Bool {
        if await IIDXReader().hasAnyImportGroup() { return true }
        if await SDVXReader().latestImportGroupID() != nil { return true }
        if await PolarisChordReader().latestImportGroupID() != nil { return true }
        if await DDRReader().latestImportGroupID() != nil { return true }
        if !IIDXPlaySessionsDatabase.shared.allSessions().isEmpty { return true }
        return false
    }

    func restoreFromBackup() {
        let cancelState = RestoreCancelState()
        let migrationProgress = self.migrationProgress
        migrationProgress.show(
            title: "ICloudBackup.Restore.ProgressTitle",
            message: "ICloudBackup.Restore.ProgressMessage",
            onCancel: {
                guard !cancelState.hasStartedSwap, !cancelState.isCancelled else { return }
                cancelState.isCancelled = true
                migrationProgress.updateCancelAction(nil)
                cancelState.work?.cancel()
            }
        )
        let work = Task {
            try await ICloudBackupManager.restore(
                onWillCommit: {
                    try await MainActor.run {
                        if cancelState.isCancelled || Task.isCancelled {
                            throw CancellationError()
                        }
                        cancelState.hasStartedSwap = true
                        migrationProgress.updateCancelAction(nil)
                    }
                },
                onProgress: { progress in
                    Task { @MainActor in
                        migrationProgress.updateProgress(progress.percentage)
                        if let restored = progress.restoredPhotoCount,
                           let total = progress.totalPhotoCount {
                            migrationProgress.updateMessage(
                                "ICloudBackup.Restore.ProgressPhotos.\(restored).\(total)"
                            )
                        } else {
                            migrationProgress.updateMessage("ICloudBackup.Restore.ProgressMessage")
                        }
                    }
                }
            )
        }
        cancelState.work = work
        Task {
            do {
                let result = try await work.value
                backupRestoreResult = result
                hasCompletedRestorePrompt = true
                NotificationCenter.default.post(name: .dataImported, object: nil)
                NotificationCenter.default.post(name: .externalDataChanged, object: nil)
                migrationProgress.hide()
                try? await Task.sleep(for: .seconds(0.75))
                isBackupRestoreCompleted = true
            } catch is CancellationError {
                migrationProgress.hide()
                try? await Task.sleep(for: .seconds(0.75))
                isBackupRestoreCanceled = true
            } catch {
                migrationProgress.hide()
                try? await Task.sleep(for: .seconds(0.75))
                isBackupRestoreFailed = true
            }
        }
    }
}
