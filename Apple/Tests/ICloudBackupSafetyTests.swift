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

actor IIDXSessionCaptureProcessor {
    static let shared = IIDXSessionCaptureProcessor()
    func invalidateSongCandidates() {}
}

actor SDVXSessionCaptureProcessor {
    static let shared = SDVXSessionCaptureProcessor()
    func invalidateSongCandidates() {}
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
        try syncAbortsOnLocalEnumerationErrorWithoutDeletingRemote()
        try syncRetainsLegacyArchiveUntilAllEntriesAreMigrated()
        try await restoreDownloadFailureLeavesOriginalFilesAndManifestIntact()
        try replaceContainerContentsRollsBackOnMidCommitFailure()
        try await restoreMergesLegacyAndPerFileSessionImages()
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

    private static func restoreDownloadFailureLeavesOriginalFilesAndManifestIntact() async throws {
        let fm = FileManager.default
        let root = try makeTempDir("restore-timeout")
        defer { try? fm.removeItem(at: root) }

        let container = root.appendingPathComponent("Container", isDirectory: true)
        try fm.createDirectory(at: container, withIntermediateDirectories: true)
        try Data("original-db".utf8).write(to: container.appendingPathComponent("PlayData.db"))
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
        try Data("img1".utf8).write(to: remoteImages.appendingPathComponent("img1.jpg"))
        try Data("img2".utf8).write(to: remoteImages.appendingPathComponent("img2.jpg"))

        var timedOut = false
        do {
            try await ICloudBackupManager.restore(
                from: backupFolder,
                to: container,
                manifestURL: manifestURL,
                using: fm,
                ensureDownloaded: { url, _ in url.lastPathComponent != "img2.jpg" }
            )
        } catch ICloudBackupManager.BackupError.downloadTimedOut {
            timedOut = true
        }

        expect(timedOut, "Restore must fail with downloadTimedOut when an image fails to download")
        let dbData = try Data(contentsOf: container.appendingPathComponent("PlayData.db"))
        expect(String(data: dbData, encoding: .utf8) == "original-db", "Original PlayData.db must not be overwritten on download timeout")
        let savedManifest = try JSONDecoder().decode([String: String].self, from: Data(contentsOf: manifestURL))
        expect(savedManifest == ["existing.jpg": "1:1"], "Manifest must remain untouched on failed restore")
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

    private static func expect(_ condition: Bool, _ message: String) {
        guard !condition else { return }
        print("FAILED: \(message)")
        exit(1)
    }
}
