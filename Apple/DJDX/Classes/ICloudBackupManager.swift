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

    static var sessionImagesURL: URL {
        SharedContainer.containerURL
            .appendingPathComponent("Sessions", isDirectory: true)
            .appendingPathComponent("Images", isDirectory: true)
    }

    private static let operationCoordinator = BackupOperationCoordinator()

    enum BackupError: Error {
        case iCloudUnavailable
        case documentsUnavailable
        case downloadTimedOut
        case invalidBackup
        case imageMetadataUnavailable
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
        removeStaleWorkingFiles(using: fileManager)
        let containerURL = SharedContainer.containerURL
        let backupFolder = try backupFolderURL(in: fileManager)
        try fileManager.createDirectory(at: backupFolder, withIntermediateDirectories: true)

        writeDefaultsSnapshot(to: containerURL)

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

        let imageChanges = try syncSessionImages(to: backupFolder, using: fileManager)
        phase.mark("images (\(imageChanges) changed)")
        phase.summarize()

        let timestampURL = backupFolder.appendingPathComponent("LastBackup")
        let timestamp = ISO8601DateFormatter().string(from: backupDate)
        try Data(timestamp.utf8).write(to: timestampURL, options: .atomic)

        UserDefaults.standard.set(backupDate.timeIntervalSince1970, forKey: lastBackupDateKey)
        UserDefaults.standard.set(true, forKey: restorePromptCompletedKey)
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

    static func restore(onProgress: @escaping @Sendable (Int) -> Void) async throws {
        try await operationCoordinator.run {
            let fileManager = FileManager.default
            let backupFolder = try backupFolderURL(in: fileManager)
            let containerURL = SharedContainer.containerURL
            try await restore(
                from: backupFolder,
                to: containerURL,
                using: fileManager,
                onProgress: onProgress
            )
            applyDefaultsSnapshot(from: containerURL)
            // A pre-334 backup has the old flat layout (e.g. Qpro.png at the root, no Images/).
            DataMigration.moveImages(from: containerURL, to: SharedContainer.imagesURL)
            await IIDXSessionCaptureProcessor.shared.invalidateSongCandidates()
            await SDVXSessionCaptureProcessor.shared.invalidateSongCandidates()
            onProgress(100)
        }
    }

    static func restore(
        from backupFolder: URL,
        to containerURL: URL,
        manifestURL: URL? = imagesManifestURL,
        using fileManager: FileManager = .default,
        ensureDownloaded: @escaping @Sendable (URL, TimeInterval) async -> Bool = ensureDownloaded,
        onProgress: @escaping @Sendable (Int) -> Void = { _ in }
    ) async throws {
        let archiveURL = backupFolder.appendingPathComponent(dataArchiveName)
        onProgress(10)
        guard await ensureDownloaded(archiveURL, 600.0) else {
            throw BackupError.downloadTimedOut
        }
        onProgress(50)

        let extractionURL = fileManager.temporaryDirectory
            .appendingPathComponent("DJDXRestore-\(UUID().uuidString)", isDirectory: true)
        defer { try? fileManager.removeItem(at: extractionURL) }
        try ZipArchive.unzip(fileAt: archiveURL, to: extractionURL)

        let restoreRootURL = try unwrappedRoot(of: extractionURL, using: fileManager)
        let dataItems = try fileManager.contentsOfDirectory(
            at: restoreRootURL, includingPropertiesForKeys: nil, options: .skipsHiddenFiles
        )
        guard !dataItems.isEmpty else {
            throw BackupError.invalidBackup
        }
        onProgress(60)

        let restoredManifest = try await stageSessionImages(
            from: backupFolder,
            to: restoreRootURL,
            using: fileManager,
            ensureDownloaded: ensureDownloaded
        )
        onProgress(90)

        try replaceContainerContents(
            from: restoreRootURL,
            to: containerURL,
            using: fileManager
        )
        saveImagesManifest(restoredManifest, to: manifestURL)
    }

    static func replaceContainerContents(
        from restoreRootURL: URL,
        to containerURL: URL,
        using fileManager: FileManager
    ) throws {
        try fileManager.createDirectory(at: containerURL, withIntermediateDirectories: true)
        let stagedItems = try fileManager.contentsOfDirectory(
            at: restoreRootURL, includingPropertiesForKeys: nil, options: .skipsHiddenFiles
        )
        let stagedNames = Set(stagedItems.map(\.lastPathComponent))
        let rollbackURL = fileManager.temporaryDirectory
            .appendingPathComponent("DJDXRestoreRollback-\(UUID().uuidString)", isDirectory: true)
        try fileManager.createDirectory(at: rollbackURL, withIntermediateDirectories: true)
        defer { try? fileManager.removeItem(at: rollbackURL) }

        var movedOriginals: [String] = []
        var installedNew: [String] = []

        var sidecarsToHide: [String] = []
        for name in stagedNames where name.hasSuffix(".db") {
            for suffix in ["-wal", "-shm"] {
                let sidecar = name + suffix
                if !stagedNames.contains(sidecar),
                   fileManager.fileExists(atPath: containerURL.appendingPathComponent(sidecar).path) {
                    sidecarsToHide.append(sidecar)
                }
            }
        }

        do {
            for sidecar in sidecarsToHide {
                try fileManager.moveItem(
                    at: containerURL.appendingPathComponent(sidecar),
                    to: rollbackURL.appendingPathComponent(sidecar)
                )
                movedOriginals.append(sidecar)
            }

            for item in stagedItems {
                let name = item.lastPathComponent
                let destinationURL = containerURL.appendingPathComponent(name)
                if fileManager.fileExists(atPath: destinationURL.path) {
                    try fileManager.moveItem(
                        at: destinationURL,
                        to: rollbackURL.appendingPathComponent(name)
                    )
                    movedOriginals.append(name)
                }
                try fileManager.moveItem(at: item, to: destinationURL)
                installedNew.append(name)
            }
        } catch {
            for name in installedNew.reversed() {
                try? fileManager.removeItem(at: containerURL.appendingPathComponent(name))
            }
            for name in movedOriginals.reversed() {
                let destinationURL = containerURL.appendingPathComponent(name)
                if fileManager.fileExists(atPath: destinationURL.path) {
                    try? fileManager.removeItem(at: destinationURL)
                }
                try? fileManager.moveItem(
                    at: rollbackURL.appendingPathComponent(name),
                    to: destinationURL
                )
            }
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
        "Export-", "DJDXStaging-", "DJDXBackup-", "DJDXRestore-", "DJDXRestoreRollback-"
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
        if excludingSessionImages,
           url.standardizedFileURL == sessionImagesURL.standardizedFileURL {
            return false
        }
        guard url.deletingLastPathComponent().standardizedFileURL == rootURL.standardizedFileURL else {
            return true
        }
        let name = url.lastPathComponent
        // External-data databases can be downloaded again. WidgetData is derived from user data.
        return !name.hasPrefix("ExD_") && name != "WidgetData"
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
        while Date.now < deadline {
            if isFullyDownloaded(url) { return true }
            try? fileManager.startDownloadingUbiquitousItem(at: url)
            try? await Task.sleep(for: .seconds(1))
        }
        return isFullyDownloaded(url)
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
