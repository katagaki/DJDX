import CoreGraphics
import Darwin
import Foundation

enum SharedContainer {
    static var containerURL: URL { FileManager.default.temporaryDirectory }
    static var imagesURL: URL { FileManager.default.temporaryDirectory }
}

enum PostBackupPruneBackgroundTask {
    static func schedule() {}
}

struct StorageReport: Sendable {}

enum StoragePruner {
    static func prune() async -> StorageReport { StorageReport() }
}

enum DataMigration {
    static func moveImages(from source: URL, to imagesDirectory: URL) {}
}

enum CapturedPlay {
    static func referencedImageFilenames() -> [String]? { nil }
}

enum IIDXResultReader {
    static func uprightCGImage(from _: Data, maxDimension _: CGFloat) -> CGImage? { nil }
}

actor IIDXSessionCaptureProcessor {
    static let shared = IIDXSessionCaptureProcessor()
    func invalidateSongCandidates() {}
}

actor SDVXSessionCaptureProcessor {
    static let shared = SDVXSessionCaptureProcessor()
    func invalidateSongCandidates() {}
}

private final class CountingFileManager: FileManager, @unchecked Sendable {
    private let lock = NSLock()
    private var opIndex = 0
    let failAtOp: Int?
    let killAtOp: Int?
    let failPredicate: (@Sendable (String, URL, URL?) -> Bool)?
    let killAfterPredicate: (@Sendable (String, URL, URL?) -> Bool)?

    var operationCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return opIndex
    }

    init(
        failAtOp: Int? = nil,
        killAtOp: Int? = nil,
        failPredicate: (@Sendable (String, URL, URL?) -> Bool)? = nil,
        killAfterPredicate: (@Sendable (String, URL, URL?) -> Bool)? = nil
    ) {
        self.failAtOp = failAtOp
        self.killAtOp = killAtOp
        self.failPredicate = failPredicate
        self.killAfterPredicate = killAfterPredicate
        super.init()
    }

    private func recordOp(_ kind: String, src: URL, dst: URL?) throws {
        let current: Int = lock.withLock {
            opIndex += 1
            return opIndex
        }
        if let killAtOp, current == killAtOp {
            _exit(42)
        }
        if let failAtOp, current == failAtOp {
            throw NSError(domain: NSCocoaErrorDomain, code: NSFileWriteUnknownError)
        }
        if let failPredicate, failPredicate(kind, src, dst) {
            throw NSError(domain: NSCocoaErrorDomain, code: NSFileWriteUnknownError)
        }
    }

    override func moveItem(at srcURL: URL, to dstURL: URL) throws {
        try recordOp("move", src: srcURL, dst: dstURL)
        try super.moveItem(at: srcURL, to: dstURL)
        if let killAfterPredicate, killAfterPredicate("move", srcURL, dstURL) {
            _exit(42)
        }
    }

    override func removeItem(at URL: URL) throws {
        try recordOp("remove", src: URL, dst: nil)
        try super.removeItem(at: URL)
    }
}

private final class FailingMoveFileManager: FileManager, @unchecked Sendable {
    let failingItemName: String

    init(failingItemName: String) {
        self.failingItemName = failingItemName
        super.init()
    }

    override func moveItem(at srcURL: URL, to dstURL: URL) throws {
        if srcURL.lastPathComponent == failingItemName && srcURL.path.contains("/Staged/") {
            throw NSError(domain: NSCocoaErrorDomain, code: NSFileWriteUnknownError)
        }
        try super.moveItem(at: srcURL, to: dstURL)
    }
}

@main
struct ICloudBackupSafetyTests {
    static func main() async throws {
        let args = CommandLine.arguments
        if args.count == 5, args[1] == "--kill-swap" {
            let staged = URL(fileURLWithPath: args[2], isDirectory: true)
            let container = URL(fileURLWithPath: args[3], isDirectory: true)
            let killOp = Int(args[4])!
            let fm = CountingFileManager(killAtOp: killOp)
            try ICloudBackupManager.replaceContainerContents(from: staged, to: container, using: fm)
            return
        }
        if args.count == 4, args[1] == "--kill-recover" {
            let container = URL(fileURLWithPath: args[2], isDirectory: true)
            let killOp = Int(args[3])!
            let fm = CountingFileManager(killAtOp: killOp)
            try ICloudBackupManager.recoverIncompleteRestoreIfNeeded(in: container, using: fm)
            return
        }
        if args.count == 5, args[1] == "--kill-after-commit" {
            let backup = URL(fileURLWithPath: args[2], isDirectory: true)
            let container = URL(fileURLWithPath: args[3], isDirectory: true)
            let manifest = URL(fileURLWithPath: args[4])
            let fm = CountingFileManager(killAfterPredicate: { kind, _, dst in
                kind == "move" && dst?.lastPathComponent == "committed"
            })
            _ = try await ICloudBackupManager.restore(
                from: backup,
                to: container,
                manifestURL: manifest,
                using: fm,
                ensureDownloaded: { url, _ in url.lastPathComponent != "b.heic" },
                perImageTimeout: 60.0,
                imagesTimeout: 120.0
            )
            return
        }

        try syncAbortsOnLocalEnumerationErrorWithoutDeletingRemote()
        try syncRetainsLegacyArchiveUntilAllEntriesAreMigrated()
        try syncRemovesLegacyArchiveWhenUnmigratedEntriesAreUnusedBySessions()
        try zipEntryFileNamesReadsCentralDirectoryDirectly()
        try await restoreDataArchiveFailureLeavesOriginalFilesAndManifestIntact()
        try await restoreContinuesWhenSomePhotosFailToDownloadAndKeepsLocalCopies()
        try await restoreRetriesMissedPhotosUntilDeadline()
        try await restoreStopsAfterStallTimeoutWhenPhotoNeverArrives()
        try await restoreKeepsWaitingWhilePhotosArriveSlowlyPastStallTimeout()
        try await restoreContinuesWhenPhotoCopyFails()
        try await restoreContinuesWhenAllPhotosFailToDownload()
        try await restoreContinuesWhenLegacyImagesArchiveFails()
        try await restoreCancellationDuringPhotosLeavesOriginalFilesIntact()
        try await restoreKeepsWaitingForPhotosAfterTheAppWasSuspended()
        try await restoreChecksEveryPhotoOnceMoreBeforeGivingUp()
        try await restoreCancellationDuringRealDownloadWaitStopsPromptlyForZipAndPhoto()
        try replaceContainerContentsRollsBackOnMidCommitFailure()
        try replaceContainerContentsHandlesFailureAtEveryStep()
        try failedRollbackPreservesRollbackFolderUntilLaunchRecoverySucceeds()
        try await backupSkipsUncommittedRestoreWithoutOverwritingNewerScores()
        try await backupFinalizesCommittedRestoreBeforeBackingUp()
        try committedCleanupFailureDoesNotRollBackNextLaunch()
        try killAtEverySwapStepRecoversCleanlyAndIdempotently()
        try killAtEveryRecoveryStepRecoversCleanlyAndIdempotently()
        try killAfterCommitBeforeManifestSavePreservesMissingRemotePhotos()
        try await restoreMergesLegacyAndPerFileSessionImages()
        try await restoreWithoutPhotosKeepsLocalPhotosAndEnsuresDirectoryExists()
        try sessionImageStoreRecreatesMissingDirectoryOnWrite()
        print("iCloud backup safety tests passed")
    }

    private static func makeTempDir(_ name: String) throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("DJDXBackupTest-\(name)-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private static func syncAbortsOnLocalEnumerationErrorWithoutDeletingRemote() throws {
        let fm = FileManager.default
        let root = try makeTempDir("enum-error")
        defer { try? fm.removeItem(at: root) }

        let backupFolder = root.appendingPathComponent("Backup", isDirectory: true)
        let remoteImages = backupFolder.appendingPathComponent("Images", isDirectory: true)
        try fm.createDirectory(at: remoteImages, withIntermediateDirectories: true)
        try Data("remote-photo".utf8).write(to: remoteImages.appendingPathComponent("a.jpg"))

        let manifestURL = root.appendingPathComponent("manifest.json")
        ICloudBackupManager.saveImagesManifest(["a.jpg": "12:100"], to: manifestURL)

        let unreadableSource = root.appendingPathComponent("NotADirectory")
        try Data("file".utf8).write(to: unreadableSource)

        var didThrow = false
        do {
            _ = try ICloudBackupManager.syncSessionImages(
                to: backupFolder,
                using: fm,
                sourceURL: unreadableSource,
                manifestURL: manifestURL
            )
        } catch {
            didThrow = true
        }
        expect(didThrow, "syncSessionImages must throw when local directory cannot be enumerated")
        expect(
            fm.fileExists(atPath: remoteImages.appendingPathComponent("a.jpg").path),
            "Remote photo must remain intact when local enumeration fails"
        )
    }

    private static func syncRetainsLegacyArchiveUntilAllEntriesAreMigrated() throws {
        let fm = FileManager.default
        let root = try makeTempDir("legacy-zip")
        defer { try? fm.removeItem(at: root) }

        let legacySource = root.appendingPathComponent("LegacySource", isDirectory: true)
        try fm.createDirectory(at: legacySource, withIntermediateDirectories: true)
        try Data("old-1".utf8).write(to: legacySource.appendingPathComponent("old1.jpg"))
        try Data("old-2".utf8).write(to: legacySource.appendingPathComponent("old2.jpg"))

        let backupFolder = root.appendingPathComponent("Backup", isDirectory: true)
        try fm.createDirectory(at: backupFolder, withIntermediateDirectories: true)
        let legacyArchiveURL = backupFolder.appendingPathComponent(ICloudBackupManager.imagesArchiveName)
        try ZipArchive.zip(directoryAt: legacySource, to: legacyArchiveURL, rootName: "Images") { _ in true }

        let localImages = root.appendingPathComponent("LocalImages", isDirectory: true)
        try fm.createDirectory(at: localImages, withIntermediateDirectories: true)
        try Data("old-1".utf8).write(to: localImages.appendingPathComponent("old1.jpg"))
        let manifestURL = root.appendingPathComponent("manifest.json")

        _ = try ICloudBackupManager.syncSessionImages(
            to: backupFolder,
            using: fm,
            sourceURL: localImages,
            manifestURL: manifestURL
        )
        expect(
            fm.fileExists(atPath: legacyArchiveURL.path),
            "Legacy Images.zip must be retained when old2.jpg is not yet in Backup/Images"
        )

        try Data("old-2".utf8).write(to: localImages.appendingPathComponent("old2.jpg"))
        _ = try ICloudBackupManager.syncSessionImages(
            to: backupFolder,
            using: fm,
            sourceURL: localImages,
            manifestURL: manifestURL
        )
        expect(
            !fm.fileExists(atPath: legacyArchiveURL.path),
            "Legacy Images.zip should be removed once every entry is verified in Backup/Images"
        )
    }

    private static func syncRemovesLegacyArchiveWhenUnmigratedEntriesAreUnusedBySessions() throws {
        let fm = FileManager.default
        let root = try makeTempDir("legacy-zip-unused")
        defer { try? fm.removeItem(at: root) }

        let legacySource = root.appendingPathComponent("LegacySource", isDirectory: true)
        try fm.createDirectory(at: legacySource, withIntermediateDirectories: true)
        try Data("active".utf8).write(to: legacySource.appendingPathComponent("active.heic"))
        try Data("deleted".utf8).write(to: legacySource.appendingPathComponent("deleted.heic"))

        let backupFolder = root.appendingPathComponent("Backup", isDirectory: true)
        try fm.createDirectory(at: backupFolder, withIntermediateDirectories: true)
        let legacyArchiveURL = backupFolder.appendingPathComponent(ICloudBackupManager.imagesArchiveName)
        try ZipArchive.zip(directoryAt: legacySource, to: legacyArchiveURL, rootName: "Images") { _ in true }

        let localImages = root.appendingPathComponent("LocalImages", isDirectory: true)
        try fm.createDirectory(at: localImages, withIntermediateDirectories: true)
        try Data("active".utf8).write(to: localImages.appendingPathComponent("active.heic"))
        let manifestURL = root.appendingPathComponent("manifest.json")

        _ = try ICloudBackupManager.syncSessionImages(
            to: backupFolder,
            using: fm,
            sourceURL: localImages,
            manifestURL: manifestURL,
            referencedImageNames: ["active.heic", "deleted.heic"]
        )
        expect(
            fm.fileExists(atPath: legacyArchiveURL.path),
            "Legacy Images.zip must be retained while deleted.heic is still referenced by a session"
        )

        _ = try ICloudBackupManager.syncSessionImages(
            to: backupFolder,
            using: fm,
            sourceURL: localImages,
            manifestURL: manifestURL,
            referencedImageNames: nil
        )
        expect(
            fm.fileExists(atPath: legacyArchiveURL.path),
            "Legacy Images.zip must be retained when session references cannot be read"
        )

        _ = try ICloudBackupManager.syncSessionImages(
            to: backupFolder,
            using: fm,
            sourceURL: localImages,
            manifestURL: manifestURL,
            referencedImageNames: ["active.heic"]
        )
        expect(
            !fm.fileExists(atPath: legacyArchiveURL.path),
            "Legacy Images.zip must be removed when unmigrated entries are unused by any session"
        )
    }

    private static func zipEntryFileNamesReadsCentralDirectoryDirectly() throws {
        let fm = FileManager.default
        let root = try makeTempDir("zip-cd-only")
        defer { try? fm.removeItem(at: root) }

        let source = root.appendingPathComponent("Source", isDirectory: true)
        try fm.createDirectory(at: source, withIntermediateDirectories: true)
        try Data(repeating: 0xAB, count: 4 * 1024 * 1024).write(to: source.appendingPathComponent("big.heic"))
        try Data("small".utf8).write(to: source.appendingPathComponent("small.heic"))

        let archiveURL = root.appendingPathComponent("Images.zip")
        try ZipArchive.zip(directoryAt: source, to: archiveURL, rootName: "Images") { _ in true }

        let names = try ZipArchive.entryFileNames(in: archiveURL)
        expect(names == ["big.heic", "small.heic"], "entryFileNames must return both archived filenames")

        let extracted = root.appendingPathComponent("Extracted", isDirectory: true)
        try ZipArchive.unzip(fileAt: archiveURL, to: extracted)
        expect(
            try Data(contentsOf: extracted.appendingPathComponent("Images/big.heic")).count == 4 * 1024 * 1024,
            "Memory-mapped unzip must still extract large stored entries intact"
        )
    }

    private static func restoreDataArchiveFailureLeavesOriginalFilesAndManifestIntact() async throws {
        let fm = FileManager.default
        let root = try makeTempDir("restore-data-timeout")
        defer { try? fm.removeItem(at: root) }

        let container = root.appendingPathComponent("Container", isDirectory: true)
        let localImages = container.appendingPathComponent("Sessions/Images", isDirectory: true)
        try fm.createDirectory(at: localImages, withIntermediateDirectories: true)
        try Data("original-db".utf8).write(to: container.appendingPathComponent("PlayData.db"))
        try Data("original-photo".utf8).write(to: localImages.appendingPathComponent("existing.jpg"))
        let manifestURL = root.appendingPathComponent("manifest.json")
        ICloudBackupManager.saveImagesManifest(["existing.jpg": "1:1"], to: manifestURL)

        let backupFolder = root.appendingPathComponent("Backup", isDirectory: true)
        try fm.createDirectory(at: backupFolder, withIntermediateDirectories: true)
        try Data("not-a-zip".utf8).write(to: backupFolder.appendingPathComponent(ICloudBackupManager.dataArchiveName))

        var timedOut = false
        do {
            try await ICloudBackupManager.restore(
                from: backupFolder,
                to: container,
                manifestURL: manifestURL,
                using: fm,
                ensureDownloaded: { _, _ in false }
            )
        } catch ICloudBackupManager.BackupError.downloadTimedOut {
            timedOut = true
        }
        expect(timedOut, "Restore must fail with downloadTimedOut when Data.zip fails to download")

        var corruptFailed = false
        do {
            try await ICloudBackupManager.restore(
                from: backupFolder,
                to: container,
                manifestURL: manifestURL,
                using: fm,
                ensureDownloaded: { _, _ in true }
            )
        } catch {
            corruptFailed = true
        }
        expect(corruptFailed, "Restore must fail when Data.zip is corrupt")

        let dbData = try Data(contentsOf: container.appendingPathComponent("PlayData.db"))
        expect(String(data: dbData, encoding: .utf8) == "original-db", "Original PlayData.db must not be overwritten on Data.zip failure")
        expect(
            try String(contentsOf: localImages.appendingPathComponent("existing.jpg"), encoding: .utf8) == "original-photo",
            "Original photo must remain untouched on Data.zip failure"
        )
        let savedManifest = try JSONDecoder().decode([String: String].self, from: Data(contentsOf: manifestURL))
        expect(savedManifest == ["existing.jpg": "1:1"], "Manifest must remain untouched on Data.zip failure")
    }

    private static func restoreContinuesWhenSomePhotosFailToDownloadAndKeepsLocalCopies() async throws {
        let fm = FileManager.default
        let root = try makeTempDir("restore-partial-photos")
        defer { try? fm.removeItem(at: root) }

        let container = root.appendingPathComponent("Container", isDirectory: true)
        let localImages = container.appendingPathComponent("Sessions/Images", isDirectory: true)
        try fm.createDirectory(at: localImages, withIntermediateDirectories: true)
        try Data("original-db".utf8).write(to: container.appendingPathComponent("PlayData.db"))
        try Data("local-copy-of-img2".utf8).write(to: localImages.appendingPathComponent("img2.jpg"))
        let manifestURL = root.appendingPathComponent("manifest.json")
        ICloudBackupManager.saveImagesManifest(["existing.jpg": "1:1"], to: manifestURL)

        let backupDataSource = root.appendingPathComponent("BackupDataSource", isDirectory: true)
        try fm.createDirectory(at: backupDataSource, withIntermediateDirectories: true)
        try Data("restored-db".utf8).write(to: backupDataSource.appendingPathComponent("PlayData.db"))

        let backupFolder = root.appendingPathComponent("Backup", isDirectory: true)
        let remoteImages = backupFolder.appendingPathComponent("Images", isDirectory: true)
        try fm.createDirectory(at: remoteImages, withIntermediateDirectories: true)
        try ZipArchive.zip(
            directoryAt: backupDataSource,
            to: backupFolder.appendingPathComponent(ICloudBackupManager.dataArchiveName),
            rootName: ICloudBackupManager.archiveRootName
        ) { _ in true }
        try Data("remote-img1".utf8).write(to: remoteImages.appendingPathComponent("img1.jpg"))
        try Data("remote-img2".utf8).write(to: remoteImages.appendingPathComponent("img2.jpg"))
        try Data("remote-img3".utf8).write(to: remoteImages.appendingPathComponent("img3.jpg"))

        let lock = NSLock()
        nonisolated(unsafe) var observedTimeouts: [String: TimeInterval] = [:]
        let result = try await ICloudBackupManager.restore(
            from: backupFolder,
            to: container,
            manifestURL: manifestURL,
            using: fm,
            ensureDownloaded: { url, timeout in
                let name = url.lastPathComponent
                lock.withLock { observedTimeouts[name] = timeout }
                return name != "img2.jpg" && name != "img3.jpg"
            },
            perImageTimeout: 45.0,
            imagesTimeout: 1800.0
        )

        expect(result == ICloudBackupManager.RestoreResult(missingImageCount: 2, failedLegacyImagesArchive: false), "RestoreResult must report 2 missing photos")
        expect(try String(contentsOf: container.appendingPathComponent("PlayData.db"), encoding: .utf8) == "restored-db", "Scores must still be restored when photos fail to download")
        expect(try String(contentsOf: localImages.appendingPathComponent("img1.jpg"), encoding: .utf8) == "remote-img1", "Downloaded photo must be restored")
        expect(try String(contentsOf: localImages.appendingPathComponent("img2.jpg"), encoding: .utf8) == "local-copy-of-img2", "Local copy of missing photo must be preserved")
        expect(!fm.fileExists(atPath: localImages.appendingPathComponent("img3.jpg").path), "Missing photo without local copy must not exist")
        expect((observedTimeouts["img2.jpg"] ?? 9999.0) <= 45.0, "Per-image download timeout must be bounded")
        let savedManifest = try JSONDecoder().decode([String: String].self, from: Data(contentsOf: manifestURL))
        expect(Set(savedManifest.keys) == ["img1.jpg"], "Manifest must only record photos downloaded from backup")
    }

    private static func restoreRetriesMissedPhotosUntilDeadline() async throws {
        let fm = FileManager.default
        let root = try makeTempDir("restore-retry-photos")
        defer { try? fm.removeItem(at: root) }

        let container = root.appendingPathComponent("Container", isDirectory: true)
        let localImages = container.appendingPathComponent("Sessions/Images", isDirectory: true)
        try fm.createDirectory(at: localImages, withIntermediateDirectories: true)
        try Data("original-db".utf8).write(to: container.appendingPathComponent("PlayData.db"))
        try Data("local-stuck".utf8).write(to: localImages.appendingPathComponent("p03.jpg"))

        let backupDataSource = root.appendingPathComponent("BackupDataSource", isDirectory: true)
        try fm.createDirectory(at: backupDataSource, withIntermediateDirectories: true)
        try Data("restored-db".utf8).write(to: backupDataSource.appendingPathComponent("PlayData.db"))

        let backupFolder = root.appendingPathComponent("Backup", isDirectory: true)
        let remoteImages = backupFolder.appendingPathComponent("Images", isDirectory: true)
        try fm.createDirectory(at: remoteImages, withIntermediateDirectories: true)
        try ZipArchive.zip(
            directoryAt: backupDataSource,
            to: backupFolder.appendingPathComponent(ICloudBackupManager.dataArchiveName),
            rootName: ICloudBackupManager.archiveRootName
        ) { _ in true }
        try Data("remote-p01".utf8).write(to: remoteImages.appendingPathComponent("p01.jpg"))
        try Data("remote-p02".utf8).write(to: remoteImages.appendingPathComponent("p02.jpg"))
        try Data("remote-p03".utf8).write(to: remoteImages.appendingPathComponent("p03.jpg"))

        let lock = NSLock()
        nonisolated(unsafe) var attempts: [String: Int] = [:]
        let manifestURL = root.appendingPathComponent("manifest.json")
        let result = try await ICloudBackupManager.restore(
            from: backupFolder,
            to: container,
            manifestURL: manifestURL,
            using: fm,
            ensureDownloaded: { url, _ in
                let name = url.lastPathComponent
                if name == ICloudBackupManager.dataArchiveName { return true }
                let count: Int = lock.withLock {
                    let next = (attempts[name] ?? 0) + 1
                    attempts[name] = next
                    return next
                }
                if name == "p01.jpg" { return count >= 2 }
                if name == "p02.jpg" { return true }
                return false
            },
            perImageTimeout: 60.0,
            imagesTimeout: 300.0
        )

        expect(result == ICloudBackupManager.RestoreResult(missingImageCount: 1, failedLegacyImagesArchive: false), "Only photos still missing after retries must be counted")
        expect(try String(contentsOf: localImages.appendingPathComponent("p01.jpg"), encoding: .utf8) == "remote-p01", "Photo that arrives on a later pass must be restored")
        expect(try String(contentsOf: localImages.appendingPathComponent("p02.jpg"), encoding: .utf8) == "remote-p02", "Photo that arrives on pass 1 must be restored")
        expect(try String(contentsOf: localImages.appendingPathComponent("p03.jpg"), encoding: .utf8) == "local-stuck", "Local copy of permanently missing photo must be preserved")
        let p01Attempts = lock.withLock { attempts["p01.jpg"] ?? 0 }
        let p02Attempts = lock.withLock { attempts["p02.jpg"] ?? 0 }
        let p03Attempts = lock.withLock { attempts["p03.jpg"] ?? 0 }
        expect(p01Attempts == 2, "p01.jpg must be retried until it downloads (attempts: \(p01Attempts))")
        expect(p02Attempts == 1, "Already-restored photo must not be retried (attempts: \(p02Attempts))")
        expect(p03Attempts >= 3, "Missing photo must be retried until timeout budget is exhausted (attempts: \(p03Attempts))")
        let savedManifest = try JSONDecoder().decode([String: String].self, from: Data(contentsOf: manifestURL))
        expect(Set(savedManifest.keys) == ["p01.jpg", "p02.jpg"], "Manifest must include photos recovered on retry passes")
    }

    private static func restoreStopsAfterStallTimeoutWhenPhotoNeverArrives() async throws {
        let fm = FileManager.default
        let root = try makeTempDir("restore-stall-timeout")
        defer { try? fm.removeItem(at: root) }

        let container = root.appendingPathComponent("Container", isDirectory: true)
        let localImages = container.appendingPathComponent("Sessions/Images", isDirectory: true)
        try fm.createDirectory(at: localImages, withIntermediateDirectories: true)
        try Data("original-db".utf8).write(to: container.appendingPathComponent("PlayData.db"))
        try Data("local-stuck".utf8).write(to: localImages.appendingPathComponent("stuck.jpg"))

        let backupDataSource = root.appendingPathComponent("BackupDataSource", isDirectory: true)
        try fm.createDirectory(at: backupDataSource, withIntermediateDirectories: true)
        try Data("restored-db".utf8).write(to: backupDataSource.appendingPathComponent("PlayData.db"))

        let backupFolder = root.appendingPathComponent("Backup", isDirectory: true)
        let remoteImages = backupFolder.appendingPathComponent("Images", isDirectory: true)
        try fm.createDirectory(at: remoteImages, withIntermediateDirectories: true)
        try ZipArchive.zip(
            directoryAt: backupDataSource,
            to: backupFolder.appendingPathComponent(ICloudBackupManager.dataArchiveName),
            rootName: ICloudBackupManager.archiveRootName
        ) { _ in true }
        try Data("remote-ok".utf8).write(to: remoteImages.appendingPathComponent("ok.jpg"))
        try Data("remote-stuck".utf8).write(to: remoteImages.appendingPathComponent("stuck.jpg"))

        let lock = NSLock()
        nonisolated(unsafe) var waitedOnStuck: TimeInterval = 0
        nonisolated(unsafe) var photoProgressEvents: [(Int, Int)] = []

        let result = try await ICloudBackupManager.restore(
            from: backupFolder,
            to: container,
            manifestURL: root.appendingPathComponent("manifest.json"),
            using: fm,
            ensureDownloaded: { url, timeout in
                let name = url.lastPathComponent
                if name == "stuck.jpg" {
                    lock.withLock { waitedOnStuck += timeout }
                    return false
                }
                return true
            },
            perImageTimeout: 60.0,
            stallTimeout: 90.0,
            imagesTimeout: 1800.0,
            onProgress: { progress in
                if let restored = progress.restoredPhotoCount, let total = progress.totalPhotoCount {
                    lock.withLock { photoProgressEvents.append((restored, total)) }
                }
            }
        )

        let totalWaited = lock.withLock { waitedOnStuck }
        let events = lock.withLock { photoProgressEvents }
        expect(
            result == ICloudBackupManager.RestoreResult(missingImageCount: 1, failedLegacyImagesArchive: false),
            "Stalled photo must be counted as 1 missing photo"
        )
        expect(
            totalWaited >= 85.0 && totalWaited <= 95.0,
            "Restore must stop after the 90s stall timeout instead of 30 minutes (waited \(totalWaited)s)"
        )
        expect(
            events.contains(where: { $0 == (0, 2) }) && events.contains(where: { $0 == (1, 2) }),
            "Photo progress must report restored count out of total (got \(events))"
        )
        expect(try String(contentsOf: localImages.appendingPathComponent("ok.jpg"), encoding: .utf8) == "remote-ok", "Arriving photo must be restored")
        expect(try String(contentsOf: localImages.appendingPathComponent("stuck.jpg"), encoding: .utf8) == "local-stuck", "Local copy of stalled photo must be preserved")
    }

    private static func restoreKeepsWaitingWhilePhotosArriveSlowlyPastStallTimeout() async throws {
        let fm = FileManager.default
        let root = try makeTempDir("restore-slow-photos")
        defer { try? fm.removeItem(at: root) }

        let container = root.appendingPathComponent("Container", isDirectory: true)
        try fm.createDirectory(at: container, withIntermediateDirectories: true)
        try Data("original-db".utf8).write(to: container.appendingPathComponent("PlayData.db"))

        let backupDataSource = root.appendingPathComponent("BackupDataSource", isDirectory: true)
        try fm.createDirectory(at: backupDataSource, withIntermediateDirectories: true)
        try Data("restored-db".utf8).write(to: backupDataSource.appendingPathComponent("PlayData.db"))

        let backupFolder = root.appendingPathComponent("Backup", isDirectory: true)
        let remoteImages = backupFolder.appendingPathComponent("Images", isDirectory: true)
        try fm.createDirectory(at: remoteImages, withIntermediateDirectories: true)
        try ZipArchive.zip(
            directoryAt: backupDataSource,
            to: backupFolder.appendingPathComponent(ICloudBackupManager.dataArchiveName),
            rootName: ICloudBackupManager.archiveRootName
        ) { _ in true }

        let arrivalTimes: [String: TimeInterval] = [
            "p1.jpg": 30.0,
            "p2.jpg": 60.0,
            "p3.jpg": 90.0,
            "p4.jpg": 120.0,
            "p5.jpg": 150.0
        ]
        for name in arrivalTimes.keys.sorted() {
            try Data("remote-\(name)".utf8).write(to: remoteImages.appendingPathComponent(name))
        }

        let lock = NSLock()
        nonisolated(unsafe) var virtualClock: TimeInterval = 0
        nonisolated(unsafe) var maxRestoredReported = 0

        let result = try await ICloudBackupManager.restore(
            from: backupFolder,
            to: container,
            manifestURL: root.appendingPathComponent("manifest.json"),
            using: fm,
            ensureDownloaded: { url, timeout in
                let name = url.lastPathComponent
                if name == ICloudBackupManager.dataArchiveName { return true }
                guard let readyAt = arrivalTimes[name] else { return true }
                return lock.withLock {
                    if virtualClock >= readyAt - 0.001 {
                        return true
                    }
                    virtualClock += timeout
                    return false
                }
            },
            perImageTimeout: 60.0,
            stallTimeout: 90.0,
            imagesTimeout: 1800.0,
            onProgress: { progress in
                if let restored = progress.restoredPhotoCount {
                    lock.withLock { maxRestoredReported = max(maxRestoredReported, restored) }
                }
            }
        )

        let elapsedVirtual = lock.withLock { virtualClock }
        let maxRestored = lock.withLock { maxRestoredReported }
        expect(
            result == ICloudBackupManager.RestoreResult(missingImageCount: 0, failedLegacyImagesArchive: false),
            "Slowly arriving photos within stall timeout must all be restored (missing: \(result.missingImageCount))"
        )
        expect(elapsedVirtual >= 150.0 - 0.01, "Test must span longer than 90 seconds in total (got \(elapsedVirtual)s)")
        expect(maxRestored == 5, "Photo progress must reach 5/5 (got \(maxRestored))")
        let localImages = container.appendingPathComponent("Sessions/Images", isDirectory: true)
        for name in arrivalTimes.keys.sorted() {
            expect(
                try String(contentsOf: localImages.appendingPathComponent(name), encoding: .utf8) == "remote-\(name)",
                "\(name) must be restored"
            )
        }
    }

    private static func photoRestoreFixture(
        _ label: String, photoCount: Int
    ) throws -> (root: URL, container: URL, backup: URL) {
        let fm = FileManager.default
        let root = try makeTempDir(label)
        let container = root.appendingPathComponent("Container", isDirectory: true)
        let dataSource = root.appendingPathComponent("BackupDataSource", isDirectory: true)
        let backup = root.appendingPathComponent("Backup", isDirectory: true)
        let remoteImages = backup.appendingPathComponent("Images", isDirectory: true)
        for folder in [container, dataSource, remoteImages] {
            try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        }
        try Data("restored-db".utf8).write(to: dataSource.appendingPathComponent("PlayData.db"))
        try ZipArchive.zip(
            directoryAt: dataSource,
            to: backup.appendingPathComponent(ICloudBackupManager.dataArchiveName),
            rootName: ICloudBackupManager.archiveRootName
        ) { _ in true }
        for index in 1...photoCount {
            try Data("remote-\(index)".utf8).write(to: remoteImages.appendingPathComponent("p\(index).jpg"))
        }
        return (root, container, backup)
    }

    private static func restoreKeepsWaitingForPhotosAfterTheAppWasSuspended() async throws {
        let fixture = try photoRestoreFixture("restore-suspended", photoCount: 6)
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let lock = NSLock()
        nonisolated(unsafe) var checks = 0

        let result = try await ICloudBackupManager.restore(
            from: fixture.backup,
            to: fixture.container,
            manifestURL: fixture.root.appendingPathComponent("manifest.json"),
            ensureDownloaded: { url, _ in
                guard url.pathExtension == "jpg" else { return true }
                let check = lock.withLock { checks += 1; return checks }
                if check == 8 { try? await Task.sleep(for: .seconds(1)) }
                return check > 13
            },
            perImageTimeout: 0.2,
            stallTimeout: 0.6,
            imagesTimeout: 0.9
        )
        expect(
            result.missingImageCount == 0,
            "Time spent suspended must not count as waiting (missing: \(result.missingImageCount))"
        )
    }

    private static func restoreChecksEveryPhotoOnceMoreBeforeGivingUp() async throws {
        let fixture = try photoRestoreFixture("restore-last-check", photoCount: 6)
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let lock = NSLock()
        nonisolated(unsafe) var waited: TimeInterval = 0

        let result = try await ICloudBackupManager.restore(
            from: fixture.backup,
            to: fixture.container,
            manifestURL: fixture.root.appendingPathComponent("manifest.json"),
            ensureDownloaded: { url, timeout in
                guard url.pathExtension == "jpg" else { return true }
                return lock.withLock {
                    if waited >= 89.99 { return true }
                    waited += timeout
                    return false
                }
            }
        )
        expect(
            result.missingImageCount == 0,
            "Photos that have arrived must be restored before giving up (missing: \(result.missingImageCount))"
        )
    }

    private static func restoreCancellationDuringRealDownloadWaitStopsPromptlyForZipAndPhoto() async throws {
        let fm = FileManager.default
        let root = try makeTempDir("restore-real-cancel")
        defer { try? fm.removeItem(at: root) }

        let container = root.appendingPathComponent("Container", isDirectory: true)
        let localImages = container.appendingPathComponent("Sessions/Images", isDirectory: true)
        try fm.createDirectory(at: localImages, withIntermediateDirectories: true)
        try Data("original-db".utf8).write(to: container.appendingPathComponent("PlayData.db"))
        try Data("original-photo".utf8).write(to: localImages.appendingPathComponent("local.jpg"))
        let manifestURL = root.appendingPathComponent("manifest.json")
        ICloudBackupManager.saveImagesManifest(["local.jpg": "1:1"], to: manifestURL)

        let zipBackupFolder = root.appendingPathComponent("ZipBackup", isDirectory: true)
        try fm.createDirectory(at: zipBackupFolder, withIntermediateDirectories: true)

        let zipStart = Date.now
        let zipTask = Task {
            try await ICloudBackupManager.restore(
                from: zipBackupFolder,
                to: container,
                manifestURL: manifestURL,
                using: .default
            )
        }
        try? await Task.sleep(for: .milliseconds(100))
        zipTask.cancel()
        var zipCancelled = false
        do {
            _ = try await zipTask.value
        } catch is CancellationError {
            zipCancelled = true
        }
        let zipElapsed = Date.now.timeIntervalSince(zipStart)
        expect(zipCancelled, "Cancelling during Data.zip wait must throw CancellationError")
        expect(zipElapsed < 1.5, "Cancelling during Data.zip wait must stop promptly (took \(zipElapsed)s)")

        let backupDataSource = root.appendingPathComponent("BackupDataSource", isDirectory: true)
        try fm.createDirectory(at: backupDataSource, withIntermediateDirectories: true)
        try Data("restored-db".utf8).write(to: backupDataSource.appendingPathComponent("PlayData.db"))

        let photoBackupFolder = root.appendingPathComponent("PhotoBackup", isDirectory: true)
        let remoteImages = photoBackupFolder.appendingPathComponent("Images", isDirectory: true)
        try fm.createDirectory(at: remoteImages, withIntermediateDirectories: true)
        try ZipArchive.zip(
            directoryAt: backupDataSource,
            to: photoBackupFolder.appendingPathComponent(ICloudBackupManager.dataArchiveName),
            rootName: ICloudBackupManager.archiveRootName
        ) { _ in true }
        try Data("placeholder".utf8).write(to: remoteImages.appendingPathComponent(".missing.heic.icloud"))

        let enteredPhotos = NSLock()
        nonisolated(unsafe) var sawPhotoPhase = false
        let photoTask = Task {
            try await ICloudBackupManager.restore(
                from: photoBackupFolder,
                to: container,
                manifestURL: manifestURL,
                using: .default,
                perImageTimeout: 60.0,
                stallTimeout: 90.0,
                imagesTimeout: 1800.0,
                onProgress: { progress in
                    if progress.totalPhotoCount != nil {
                        enteredPhotos.withLock { sawPhotoPhase = true }
                    }
                }
            )
        }
        for _ in 0..<50 {
            if enteredPhotos.withLock({ sawPhotoPhase }) { break }
            try? await Task.sleep(for: .milliseconds(20))
        }
        let photoCancelStart = Date.now
        photoTask.cancel()
        var photoCancelled = false
        do {
            _ = try await photoTask.value
        } catch is CancellationError {
            photoCancelled = true
        }
        let photoCancelElapsed = Date.now.timeIntervalSince(photoCancelStart)
        expect(photoCancelled, "Cancelling during photo wait must throw CancellationError")
        expect(photoCancelElapsed < 1.5, "Cancelling during photo wait must stop promptly (took \(photoCancelElapsed)s)")

        let legacyBackupFolder = root.appendingPathComponent("LegacyBackup", isDirectory: true)
        try fm.createDirectory(at: legacyBackupFolder, withIntermediateDirectories: true)
        try ZipArchive.zip(
            directoryAt: backupDataSource,
            to: legacyBackupFolder.appendingPathComponent(ICloudBackupManager.dataArchiveName),
            rootName: ICloudBackupManager.archiveRootName
        ) { _ in true }
        try Data("placeholder".utf8).write(
            to: legacyBackupFolder.appendingPathComponent(".\(ICloudBackupManager.imagesArchiveName).icloud")
        )

        let legacyTask = Task {
            try await ICloudBackupManager.restore(
                from: legacyBackupFolder,
                to: container,
                manifestURL: manifestURL,
                using: .default
            )
        }
        try? await Task.sleep(for: .milliseconds(150))
        let legacyCancelStart = Date.now
        legacyTask.cancel()
        var legacyCancelled = false
        do {
            _ = try await legacyTask.value
        } catch is CancellationError {
            legacyCancelled = true
        }
        let legacyCancelElapsed = Date.now.timeIntervalSince(legacyCancelStart)
        expect(legacyCancelled, "Cancelling during legacy Images.zip wait must throw CancellationError")
        expect(legacyCancelElapsed < 1.5, "Cancelling during legacy Images.zip wait must stop promptly (took \(legacyCancelElapsed)s)")

        expect(try String(contentsOf: container.appendingPathComponent("PlayData.db"), encoding: .utf8) == "original-db", "Original PlayData.db must remain intact after cancellations")
        expect(try String(contentsOf: localImages.appendingPathComponent("local.jpg"), encoding: .utf8) == "original-photo", "Original photo must remain intact after cancellations")
        let savedManifest = try JSONDecoder().decode([String: String].self, from: Data(contentsOf: manifestURL))
        expect(savedManifest == ["local.jpg": "1:1"], "Manifest must remain intact after cancellations")
    }

    private static func restoreContinuesWhenPhotoCopyFails() async throws {
        let fm = FileManager.default
        let root = try makeTempDir("restore-copy-fail")
        defer { try? fm.removeItem(at: root) }

        let container = root.appendingPathComponent("Container", isDirectory: true)
        let localImages = container.appendingPathComponent("Sessions/Images", isDirectory: true)
        try fm.createDirectory(at: localImages, withIntermediateDirectories: true)
        try Data("original-db".utf8).write(to: container.appendingPathComponent("PlayData.db"))
        try Data("local-copy-of-bad".utf8).write(to: localImages.appendingPathComponent("bad.jpg"))

        let backupDataSource = root.appendingPathComponent("BackupDataSource", isDirectory: true)
        try fm.createDirectory(at: backupDataSource, withIntermediateDirectories: true)
        try Data("restored-db".utf8).write(to: backupDataSource.appendingPathComponent("PlayData.db"))

        let backupFolder = root.appendingPathComponent("Backup", isDirectory: true)
        let remoteImages = backupFolder.appendingPathComponent("Images", isDirectory: true)
        try fm.createDirectory(at: remoteImages, withIntermediateDirectories: true)
        try ZipArchive.zip(
            directoryAt: backupDataSource,
            to: backupFolder.appendingPathComponent(ICloudBackupManager.dataArchiveName),
            rootName: ICloudBackupManager.archiveRootName
        ) { _ in true }
        try Data("good".utf8).write(to: remoteImages.appendingPathComponent("good.jpg"))
        try Data("bad".utf8).write(to: remoteImages.appendingPathComponent("bad.jpg"))

        final class FailingRemoteCopyFM: FileManager, @unchecked Sendable {
            override func copyItem(at srcURL: URL, to dstURL: URL) throws {
                if srcURL.lastPathComponent == "bad.jpg" && srcURL.path.contains("/Backup/Images/") {
                    throw NSError(domain: NSCocoaErrorDomain, code: NSFileReadUnknownError)
                }
                try super.copyItem(at: srcURL, to: dstURL)
            }
        }

        let result = try await ICloudBackupManager.restore(
            from: backupFolder,
            to: container,
            manifestURL: root.appendingPathComponent("manifest.json"),
            using: FailingRemoteCopyFM(),
            ensureDownloaded: { _, _ in true }
        )

        expect(result.missingImageCount == 1, "Copy failure must be counted as 1 missing photo")
        expect(try String(contentsOf: container.appendingPathComponent("PlayData.db"), encoding: .utf8) == "restored-db", "Scores must be restored despite photo copy error")
        expect(try String(contentsOf: localImages.appendingPathComponent("good.jpg"), encoding: .utf8) == "good", "Other photos must still be restored")
        expect(try String(contentsOf: localImages.appendingPathComponent("bad.jpg"), encoding: .utf8) == "local-copy-of-bad", "Local copy of unreadable remote photo must be kept")
    }

    private static func restoreContinuesWhenAllPhotosFailToDownload() async throws {
        let fm = FileManager.default
        let root = try makeTempDir("restore-all-photos-fail")
        defer { try? fm.removeItem(at: root) }

        let container = root.appendingPathComponent("Container", isDirectory: true)
        let localImages = container.appendingPathComponent("Sessions/Images", isDirectory: true)
        try fm.createDirectory(at: localImages, withIntermediateDirectories: true)
        try Data("original-db".utf8).write(to: container.appendingPathComponent("PlayData.db"))
        try Data("local-img1".utf8).write(to: localImages.appendingPathComponent("img1.jpg"))

        let backupDataSource = root.appendingPathComponent("BackupDataSource", isDirectory: true)
        try fm.createDirectory(at: backupDataSource, withIntermediateDirectories: true)
        try Data("restored-db".utf8).write(to: backupDataSource.appendingPathComponent("PlayData.db"))

        let backupFolder = root.appendingPathComponent("Backup", isDirectory: true)
        let remoteImages = backupFolder.appendingPathComponent("Images", isDirectory: true)
        try fm.createDirectory(at: remoteImages, withIntermediateDirectories: true)
        try ZipArchive.zip(
            directoryAt: backupDataSource,
            to: backupFolder.appendingPathComponent(ICloudBackupManager.dataArchiveName),
            rootName: ICloudBackupManager.archiveRootName
        ) { _ in true }
        try Data("remote-1".utf8).write(to: remoteImages.appendingPathComponent("img1.jpg"))
        try Data("remote-2".utf8).write(to: remoteImages.appendingPathComponent("img2.jpg"))

        let manifestURL = root.appendingPathComponent("manifest.json")
        let result = try await ICloudBackupManager.restore(
            from: backupFolder,
            to: container,
            manifestURL: manifestURL,
            using: fm,
            ensureDownloaded: { url, _ in url.lastPathComponent == ICloudBackupManager.dataArchiveName }
        )

        expect(result == ICloudBackupManager.RestoreResult(missingImageCount: 2, failedLegacyImagesArchive: false), "All 2 failed photos must be reported")
        expect(try String(contentsOf: container.appendingPathComponent("PlayData.db"), encoding: .utf8) == "restored-db", "Scores must still restore when all photos fail")
        expect(fm.fileExists(atPath: localImages.path), "Sessions/Images directory must exist afterwards")
        expect(try String(contentsOf: localImages.appendingPathComponent("img1.jpg"), encoding: .utf8) == "local-img1", "Local copy of img1 must be kept")
        let savedManifest = try JSONDecoder().decode([String: String].self, from: Data(contentsOf: manifestURL))
        expect(savedManifest.isEmpty, "Manifest must be empty when no remote photos arrived")
    }

    private static func restoreContinuesWhenLegacyImagesArchiveFails() async throws {
        let fm = FileManager.default
        let root = try makeTempDir("restore-legacy-fail")
        defer { try? fm.removeItem(at: root) }

        let container = root.appendingPathComponent("Container", isDirectory: true)
        let localImages = container.appendingPathComponent("Sessions/Images", isDirectory: true)
        try fm.createDirectory(at: localImages, withIntermediateDirectories: true)
        try Data("original-db".utf8).write(to: container.appendingPathComponent("PlayData.db"))
        try Data("local-legacy".utf8).write(to: localImages.appendingPathComponent("legacy.jpg"))

        let backupDataSource = root.appendingPathComponent("BackupDataSource", isDirectory: true)
        try fm.createDirectory(at: backupDataSource, withIntermediateDirectories: true)
        try Data("restored-db".utf8).write(to: backupDataSource.appendingPathComponent("PlayData.db"))

        let backupFolder = root.appendingPathComponent("Backup", isDirectory: true)
        let remoteImages = backupFolder.appendingPathComponent("Images", isDirectory: true)
        try fm.createDirectory(at: remoteImages, withIntermediateDirectories: true)
        try ZipArchive.zip(
            directoryAt: backupDataSource,
            to: backupFolder.appendingPathComponent(ICloudBackupManager.dataArchiveName),
            rootName: ICloudBackupManager.archiveRootName
        ) { _ in true }
        try Data("placeholder".utf8).write(to: backupFolder.appendingPathComponent(ICloudBackupManager.imagesArchiveName))
        try Data("new-remote".utf8).write(to: remoteImages.appendingPathComponent("new.jpg"))

        let result = try await ICloudBackupManager.restore(
            from: backupFolder,
            to: container,
            manifestURL: root.appendingPathComponent("manifest.json"),
            using: fm,
            ensureDownloaded: { url, _ in url.lastPathComponent != ICloudBackupManager.imagesArchiveName }
        )

        expect(result == ICloudBackupManager.RestoreResult(missingImageCount: 0, failedLegacyImagesArchive: true), "Legacy archive failure must be flagged")
        expect(try String(contentsOf: container.appendingPathComponent("PlayData.db"), encoding: .utf8) == "restored-db", "Scores must restore when Images.zip fails")
        expect(try String(contentsOf: localImages.appendingPathComponent("new.jpg"), encoding: .utf8) == "new-remote", "Per-file photos must still restore")
        expect(try String(contentsOf: localImages.appendingPathComponent("legacy.jpg"), encoding: .utf8) == "local-legacy", "Local photos must be preserved when Images.zip fails")
    }

    private static func restoreCancellationDuringPhotosLeavesOriginalFilesIntact() async throws {
        let fm = FileManager.default
        let root = try makeTempDir("restore-cancel")
        defer { try? fm.removeItem(at: root) }

        let container = root.appendingPathComponent("Container", isDirectory: true)
        let localImages = container.appendingPathComponent("Sessions/Images", isDirectory: true)
        try fm.createDirectory(at: localImages, withIntermediateDirectories: true)
        try Data("original-db".utf8).write(to: container.appendingPathComponent("PlayData.db"))
        try Data("original-photo".utf8).write(to: localImages.appendingPathComponent("local.jpg"))
        let manifestURL = root.appendingPathComponent("manifest.json")
        ICloudBackupManager.saveImagesManifest(["local.jpg": "1:1"], to: manifestURL)

        let backupDataSource = root.appendingPathComponent("BackupDataSource", isDirectory: true)
        try fm.createDirectory(at: backupDataSource, withIntermediateDirectories: true)
        try Data("restored-db".utf8).write(to: backupDataSource.appendingPathComponent("PlayData.db"))

        let backupFolder = root.appendingPathComponent("Backup", isDirectory: true)
        let remoteImages = backupFolder.appendingPathComponent("Images", isDirectory: true)
        try fm.createDirectory(at: remoteImages, withIntermediateDirectories: true)
        try ZipArchive.zip(
            directoryAt: backupDataSource,
            to: backupFolder.appendingPathComponent(ICloudBackupManager.dataArchiveName),
            rootName: ICloudBackupManager.archiveRootName
        ) { _ in true }
        try Data("remote-img".utf8).write(to: remoteImages.appendingPathComponent("img1.jpg"))

        let task = Task {
            try await ICloudBackupManager.restore(
                from: backupFolder,
                to: container,
                manifestURL: manifestURL,
                using: .default,
                ensureDownloaded: { url, _ in
                    if url.lastPathComponent == "img1.jpg" {
                        try? await Task.sleep(for: .seconds(5))
                    }
                    return true
                }
            )
        }
        try? await Task.sleep(for: .milliseconds(50))
        task.cancel()

        var didCancel = false
        do {
            _ = try await task.value
        } catch is CancellationError {
            didCancel = true
        }
        expect(didCancel, "Cancelled restore must throw CancellationError")
        expect(try String(contentsOf: container.appendingPathComponent("PlayData.db"), encoding: .utf8) == "original-db", "Original PlayData.db must remain intact on cancellation")
        expect(try String(contentsOf: localImages.appendingPathComponent("local.jpg"), encoding: .utf8) == "original-photo", "Original photo must remain intact on cancellation")
        let savedManifest = try JSONDecoder().decode([String: String].self, from: Data(contentsOf: manifestURL))
        expect(savedManifest == ["local.jpg": "1:1"], "Manifest must remain intact on cancellation")
    }

    private static func replaceContainerContentsRollsBackOnMidCommitFailure() throws {
        let fm = FileManager.default
        let root = try makeTempDir("rollback")
        defer { try? fm.removeItem(at: root) }

        let container = root.appendingPathComponent("Container", isDirectory: true)
        let staged = root.appendingPathComponent("Staged", isDirectory: true)
        try fm.createDirectory(at: container, withIntermediateDirectories: true)
        try fm.createDirectory(at: staged, withIntermediateDirectories: true)

        try Data("old-a".utf8).write(to: container.appendingPathComponent("a.db"))
        try Data("old-a-wal".utf8).write(to: container.appendingPathComponent("a.db-wal"))
        try Data("old-b".utf8).write(to: container.appendingPathComponent("b.db"))

        try Data("new-a".utf8).write(to: staged.appendingPathComponent("a.db"))
        try Data("new-b".utf8).write(to: staged.appendingPathComponent("b.db"))

        let failingFM = FailingMoveFileManager(failingItemName: "b.db")
        var didFail = false
        do {
            try ICloudBackupManager.replaceContainerContents(from: staged, to: container, using: failingFM)
        } catch {
            didFail = true
        }

        expect(didFail, "replaceContainerContents must throw on move failure")
        expect(try String(contentsOf: container.appendingPathComponent("a.db"), encoding: .utf8) == "old-a", "a.db must roll back")
        expect(try String(contentsOf: container.appendingPathComponent("a.db-wal"), encoding: .utf8) == "old-a-wal", "a.db-wal must roll back")
        expect(try String(contentsOf: container.appendingPathComponent("b.db"), encoding: .utf8) == "old-b", "b.db must roll back")
        expect(!fm.fileExists(atPath: ICloudBackupManager.restoreRollbackURL(in: container).path), "Rollback folder must be removed after complete rollback")
    }

    private static func seedSwapFixture(in root: URL) throws -> (container: URL, staged: URL) {
        let fm = FileManager.default
        let container = root.appendingPathComponent("Container", isDirectory: true)
        let staged = root.appendingPathComponent("Staged", isDirectory: true)
        let oldImages = container.appendingPathComponent("Sessions/Images", isDirectory: true)
        let newImages = staged.appendingPathComponent("Sessions/Images", isDirectory: true)
        try fm.createDirectory(at: oldImages, withIntermediateDirectories: true)
        try fm.createDirectory(at: newImages, withIntermediateDirectories: true)

        try Data("old-a".utf8).write(to: container.appendingPathComponent("a.db"))
        try Data("old-a-wal".utf8).write(to: container.appendingPathComponent("a.db-wal"))
        try Data("old-b".utf8).write(to: container.appendingPathComponent("b.db"))
        try Data("old-photo".utf8).write(to: oldImages.appendingPathComponent("p1.heic"))

        try Data("new-a".utf8).write(to: staged.appendingPathComponent("a.db"))
        try Data("new-b".utf8).write(to: staged.appendingPathComponent("b.db"))
        try Data("new-c".utf8).write(to: staged.appendingPathComponent("c.db"))
        try Data("new-photo".utf8).write(to: newImages.appendingPathComponent("p2.heic"))
        return (container, staged)
    }

    private static func isAllOriginal(in container: URL) -> Bool {
        let fm = FileManager.default
        let a = try? String(contentsOf: container.appendingPathComponent("a.db"), encoding: .utf8)
        let wal = try? String(contentsOf: container.appendingPathComponent("a.db-wal"), encoding: .utf8)
        let b = try? String(contentsOf: container.appendingPathComponent("b.db"), encoding: .utf8)
        let p1 = try? String(contentsOf: container.appendingPathComponent("Sessions/Images/p1.heic"), encoding: .utf8)
        let cExists = fm.fileExists(atPath: container.appendingPathComponent("c.db").path)
        let p2Exists = fm.fileExists(atPath: container.appendingPathComponent("Sessions/Images/p2.heic").path)
        return a == "old-a" && wal == "old-a-wal" && b == "old-b" && p1 == "old-photo" && !cExists && !p2Exists
    }

    private static func isAllRestored(in container: URL) -> Bool {
        let fm = FileManager.default
        let a = try? String(contentsOf: container.appendingPathComponent("a.db"), encoding: .utf8)
        let walExists = fm.fileExists(atPath: container.appendingPathComponent("a.db-wal").path)
        let b = try? String(contentsOf: container.appendingPathComponent("b.db"), encoding: .utf8)
        let c = try? String(contentsOf: container.appendingPathComponent("c.db"), encoding: .utf8)
        let p2 = try? String(contentsOf: container.appendingPathComponent("Sessions/Images/p2.heic"), encoding: .utf8)
        let p1Exists = fm.fileExists(atPath: container.appendingPathComponent("Sessions/Images/p1.heic").path)
        return a == "new-a" && !walExists && b == "new-b" && c == "new-c" && p2 == "new-photo" && !p1Exists
    }

    private static func runChild(_ arguments: [String]) throws -> Int32 {
        var pid: pid_t = 0
        var cArgs = arguments.map { strdup($0) }
        cArgs.append(nil)
        defer {
            for ptr in cArgs {
                if let ptr { free(ptr) }
            }
        }
        let status = posix_spawn(&pid, arguments[0], nil, nil, &cArgs, environ)
        expect(status == 0, "posix_spawn must succeed (status \(status))")
        var waitStatus: Int32 = 0
        waitpid(pid, &waitStatus, 0)
        return (waitStatus >> 8) & 0xFF
    }

    private static func replaceContainerContentsHandlesFailureAtEveryStep() throws {
        let fm = FileManager.default
        let probeRoot = try makeTempDir("swap-probe")
        defer { try? fm.removeItem(at: probeRoot) }
        let (probeContainer, probeStaged) = try seedSwapFixture(in: probeRoot)
        let probeFM = CountingFileManager()
        try ICloudBackupManager.replaceContainerContents(from: probeStaged, to: probeContainer, using: probeFM)
        let totalOps = probeFM.operationCount
        expect(totalOps >= 10, "Swap should perform at least 10 file operations (got \(totalOps))")
        expect(isAllRestored(in: probeContainer), "Probe swap must restore all files")

        for failOp in 1...totalOps {
            let root = try makeTempDir("swap-fail-\(failOp)")
            defer { try? fm.removeItem(at: root) }
            let (container, staged) = try seedSwapFixture(in: root)
            let failingFM = CountingFileManager(failAtOp: failOp)
            do {
                try ICloudBackupManager.replaceContainerContents(from: staged, to: container, using: failingFM)
            } catch {}
            let rollbackURL = ICloudBackupManager.restoreRollbackURL(in: container)
            if fm.fileExists(atPath: rollbackURL.path) {
                try ICloudBackupManager.recoverIncompleteRestoreIfNeeded(in: container, using: fm)
            }
            expect(
                isAllOriginal(in: container) || isAllRestored(in: container),
                "Container must be completely original or completely restored when op \(failOp) fails"
            )
            expect(!fm.fileExists(atPath: rollbackURL.path), "Rollback folder must be cleaned up after recovery for op \(failOp)")
        }
    }

    private static func failedRollbackPreservesRollbackFolderUntilLaunchRecoverySucceeds() throws {
        let fm = FileManager.default
        let root = try makeTempDir("failed-rollback")
        defer { try? fm.removeItem(at: root) }
        let (container, staged) = try seedSwapFixture(in: root)

        let failingFM = CountingFileManager { kind, src, _ in
            if kind == "move", src.lastPathComponent == "b.db", src.path.contains("/Staged/") {
                return true
            }
            if kind == "move", src.path.contains("/Originals/") {
                return true
            }
            return false
        }

        var didThrow = false
        do {
            try ICloudBackupManager.replaceContainerContents(from: staged, to: container, using: failingFM)
        } catch {
            didThrow = true
        }
        expect(didThrow, "Swap must throw when b.db move fails")

        let rollbackURL = ICloudBackupManager.restoreRollbackURL(in: container)
        expect(fm.fileExists(atPath: rollbackURL.path), "Rollback folder must NOT be deleted when rollback moves fail")

        ICloudBackupManager.removeStaleWorkingFiles(using: fm)
        expect(fm.fileExists(atPath: rollbackURL.path), "Launch cleanup must NOT delete the rollback folder")

        let recoveredFirst = try ICloudBackupManager.recoverIncompleteRestoreIfNeeded(in: container, using: fm)
        expect(recoveredFirst, "Launch recovery must recover from leftover rollback folder")
        expect(isAllOriginal(in: container), "All original scores, sidecars, and photos must be back after launch recovery")
        expect(!fm.fileExists(atPath: rollbackURL.path), "Rollback folder must be deleted once every original is back")

        let recoveredSecond = try ICloudBackupManager.recoverIncompleteRestoreIfNeeded(in: container, using: fm)
        expect(!recoveredSecond, "Second recovery must be a harmless no-op")
        expect(isAllOriginal(in: container), "All originals must remain intact after second recovery")
    }

    private static func backupSkipsUncommittedRestoreWithoutOverwritingNewerScores() async throws {
        let fm = FileManager.default
        let root = try makeTempDir("backup-uncommitted-restore")
        defer { try? fm.removeItem(at: root) }
        let (container, staged) = try seedSwapFixture(in: root)

        let failingFM = CountingFileManager { kind, src, _ in
            if kind == "move", src.lastPathComponent == "b.db", src.path.contains("/Staged/") {
                return true
            }
            if kind == "move", src.path.contains("/Originals/") {
                return true
            }
            return false
        }
        do {
            try ICloudBackupManager.replaceContainerContents(from: staged, to: container, using: failingFM)
        } catch {}

        let rollbackURL = ICloudBackupManager.restoreRollbackURL(in: container)
        expect(fm.fileExists(atPath: rollbackURL.path), "Precondition: failed rollback leaves rollback folder")
        expect(
            !fm.fileExists(atPath: rollbackURL.appendingPathComponent("committed").path),
            "Precondition: rollback folder must be uncommitted"
        )

        try Data("newer-scores-imported-since".utf8).write(to: container.appendingPathComponent("a.db"))

        let backupFolder = root.appendingPathComponent("Backup", isDirectory: true)
        try fm.createDirectory(at: backupFolder, withIntermediateDirectories: true)
        let existingArchiveURL = backupFolder.appendingPathComponent(ICloudBackupManager.dataArchiveName)
        try Data("previous-backup-archive".utf8).write(to: existingArchiveURL)

        var threwPending = false
        do {
            try await ICloudBackupManager.createBackup(
                from: container,
                to: backupFolder,
                manifestURL: root.appendingPathComponent("manifest.json"),
                using: fm
            )
        } catch ICloudBackupManager.BackupError.incompleteRestorePending {
            threwPending = true
        }

        expect(threwPending, "Backup must fail with incompleteRestorePending when an uncommitted restore is pending")
        expect(
            try String(contentsOf: container.appendingPathComponent("a.db"), encoding: .utf8) == "newer-scores-imported-since",
            "Newer scores imported after a failed rollback must survive a backup attempt"
        )
        expect(
            try String(contentsOf: existingArchiveURL, encoding: .utf8) == "previous-backup-archive",
            "Existing iCloud backup archive must not be overwritten when backup is skipped"
        )
        expect(
            fm.fileExists(atPath: rollbackURL.path),
            "Pending uncommitted rollback folder must remain untouched for launch recovery"
        )
    }

    private static func backupFinalizesCommittedRestoreBeforeBackingUp() async throws {
        let fm = FileManager.default
        let root = try makeTempDir("backup-committed-restore")
        defer { try? fm.removeItem(at: root) }
        let (container, staged) = try seedSwapFixture(in: root)

        let manifestURL = root.appendingPathComponent("manifest.json")
        ICloudBackupManager.saveImagesManifest(
            ["p2.heic": "10:1", "remote-only.heic": "10:1"],
            to: manifestURL
        )

        let failingCleanupFM = CountingFileManager { kind, src, _ in
            kind == "remove" && src.lastPathComponent == "Originals"
        }
        try ICloudBackupManager.replaceContainerContents(
            from: staged,
            to: container,
            pendingImagesManifest: ["p2.heic": "9:1"],
            manifestURL: manifestURL,
            using: failingCleanupFM
        )
        let rollbackURL = ICloudBackupManager.restoreRollbackURL(in: container)
        expect(
            fm.fileExists(atPath: rollbackURL.appendingPathComponent("committed").path),
            "Precondition: committed rollback folder remains after cleanup failure"
        )

        let backupFolder = root.appendingPathComponent("Backup", isDirectory: true)
        let remoteImages = backupFolder.appendingPathComponent("Images", isDirectory: true)
        try fm.createDirectory(at: remoteImages, withIntermediateDirectories: true)
        try Data("keep-remote".utf8).write(to: remoteImages.appendingPathComponent("remote-only.heic"))

        try await ICloudBackupManager.createBackup(
            from: container,
            to: backupFolder,
            manifestURL: manifestURL,
            using: fm
        )

        expect(!fm.fileExists(atPath: rollbackURL.path), "Backup must finish cleaning up a committed restore")
        expect(isAllRestored(in: container), "Committed restored files must remain in place")
        expect(
            fm.fileExists(atPath: backupFolder.appendingPathComponent(ICloudBackupManager.dataArchiveName).path),
            "Backup must succeed after finalizing a committed restore"
        )
        expect(
            try String(contentsOf: remoteImages.appendingPathComponent("remote-only.heic"), encoding: .utf8) == "keep-remote",
            "Finalizing committed pending manifest before syncing images must preserve remote-only photo"
        )
    }

    private static func committedCleanupFailureDoesNotRollBackNextLaunch() throws {
        let fm = FileManager.default
        let root = try makeTempDir("committed-cleanup-fail")
        defer { try? fm.removeItem(at: root) }
        let (container, staged) = try seedSwapFixture(in: root)

        let failingCleanupFM = CountingFileManager { kind, src, _ in
            kind == "remove" && src.lastPathComponent == "Originals"
        }
        try ICloudBackupManager.replaceContainerContents(from: staged, to: container, using: failingCleanupFM)
        let rollbackURL = ICloudBackupManager.restoreRollbackURL(in: container)
        expect(fm.fileExists(atPath: rollbackURL.path), "Rollback folder remains when Originals cleanup fails")
        expect(
            fm.fileExists(atPath: rollbackURL.appendingPathComponent("committed").path),
            "Committed marker must remain when Originals cleanup fails"
        )

        let recovered = try ICloudBackupManager.recoverIncompleteRestoreIfNeeded(in: container, using: fm)
        expect(recovered, "Launch recovery must finish cleaning up committed rollback")
        expect(isAllRestored(in: container), "Committed restore must stay restored on launch recovery")
        expect(!fm.fileExists(atPath: rollbackURL.path), "Rollback folder must be removed after committed cleanup")
    }

    private static func killAtEverySwapStepRecoversCleanlyAndIdempotently() throws {
        let fm = FileManager.default
        let probeRoot = try makeTempDir("kill-swap-probe")
        defer { try? fm.removeItem(at: probeRoot) }
        let (probeContainer, probeStaged) = try seedSwapFixture(in: probeRoot)
        let probeFM = CountingFileManager()
        try ICloudBackupManager.replaceContainerContents(from: probeStaged, to: probeContainer, using: probeFM)
        let totalOps = probeFM.operationCount

        var sawOriginalOutcome = false
        var sawRestoredOutcome = false
        for killOp in 1...totalOps {
            let root = try makeTempDir("kill-swap-\(killOp)")
            defer { try? fm.removeItem(at: root) }
            let (container, staged) = try seedSwapFixture(in: root)

            let exitCode = try runChild([
                CommandLine.arguments[0], "--kill-swap", staged.path, container.path, "\(killOp)"
            ])
            expect(exitCode == 42, "Child process must terminate at op \(killOp) (got \(exitCode))")

            ICloudBackupManager.removeStaleWorkingFiles(using: fm)
            _ = try ICloudBackupManager.recoverIncompleteRestoreIfNeeded(in: container, using: fm)
            let originalAfterFirst = isAllOriginal(in: container)
            let restoredAfterFirst = isAllRestored(in: container)
            expect(
                originalAfterFirst || restoredAfterFirst,
                "Kill at swap op \(killOp) must recover cleanly without losing scores or photos"
            )
            if originalAfterFirst { sawOriginalOutcome = true }
            if restoredAfterFirst { sawRestoredOutcome = true }
            expect(
                !fm.fileExists(atPath: ICloudBackupManager.restoreRollbackURL(in: container).path),
                "Rollback folder must be gone after recovery for kill op \(killOp)"
            )

            let second = try ICloudBackupManager.recoverIncompleteRestoreIfNeeded(in: container, using: fm)
            expect(!second, "Second recovery after kill op \(killOp) must be a no-op")
            expect(
                originalAfterFirst ? isAllOriginal(in: container) : isAllRestored(in: container),
                "Second recovery must preserve exact state for kill op \(killOp)"
            )
        }
        expect(sawOriginalOutcome && sawRestoredOutcome, "Kill sweep must cover both pre-commit rollback and post-commit completion")
    }

    private static func killAtEveryRecoveryStepRecoversCleanlyAndIdempotently() throws {
        let fm = FileManager.default
        let probeRoot = try makeTempDir("kill-recover-probe")
        defer { try? fm.removeItem(at: probeRoot) }
        let (probeContainer, probeStaged) = try seedSwapFixture(in: probeRoot)

        let swapProbeRoot = try makeTempDir("kill-recover-count")
        defer { try? fm.removeItem(at: swapProbeRoot) }
        let (countContainer, countStaged) = try seedSwapFixture(in: swapProbeRoot)
        let countFM = CountingFileManager()
        try ICloudBackupManager.replaceContainerContents(from: countStaged, to: countContainer, using: countFM)
        let killBeforeCommitOp = countFM.operationCount - 3

        let prepExit = try runChild([
            CommandLine.arguments[0], "--kill-swap", probeStaged.path, probeContainer.path, "\(killBeforeCommitOp)"
        ])
        expect(prepExit == 42, "Prep kill must stop before commit")
        let recoverProbeFM = CountingFileManager()
        try ICloudBackupManager.recoverIncompleteRestoreIfNeeded(in: probeContainer, using: recoverProbeFM)
        let totalRecoverOps = recoverProbeFM.operationCount
        expect(totalRecoverOps >= 6, "Recovery must perform at least 6 operations (got \(totalRecoverOps))")
        expect(isAllOriginal(in: probeContainer), "Probe recovery must restore all originals")

        for killOp in 1...totalRecoverOps {
            let root = try makeTempDir("kill-recover-\(killOp)")
            defer { try? fm.removeItem(at: root) }
            let (container, staged) = try seedSwapFixture(in: root)
            let swapExit = try runChild([
                CommandLine.arguments[0], "--kill-swap", staged.path, container.path, "\(killBeforeCommitOp)"
            ])
            expect(swapExit == 42, "Swap kill must succeed before recovery kill op \(killOp)")

            let recoverExit = try runChild([
                CommandLine.arguments[0], "--kill-recover", container.path, "\(killOp)"
            ])
            expect(recoverExit == 42, "Recovery child must terminate at op \(killOp) (got \(recoverExit))")

            let recovered = try ICloudBackupManager.recoverIncompleteRestoreIfNeeded(in: container, using: fm)
            expect(recovered, "Follow-up recovery after kill at recovery op \(killOp) must run")
            expect(isAllOriginal(in: container), "All original scores and photos must be back after kill at recovery op \(killOp)")
            expect(
                !fm.fileExists(atPath: ICloudBackupManager.restoreRollbackURL(in: container).path),
                "Rollback folder must be deleted after follow-up recovery for op \(killOp)"
            )

            let second = try ICloudBackupManager.recoverIncompleteRestoreIfNeeded(in: container, using: fm)
            expect(!second, "Second follow-up recovery must be a no-op")
            expect(isAllOriginal(in: container), "Originals must remain intact after second follow-up recovery")
        }
    }

    private static func killAfterCommitBeforeManifestSavePreservesMissingRemotePhotos() throws {
        let fm = FileManager.default
        let root = try makeTempDir("kill-after-commit-manifest")
        defer { try? fm.removeItem(at: root) }

        let container = root.appendingPathComponent("Container", isDirectory: true)
        try fm.createDirectory(at: container, withIntermediateDirectories: true)
        try Data("old-db".utf8).write(to: container.appendingPathComponent("PlayData.db"))

        let manifestURL = root.appendingPathComponent("manifest.json")
        ICloudBackupManager.saveImagesManifest(
            ["a.heic": "10:1", "b.heic": "10:1", "c.heic": "10:1"],
            to: manifestURL
        )

        let backupDataSource = root.appendingPathComponent("BackupDataSource", isDirectory: true)
        try fm.createDirectory(at: backupDataSource, withIntermediateDirectories: true)
        try Data("restored-db".utf8).write(to: backupDataSource.appendingPathComponent("PlayData.db"))

        let backupFolder = root.appendingPathComponent("Backup", isDirectory: true)
        let remoteImages = backupFolder.appendingPathComponent("Images", isDirectory: true)
        try fm.createDirectory(at: remoteImages, withIntermediateDirectories: true)
        try ZipArchive.zip(
            directoryAt: backupDataSource,
            to: backupFolder.appendingPathComponent(ICloudBackupManager.dataArchiveName),
            rootName: ICloudBackupManager.archiveRootName
        ) { _ in true }
        try Data("remote-a".utf8).write(to: remoteImages.appendingPathComponent("a.heic"))
        try Data("remote-b".utf8).write(to: remoteImages.appendingPathComponent("b.heic"))
        try Data("remote-c".utf8).write(to: remoteImages.appendingPathComponent("c.heic"))

        let exitCode = try runChild([
            CommandLine.arguments[0], "--kill-after-commit", backupFolder.path, container.path, manifestURL.path
        ])
        expect(exitCode == 42, "Child must be killed right after commit before manifest save (got \(exitCode))")

        let rollbackURL = ICloudBackupManager.restoreRollbackURL(in: container)
        expect(
            fm.fileExists(atPath: rollbackURL.appendingPathComponent("committed").path),
            "Committed marker must exist at kill point"
        )
        let staleManifest = try JSONDecoder().decode([String: String].self, from: Data(contentsOf: manifestURL))
        expect(staleManifest["b.heic"] != nil, "Pre-kill stale manifest must still reference b.heic")

        let recovered = try ICloudBackupManager.recoverIncompleteRestoreIfNeeded(
            in: container,
            manifestURL: manifestURL,
            using: fm
        )
        expect(recovered, "Launch recovery must finalize committed manifest update")
        expect(!fm.fileExists(atPath: rollbackURL.path), "Rollback folder must be cleaned up after launch recovery")

        let recoveredManifest = try JSONDecoder().decode([String: String].self, from: Data(contentsOf: manifestURL))
        expect(Set(recoveredManifest.keys) == ["a.heic", "c.heic"], "Recovered manifest must exclude missing photo b.heic")

        let localImages = container.appendingPathComponent("Sessions/Images", isDirectory: true)
        _ = try ICloudBackupManager.syncSessionImages(
            to: backupFolder,
            using: fm,
            sourceURL: localImages,
            manifestURL: manifestURL,
            referencedImageNames: ["a.heic", "b.heic", "c.heic"]
        )
        expect(
            try String(contentsOf: remoteImages.appendingPathComponent("b.heic"), encoding: .utf8) == "remote-b",
            "Next backup after post-commit kill must not delete missing photo b.heic from iCloud"
        )
    }

    private static func restoreMergesLegacyAndPerFileSessionImages() async throws {
        let fm = FileManager.default
        let root = try makeTempDir("restore-merge")
        defer { try? fm.removeItem(at: root) }

        let container = root.appendingPathComponent("Container", isDirectory: true)
        try fm.createDirectory(at: container, withIntermediateDirectories: true)
        try Data("old-db".utf8).write(to: container.appendingPathComponent("PlayData.db"))
        try Data("stale-wal".utf8).write(to: container.appendingPathComponent("PlayData.db-wal"))

        let backupDataSource = root.appendingPathComponent("DataSource", isDirectory: true)
        try fm.createDirectory(at: backupDataSource, withIntermediateDirectories: true)
        try Data("new-db".utf8).write(to: backupDataSource.appendingPathComponent("PlayData.db"))

        let legacySource = root.appendingPathComponent("LegacyImages", isDirectory: true)
        try fm.createDirectory(at: legacySource, withIntermediateDirectories: true)
        try Data("legacy-only".utf8).write(to: legacySource.appendingPathComponent("legacy.jpg"))
        try Data("old-shared".utf8).write(to: legacySource.appendingPathComponent("shared.jpg"))

        let backupFolder = root.appendingPathComponent("Backup", isDirectory: true)
        let remoteImages = backupFolder.appendingPathComponent("Images", isDirectory: true)
        try fm.createDirectory(at: remoteImages, withIntermediateDirectories: true)
        try ZipArchive.zip(
            directoryAt: backupDataSource,
            to: backupFolder.appendingPathComponent(ICloudBackupManager.dataArchiveName),
            rootName: ICloudBackupManager.archiveRootName
        ) { _ in true }
        try ZipArchive.zip(
            directoryAt: legacySource,
            to: backupFolder.appendingPathComponent(ICloudBackupManager.imagesArchiveName),
            rootName: "Images"
        ) { _ in true }
        try Data("new-shared".utf8).write(to: remoteImages.appendingPathComponent("shared.jpg"))
        try Data("new-only".utf8).write(to: remoteImages.appendingPathComponent("new.jpg"))

        let manifestURL = root.appendingPathComponent("manifest.json")
        try await ICloudBackupManager.restore(
            from: backupFolder,
            to: container,
            manifestURL: manifestURL,
            using: fm,
            ensureDownloaded: { _, _ in true }
        )

        expect(try String(contentsOf: container.appendingPathComponent("PlayData.db"), encoding: .utf8) == "new-db", "PlayData.db must be restored")
        expect(!fm.fileExists(atPath: container.appendingPathComponent("PlayData.db-wal").path), "Stale WAL sidecar must be removed on restore")
        let restoredImages = container.appendingPathComponent("Sessions/Images", isDirectory: true)
        expect(try String(contentsOf: restoredImages.appendingPathComponent("legacy.jpg"), encoding: .utf8) == "legacy-only", "Legacy-only image must be restored")
        expect(try String(contentsOf: restoredImages.appendingPathComponent("shared.jpg"), encoding: .utf8) == "new-shared", "Per-file image must override legacy image")
        expect(try String(contentsOf: restoredImages.appendingPathComponent("new.jpg"), encoding: .utf8) == "new-only", "New image must be restored")
        let manifest = try JSONDecoder().decode([String: String].self, from: Data(contentsOf: manifestURL))
        expect(Set(manifest.keys) == ["legacy.jpg", "shared.jpg", "new.jpg"], "Restored manifest must track all restored images")
    }

    private static func restoreWithoutPhotosKeepsLocalPhotosAndEnsuresDirectoryExists() async throws {
        let fm = FileManager.default
        let root = try makeTempDir("restore-no-photos")
        defer { try? fm.removeItem(at: root) }

        let container = root.appendingPathComponent("Container", isDirectory: true)
        let localImages = container.appendingPathComponent("Sessions/Images", isDirectory: true)
        try fm.createDirectory(at: localImages, withIntermediateDirectories: true)
        try Data("old-db".utf8).write(to: container.appendingPathComponent("PlayData.db"))
        try Data("local-photo".utf8).write(to: localImages.appendingPathComponent("local.heic"))

        let backupDataSource = root.appendingPathComponent("DataSource", isDirectory: true)
        try fm.createDirectory(
            at: backupDataSource.appendingPathComponent("Sessions", isDirectory: true),
            withIntermediateDirectories: true
        )
        try Data("new-db".utf8).write(to: backupDataSource.appendingPathComponent("PlayData.db"))

        let backupFolder = root.appendingPathComponent("Backup", isDirectory: true)
        try fm.createDirectory(at: backupFolder, withIntermediateDirectories: true)
        try ZipArchive.zip(
            directoryAt: backupDataSource,
            to: backupFolder.appendingPathComponent(ICloudBackupManager.dataArchiveName),
            rootName: ICloudBackupManager.archiveRootName
        ) { _ in true }

        let manifestURL = root.appendingPathComponent("manifest.json")
        try await ICloudBackupManager.restore(
            from: backupFolder,
            to: container,
            manifestURL: manifestURL,
            using: fm,
            ensureDownloaded: { _, _ in true }
        )

        expect(try String(contentsOf: container.appendingPathComponent("PlayData.db"), encoding: .utf8) == "new-db", "PlayData.db must be restored")
        expect(fm.fileExists(atPath: localImages.path), "Sessions/Images directory must exist after photo-free restore")
        expect(
            try String(contentsOf: localImages.appendingPathComponent("local.heic"), encoding: .utf8) == "local-photo",
            "Local photo must remain intact when restoring a backup without photos"
        )

        let freshContainer = root.appendingPathComponent("FreshContainer", isDirectory: true)
        try fm.createDirectory(at: freshContainer, withIntermediateDirectories: true)
        try await ICloudBackupManager.restore(
            from: backupFolder,
            to: freshContainer,
            manifestURL: root.appendingPathComponent("manifest-fresh.json"),
            using: fm,
            ensureDownloaded: { _, _ in true }
        )
        let freshImages = freshContainer.appendingPathComponent("Sessions/Images", isDirectory: true)
        var isDir: ObjCBool = false
        expect(
            fm.fileExists(atPath: freshImages.path, isDirectory: &isDir) && isDir.boolValue,
            "Sessions/Images directory must be created even when neither device nor backup had photos"
        )
    }

    private static func sessionImageStoreRecreatesMissingDirectoryOnWrite() throws {
        let fm = FileManager.default
        let root = try makeTempDir("image-store-recreate")
        defer { try? fm.removeItem(at: root) }

        let sessionsDir = root.appendingPathComponent("Sessions", isDirectory: true)
        let imagesDir = sessionsDir.appendingPathComponent("Images", isDirectory: true)
        let store = IIDXSessionImageStore(directory: imagesDir)

        try fm.removeItem(at: sessionsDir)
        expect(!fm.fileExists(atPath: imagesDir.path), "Precondition: Sessions/Images must be missing")

        let dataFilename = store.write(Data("raw-photo".utf8), id: "from-data")
        expect(dataFilename == "from-data.heic", "write(Data) must succeed after Sessions/Images is deleted")
        expect(
            try String(contentsOf: imagesDir.appendingPathComponent("from-data.heic"), encoding: .utf8) == "raw-photo",
            "write(Data) must recreate Sessions/Images and save the photo"
        )

        try fm.removeItem(at: sessionsDir)
        expect(!fm.fileExists(atPath: imagesDir.path), "Precondition: Sessions/Images must be missing before CGImage write")

        let colorSpace = CGColorSpaceCreateDeviceRGB()
        var pixel: [UInt8] = [255, 0, 0, 255]
        let cgImage = pixel.withUnsafeMutableBytes { ptr -> CGImage in
            let context = CGContext(
                data: ptr.baseAddress,
                width: 1,
                height: 1,
                bitsPerComponent: 8,
                bytesPerRow: 4,
                space: colorSpace,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )!
            return context.makeImage()!
        }

        let imageFilename = store.write(cgImage, id: "from-cgimage")
        expect(imageFilename == "from-cgimage.heic", "write(CGImage) must succeed after Sessions/Images is deleted")
        let savedData = try Data(contentsOf: imagesDir.appendingPathComponent("from-cgimage.heic"))
        expect(!savedData.isEmpty, "write(CGImage) must recreate Sessions/Images and save encoded data")
    }

    private static func expect(_ condition: Bool, _ message: String) {
        guard !condition else { return }
        print("FAILED: \(message)")
        exit(1)
    }
}
