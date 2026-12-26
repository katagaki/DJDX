import BackgroundTasks
import Foundation
import os

enum ICloudBackupManager {

    static let logger = Logger(subsystem: "com.tsubuzaki.DJDX", category: "iCloudBackup")

    static let backgroundTaskIdentifier = "com.tsubuzaki.DJDX.iCloudBackup"
    static let enabledKey = "ICloudBackup.Enabled"
    static let lastBackupDateKey = "ICloudBackup.LastBackupDate"
    static let restorePromptCompletedKey = "ICloudBackup.RestorePromptCompleted"

    static let defaultsSnapshotName = "StandardDefaults.plist"
    static let dataArchiveName = "Data.zip"
    static let imagesArchiveName = "Images.zip"
    static let archiveRootName = "DJDX Backup"
    static let imagesManifestKey = "ICloudBackup.ImagesManifest"
    static let restoreRollbackFolderName = ".DJDXRestoreRollback"

    private static let restoreOriginalsFolderName = "Originals"
    private static let restoreJournalFileName = "journal.json"
    private static let restorePendingManifestFileName = "pending-manifest.json"
    private static let restoreCommittedFileName = "committed"

    private struct RestoreRollbackJournal: Codable {
        let stagedNames: [String]
        let movedOriginalNames: [String]
    }

    static func restoreRollbackURL(in containerURL: URL) -> URL {
        containerURL.appendingPathComponent(restoreRollbackFolderName, isDirectory: true)
    }

    static var sessionImagesURL: URL {
        SharedContainer.containerURL
            .appendingPathComponent("Sessions", isDirectory: true)
            .appendingPathComponent("Images", isDirectory: true)
    }

    private static let operationCoordinator = BackupOperationCoordinator()

    struct RestoreProgress: Sendable, Equatable {
        var percentage: Int
        var restoredPhotoCount: Int?
        var totalPhotoCount: Int?
        var isCommitting: Bool = false
    }

    struct RestoreResult: Sendable, Equatable {
        var missingImageCount: Int = 0
        var failedLegacyImagesArchive: Bool = false
    }

    enum BackupError: Error {
        case iCloudUnavailable
        case documentsUnavailable
        case downloadTimedOut
        case invalidBackup
        case imageMetadataUnavailable
        case incompleteRestorePending
    }

    static var isEnabled: Bool {
        UserDefaults.standard.bool(forKey: enabledKey)
    }

    // MARK: Background Task

    static func registerBackgroundTask() {
        BGTaskScheduler.shared.register(
            forTaskWithIdentifier: backgroundTaskIdentifier,
            using: nil
        ) { task in
            scheduleNextBackup()
            guard isEnabled else {
                task.setTaskCompleted(success: true)
                return
            }
            let completion = BackgroundTaskCompletion(task: task)
            let backupTask = Task {
                do {
                    try await backUp()
                    completion.finish(success: true)
                } catch {
                    logger.error("Scheduled backup failed: \(error, privacy: .public)")
                    completion.finish(success: false)
                }
            }
            task.expirationHandler = {
                backupTask.cancel()
                completion.finish(success: false)
            }
        }
    }

    static func scheduleNextBackup() {
        guard isEnabled else { return }
        let request = BGProcessingTaskRequest(identifier: backgroundTaskIdentifier)
        request.requiresNetworkConnectivity = true
        request.requiresExternalPower = true
        request.earliestBeginDate = Calendar.current.nextDate(
            after: .now,
            matching: DateComponents(hour: 0, minute: 0),
            matchingPolicy: .nextTime
        )
        do {
            try BGTaskScheduler.shared.submit(request)
        } catch {
            logger.error("Failed to schedule backup: \(error, privacy: .public)")
        }
    }

    static func cancelScheduledBackup() {
        BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: backgroundTaskIdentifier)
    }

    // MARK: Backup

    @discardableResult
    static func performBackup() async -> String? {
        await Task.detached(priority: .userInitiated) { () -> String? in
            do {
                try await backUp()
                return nil
            } catch {
                logger.error("Manual backup failed: \(error, privacy: .public)")
                return failureDetail(for: error)
            }
        }.value
    }

    static func fileSize(of url: URL) -> Int64 {
        let values = try? url.resourceValues(
            forKeys: [.totalFileAllocatedSizeKey, .fileAllocatedSizeKey]
        )
        return Int64(values?.totalFileAllocatedSize ?? values?.fileAllocatedSize ?? 0)
    }

    static func failureDetail(for error: Error) -> String {
        switch error {
        case BackupError.iCloudUnavailable:
            return "Signed out of iCloud, iCloud Drive off, or DJDX disabled under iCloud settings."
        case BackupError.documentsUnavailable:
            return "iCloud Documents container could not be opened."
        case BackupError.downloadTimedOut:
            return "Backup did not finish downloading from iCloud."
        case BackupError.invalidBackup:
            return "Backup archive is empty or incomplete."
        case BackupError.imageMetadataUnavailable:
            return "Session image metadata could not be read."
        case BackupError.incompleteRestorePending:
            return "An earlier iCloud restore did not finish. Restart the app before backing up."
        default:
            let nsError = error as NSError
            return "\(nsError.domain) \(nsError.code): \(nsError.localizedDescription)"
        }
    }

    static func backUp() async throws {
        defer { PostBackupPruneBackgroundTask.schedule() }
        try await operationCoordinator.run { try await createBackup() }
    }

    @discardableResult
    static func pruneStorage() async -> StorageReport? {
        try? await operationCoordinator.run { await StoragePruner.prune() }
    }

    static func createBackup() async throws {
        let fileManager = FileManager.default
        let containerURL = SharedContainer.containerURL
        try finalizeCommittedRestoreBeforeBackup(in: containerURL, using: fileManager)
        let backupFolder = try backupFolderURL(in: fileManager)
        let backupDate = try await createBackup(
            from: containerURL,
            to: backupFolder,
            using: fileManager,
            shouldWriteDefaultsSnapshot: true
        )
        UserDefaults.standard.set(backupDate.timeIntervalSince1970, forKey: lastBackupDateKey)
        UserDefaults.standard.set(true, forKey: restorePromptCompletedKey)
    }

    @discardableResult
    static func createBackup(
        from containerURL: URL,
        to backupFolder: URL,
        manifestURL: URL? = imagesManifestURL,
        using fileManager: FileManager = .default,
        shouldWriteDefaultsSnapshot: Bool = false
    ) async throws -> Date {
        try finalizeCommittedRestoreBeforeBackup(
            in: containerURL,
            manifestURL: manifestURL,
            using: fileManager
        )
        removeStaleWorkingFiles(using: fileManager)
        try fileManager.createDirectory(at: backupFolder, withIntermediateDirectories: true)

        if shouldWriteDefaultsSnapshot {
            writeDefaultsSnapshot(to: containerURL)
        }

        var phase = PhaseTimer()
        let stagingURL = fileManager.temporaryDirectory
            .appendingPathComponent("DJDXBackup-\(UUID().uuidString)")
            .appendingPathExtension("zip")
        defer { try? fileManager.removeItem(at: stagingURL) }
        try ZipArchive.zip(directoryAt: containerURL, to: stagingURL, rootName: archiveRootName) {
            shouldIncludeInBackup($0, rootURL: containerURL, excludingSessionImages: true)
        }
        phase.mark("zip", bytes: fileSize(of: stagingURL))
        try Task.checkCancellation()

        let backupDate = Date.now
        let archiveURL = backupFolder.appendingPathComponent(dataArchiveName)
        if fileManager.fileExists(atPath: archiveURL.path) {
            try fileManager.removeItem(at: archiveURL)
        }
        try fileManager.moveItem(at: stagingURL, to: archiveURL)
        phase.mark("handoff")

        let sourceImagesURL = containerURL
            .appendingPathComponent("Sessions", isDirectory: true)
            .appendingPathComponent(imagesFolderName, isDirectory: true)
        let imageChanges = try syncSessionImages(
            to: backupFolder,
            using: fileManager,
            sourceURL: sourceImagesURL,
            manifestURL: manifestURL
        )
        phase.mark("images (\(imageChanges) changed)")
        phase.summarize()

        let timestampURL = backupFolder.appendingPathComponent("LastBackup")
        let timestamp = ISO8601DateFormatter().string(from: backupDate)
        try Data(timestamp.utf8).write(to: timestampURL, options: .atomic)
        return backupDate
    }

    static func finalizeCommittedRestoreBeforeBackup(
        in containerURL: URL = SharedContainer.containerURL,
        manifestURL: URL? = imagesManifestURL,
        using fileManager: FileManager = .default
    ) throws {
        let rollbackURL = restoreRollbackURL(in: containerURL)
        guard fileManager.fileExists(atPath: rollbackURL.path) else { return }

        let committedURL = rollbackURL.appendingPathComponent(restoreCommittedFileName)
        guard fileManager.fileExists(atPath: committedURL.path) else {
            throw BackupError.incompleteRestorePending
        }

        try cleanupCommittedRollback(
            at: rollbackURL,
            containerURL: containerURL,
            manifestURL: manifestURL,
            using: fileManager
        )
    }

    // MARK: Export

    static func exportArchive() async -> URL? {
        await Task.detached(priority: .userInitiated) { () -> URL? in
            do {
                return try await operationCoordinator.run { try await createExportArchive() }
            } catch {
                return nil
            }
        }.value
    }

    // MARK: Restore

    static func existingBackupDate() async -> Date? {
        await Task.detached(priority: .utility) { () async -> Date? in
            guard let backupFolder = try? backupFolderURL(in: FileManager.default) else {
                return nil
            }
            let timestampURL = backupFolder.appendingPathComponent("LastBackup")
            guard await ensureDownloaded(timestampURL, timeout: 30.0),
                  let timestamp = try? String(contentsOf: timestampURL, encoding: .utf8) else {
                return nil
            }
            return ISO8601DateFormatter().date(
                from: timestamp.trimmingCharacters(in: .whitespacesAndNewlines)
            )
        }.value
    }

    @discardableResult
    static func restore(
        onWillCommit: @escaping @Sendable () async throws -> Void = { try Task.checkCancellation() },
        onProgress: @escaping @Sendable (RestoreProgress) -> Void
    ) async throws -> RestoreResult {
        try await operationCoordinator.run {
            let fileManager = FileManager.default
            let backupFolder = try backupFolderURL(in: fileManager)
            let containerURL = SharedContainer.containerURL
            let result = try await restore(
                from: backupFolder,
                to: containerURL,
                using: fileManager,
                onWillCommit: onWillCommit,
                onProgress: onProgress
            )
            applyDefaultsSnapshot(from: containerURL)
            // A pre-334 backup has the old flat layout (e.g. Qpro.png at the root, no Images/).
            DataMigration.moveImages(from: containerURL, to: SharedContainer.imagesURL)
            await IIDXSessionCaptureProcessor.shared.invalidateSongCandidates()
            await SDVXSessionCaptureProcessor.shared.invalidateSongCandidates()
            onProgress(RestoreProgress(percentage: 100, isCommitting: true))
            return result
        }
    }

    @discardableResult
    static func restore(
        from backupFolder: URL,
        to containerURL: URL,
        manifestURL: URL? = imagesManifestURL,
        using fileManager: FileManager = .default,
        ensureDownloaded: @escaping @Sendable (URL, TimeInterval) async -> Bool = ensureDownloaded,
        perImageTimeout: TimeInterval = 60.0,
        stallTimeout: TimeInterval = 90.0,
        imagesTimeout: TimeInterval = 1800.0,
        onWillCommit: @escaping @Sendable () async throws -> Void = { try Task.checkCancellation() },
        onProgress: @escaping @Sendable (RestoreProgress) -> Void = { _ in }
    ) async throws -> RestoreResult {
        let archiveURL = backupFolder.appendingPathComponent(dataArchiveName)
        onProgress(RestoreProgress(percentage: 10))
        guard await ensureDownloaded(archiveURL, 600.0) else {
            try Task.checkCancellation()
            throw BackupError.downloadTimedOut
        }
        try Task.checkCancellation()
        onProgress(RestoreProgress(percentage: 50))

        let extractionURL = fileManager.temporaryDirectory
            .appendingPathComponent("DJDXRestore-\(UUID().uuidString)", isDirectory: true)
        defer { try? fileManager.removeItem(at: extractionURL) }
        try ZipArchive.unzip(fileAt: archiveURL, to: extractionURL)
        try Task.checkCancellation()

        let restoreRootURL = try unwrappedRoot(of: extractionURL, using: fileManager)
        let dataItems = try fileManager.contentsOfDirectory(
            at: restoreRootURL, includingPropertiesForKeys: nil, options: .skipsHiddenFiles
        )
        guard !dataItems.isEmpty else {
            throw BackupError.invalidBackup
        }
        onProgress(RestoreProgress(percentage: 60))

        let stagedImages = try await stageSessionImages(
            from: backupFolder,
            to: restoreRootURL,
            existingContainerURL: containerURL,
            using: fileManager,
            ensureDownloaded: ensureDownloaded,
            perImageTimeout: perImageTimeout,
            stallTimeout: stallTimeout,
            imagesTimeout: imagesTimeout,
            onPhotoProgress: { restored, total in
                let photoPercentage = total > 0 ? 60 + (restored * 30) / total : 60
                onProgress(RestoreProgress(
                    percentage: photoPercentage,
                    restoredPhotoCount: restored,
                    totalPhotoCount: total
                ))
            }
        )
        try Task.checkCancellation()
        try await onWillCommit()
        onProgress(RestoreProgress(percentage: 90, isCommitting: true))

        try replaceContainerContents(
            from: restoreRootURL,
            to: containerURL,
            pendingImagesManifest: stagedImages.manifest,
            manifestURL: manifestURL,
            using: fileManager
        )
        try fileManager.createDirectory(
            at: containerURL
                .appendingPathComponent("Sessions", isDirectory: true)
                .appendingPathComponent(imagesFolderName, isDirectory: true),
            withIntermediateDirectories: true
        )
        return RestoreResult(
            missingImageCount: stagedImages.missingImageCount,
            failedLegacyImagesArchive: stagedImages.failedLegacyImagesArchive
        )
    }

    static func replaceContainerContents(
        from restoreRootURL: URL,
        to containerURL: URL,
        pendingImagesManifest: [String: String]? = nil,
        manifestURL: URL? = imagesManifestURL,
        using fileManager: FileManager
    ) throws {
        try fileManager.createDirectory(at: containerURL, withIntermediateDirectories: true)
        try recoverIncompleteRestoreIfNeeded(
            in: containerURL,
            manifestURL: manifestURL,
            using: fileManager
        )

        let stagedItems = try fileManager.contentsOfDirectory(
            at: restoreRootURL, includingPropertiesForKeys: nil, options: .skipsHiddenFiles
        ).sorted { $0.lastPathComponent < $1.lastPathComponent }
        let stagedNames = stagedItems.map(\.lastPathComponent)
        let stagedNameSet = Set(stagedNames)

        let rollbackURL = restoreRollbackURL(in: containerURL)
        let originalsURL = rollbackURL.appendingPathComponent(restoreOriginalsFolderName, isDirectory: true)
        try fileManager.createDirectory(at: originalsURL, withIntermediateDirectories: true)

        var sidecarsToHide: [String] = []
        for name in stagedNames where name.hasSuffix(".db") {
            for suffix in ["-wal", "-shm"] {
                let sidecar = name + suffix
                if !stagedNameSet.contains(sidecar),
                   fileManager.fileExists(atPath: containerURL.appendingPathComponent(sidecar).path) {
                    sidecarsToHide.append(sidecar)
                }
            }
        }

        var originalNamesToMove = sidecarsToHide
        for name in stagedNames where fileManager.fileExists(atPath: containerURL.appendingPathComponent(name).path) {
            originalNamesToMove.append(name)
        }

        let journal = RestoreRollbackJournal(
            stagedNames: stagedNames,
            movedOriginalNames: originalNamesToMove
        )
        let journalData = try JSONEncoder().encode(journal)
        let pendingManifestData = try pendingImagesManifest.map { try JSONEncoder().encode($0) }

        do {
            try writeAtomically(
                journalData,
                to: rollbackURL.appendingPathComponent(restoreJournalFileName),
                using: fileManager
            )
            if let pendingManifestData, manifestURL != nil {
                try writeAtomically(
                    pendingManifestData,
                    to: rollbackURL.appendingPathComponent(restorePendingManifestFileName),
                    using: fileManager
                )
            }

            for name in originalNamesToMove {
                try fileManager.moveItem(
                    at: containerURL.appendingPathComponent(name),
                    to: originalsURL.appendingPathComponent(name)
                )
            }

            for item in stagedItems {
                try fileManager.moveItem(
                    at: item,
                    to: containerURL.appendingPathComponent(item.lastPathComponent)
                )
            }

            try writeAtomically(
                Data(),
                to: rollbackURL.appendingPathComponent(restoreCommittedFileName),
                using: fileManager
            )
        } catch {
            _ = try? recoverIncompleteRestoreIfNeeded(
                in: containerURL,
                manifestURL: manifestURL,
                using: fileManager
            )
            throw error
        }

        _ = try? cleanupCommittedRollback(
            at: rollbackURL,
            containerURL: containerURL,
            manifestURL: manifestURL,
            using: fileManager
        )
    }

    @discardableResult
    static func recoverIncompleteRestoreIfNeeded(
        in containerURL: URL = SharedContainer.containerURL,
        manifestURL: URL? = imagesManifestURL,
        using fileManager: FileManager = .default
    ) throws -> Bool {
        let rollbackURL = restoreRollbackURL(in: containerURL)
        guard fileManager.fileExists(atPath: rollbackURL.path) else { return false }

        let committedURL = rollbackURL.appendingPathComponent(restoreCommittedFileName)
        if fileManager.fileExists(atPath: committedURL.path) {
            try cleanupCommittedRollback(
                at: rollbackURL,
                containerURL: containerURL,
                manifestURL: manifestURL,
                using: fileManager
            )
            return true
        }

        try fileManager.createDirectory(at: containerURL, withIntermediateDirectories: true)

        let journalURL = rollbackURL.appendingPathComponent(restoreJournalFileName)
        let journal = (try? Data(contentsOf: journalURL))
            .flatMap { try? JSONDecoder().decode(RestoreRollbackJournal.self, from: $0) }

        var firstError: Error?

        if let journal {
            let movedOriginalSet = Set(journal.movedOriginalNames)
            for name in journal.stagedNames where !movedOriginalSet.contains(name) {
                let destinationURL = containerURL.appendingPathComponent(name)
                guard fileManager.fileExists(atPath: destinationURL.path) else { continue }
                do {
                    try fileManager.removeItem(at: destinationURL)
                } catch {
                    if firstError == nil { firstError = error }
                }
            }
        }

        let originalsURL = rollbackURL.appendingPathComponent(restoreOriginalsFolderName, isDirectory: true)
        if fileManager.fileExists(atPath: originalsURL.path) {
            do {
                let originalItems = try fileManager.contentsOfDirectory(
                    at: originalsURL, includingPropertiesForKeys: nil
                ).sorted { $0.lastPathComponent < $1.lastPathComponent }
                for originalItem in originalItems {
                    let destinationURL = containerURL.appendingPathComponent(originalItem.lastPathComponent)
                    do {
                        if fileManager.fileExists(atPath: destinationURL.path) {
                            try fileManager.removeItem(at: destinationURL)
                        }
                        try fileManager.moveItem(at: originalItem, to: destinationURL)
                    } catch {
                        if firstError == nil { firstError = error }
                    }
                }
            } catch {
                if firstError == nil { firstError = error }
            }
        }

        if let firstError {
            throw firstError
        }

        try fileManager.removeItem(at: rollbackURL)
        return true
    }

    private static func cleanupCommittedRollback(
        at rollbackURL: URL,
        containerURL: URL,
        manifestURL: URL?,
        using fileManager: FileManager
    ) throws {
        var firstError: Error?
        let pendingManifestURL = rollbackURL.appendingPathComponent(restorePendingManifestFileName)
        if fileManager.fileExists(atPath: pendingManifestURL.path) {
            if let manifestURL {
                do {
                    let manifestData = try Data(contentsOf: pendingManifestURL)
                    try fileManager.createDirectory(
                        at: manifestURL.deletingLastPathComponent(),
                        withIntermediateDirectories: true
                    )
                    try writeAtomically(manifestData, to: manifestURL, using: fileManager)
                    try fileManager.removeItem(at: pendingManifestURL)
                } catch {
                    if firstError == nil { firstError = error }
                }
            } else {
                do {
                    try fileManager.removeItem(at: pendingManifestURL)
                } catch {
                    if firstError == nil { firstError = error }
                }
            }
        }
        let imagesURL = containerURL
            .appendingPathComponent("Sessions", isDirectory: true)
            .appendingPathComponent(imagesFolderName, isDirectory: true)
        if !fileManager.fileExists(atPath: imagesURL.path) {
            try? fileManager.createDirectory(at: imagesURL, withIntermediateDirectories: true)
        }
        let originalsURL = rollbackURL.appendingPathComponent(restoreOriginalsFolderName, isDirectory: true)
        if fileManager.fileExists(atPath: originalsURL.path) {
            do {
                try fileManager.removeItem(at: originalsURL)
            } catch {
                if firstError == nil { firstError = error }
            }
        }
        let journalURL = rollbackURL.appendingPathComponent(restoreJournalFileName)
        if fileManager.fileExists(atPath: journalURL.path) {
            do {
                try fileManager.removeItem(at: journalURL)
            } catch {
                if firstError == nil { firstError = error }
            }
        }
        if let firstError {
            throw firstError
        }
        try fileManager.removeItem(at: rollbackURL)
    }

    private static func writeAtomically(_ data: Data, to url: URL, using fileManager: FileManager) throws {
        let tempURL = url.deletingLastPathComponent()
            .appendingPathComponent(".\(url.lastPathComponent).tmp-\(UUID().uuidString)")
        try data.write(to: tempURL)
        do {
            if fileManager.fileExists(atPath: url.path) {
                try fileManager.removeItem(at: url)
            }
            try fileManager.moveItem(at: tempURL, to: url)
        } catch {
            try? fileManager.removeItem(at: tempURL)
            throw error
        }
    }

}

extension ICloudBackupManager {

    // MARK: Staging

    static func createExportArchive() async throws -> URL {
        let fileManager = FileManager.default
        removeStaleWorkingFiles(using: fileManager)
        let exportDirectory = fileManager.temporaryDirectory
            .appendingPathComponent("Export-\(UUID().uuidString)", isDirectory: true)
        try fileManager.createDirectory(at: exportDirectory, withIntermediateDirectories: true)
        let archiveURL = exportDirectory.appendingPathComponent("\(archiveRootName).zip")
        let containerURL = SharedContainer.containerURL
        writeDefaultsSnapshot(to: containerURL)
        try ZipArchive.zip(directoryAt: containerURL, to: archiveURL, rootName: archiveRootName) {
            shouldIncludeInBackup($0, rootURL: containerURL, excludingSessionImages: false)
        }
        try Task.checkCancellation()
        return archiveURL
    }

    static let workingFilePrefixes = [
        "Export-", "DJDXStaging-", "DJDXBackup-", "DJDXRestore-"
    ]

    static func removeStaleWorkingFiles(using fileManager: FileManager) {
        guard let items = try? fileManager.contentsOfDirectory(
            at: fileManager.temporaryDirectory, includingPropertiesForKeys: nil
        ) else { return }
        for item in items {
            let name = item.lastPathComponent
            guard workingFilePrefixes.contains(where: { name.hasPrefix($0) }) else { continue }
            try? fileManager.removeItem(at: item)
        }
    }

    private static func shouldIncludeInBackup(
        _ url: URL,
        rootURL: URL,
        excludingSessionImages: Bool
    ) -> Bool {
        let rootSessionImagesURL = rootURL
            .appendingPathComponent("Sessions", isDirectory: true)
            .appendingPathComponent(imagesFolderName, isDirectory: true)
        if excludingSessionImages,
           url.standardizedFileURL == rootSessionImagesURL.standardizedFileURL {
            return false
        }
        guard url.deletingLastPathComponent().standardizedFileURL == rootURL.standardizedFileURL else {
            return true
        }
        let name = url.lastPathComponent
        // External-data databases can be downloaded again. WidgetData is derived from user data.
        return !name.hasPrefix("ExD_") && name != "WidgetData" && name != restoreRollbackFolderName
    }

    // MARK: iCloud

    private static func backupFolderURL(in fileManager: FileManager) throws -> URL {
        guard let containerURL = fileManager.url(forUbiquityContainerIdentifier: nil) else {
            throw BackupError.iCloudUnavailable
        }
        return containerURL
            .appendingPathComponent("Documents", isDirectory: true)
            .appendingPathComponent("Backup", isDirectory: true)
    }

    static func ensureDownloaded(_ url: URL, timeout: TimeInterval) async -> Bool {
        let fileManager = FileManager.default
        let deadline = Date.now.addingTimeInterval(timeout)
        while true {
            if Task.isCancelled { return false }
            if isFullyDownloaded(url) { return true }
            let remaining = deadline.timeIntervalSinceNow
            guard remaining > 0 else { return false }
            try? fileManager.startDownloadingUbiquitousItem(at: url)
            do {
                try await Task.sleep(for: .seconds(min(1.0, remaining)))
            } catch {
                return false
            }
        }
    }

    static func isFullyDownloaded(_ url: URL) -> Bool {
        guard FileManager.default.fileExists(atPath: url.path) else { return false }
        guard let status = try? url.resourceValues(
            forKeys: [.ubiquitousItemDownloadingStatusKey]
        ).ubiquitousItemDownloadingStatus else {
            return true
        }
        return status == .current || status == .downloaded
    }
}
