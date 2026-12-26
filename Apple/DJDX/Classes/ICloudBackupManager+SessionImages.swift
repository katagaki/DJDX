import Foundation

extension ICloudBackupManager {

    // MARK: Session Images

    static let imagesFolderName = "Images"

    static var imagesManifestURL: URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("ICloudBackupImagesManifest.json")
    }

    static func syncSessionImages(
        to backupFolder: URL,
        using fileManager: FileManager,
        sourceURL: URL = sessionImagesURL,
        manifestURL: URL? = imagesManifestURL
    ) throws -> Int {
        guard fileManager.fileExists(atPath: sourceURL.path) else { return 0 }
        let destination = backupFolder.appendingPathComponent(imagesFolderName, isDirectory: true)
        try fileManager.createDirectory(at: destination, withIntermediateDirectories: true)

        let local = try imageSignatures(at: sourceURL, using: fileManager)
        var manifest = loadImagesManifest(from: manifestURL)
        let deletedNames = Set(manifest.keys).subtracting(local.keys)
        defer { saveImagesManifest(manifest, to: manifestURL) }

        var changes = 0
        for (name, signature) in local where manifest[name] != signature {
            try Task.checkCancellation()
            let target = destination.appendingPathComponent(name)
            if fileManager.fileExists(atPath: target.path) {
                try fileManager.removeItem(at: target)
            }
            try fileManager.copyItem(at: sourceURL.appendingPathComponent(name), to: target)
            manifest[name] = signature
            changes += 1
        }

        let remoteItems = try fileManager.contentsOfDirectory(
            at: destination, includingPropertiesForKeys: nil
        )
        var remoteNames: Set<String> = []
        for item in remoteItems {
            guard let name = cloudItemName(item.lastPathComponent) else { continue }
            if deletedNames.contains(name) {
                try fileManager.removeItem(at: item)
                manifest.removeValue(forKey: name)
                changes += 1
            } else {
                remoteNames.insert(name)
            }
        }
        for name in deletedNames where !remoteNames.contains(name) {
            manifest.removeValue(forKey: name)
        }

        removeLegacyImagesArchiveIfMigrated(
            in: backupFolder,
            remoteImageNames: remoteNames,
            using: fileManager
        )
        UserDefaults.standard.removeObject(forKey: imagesManifestKey)
        return changes
    }

    private static func removeLegacyImagesArchiveIfMigrated(
        in backupFolder: URL,
        remoteImageNames: Set<String>,
        using fileManager: FileManager
    ) {
        let legacyArchiveURL = backupFolder.appendingPathComponent(imagesArchiveName)
        guard fileManager.fileExists(atPath: legacyArchiveURL.path),
              isFullyDownloaded(legacyArchiveURL),
              let legacyNames = try? ZipArchive.entryFileNames(in: legacyArchiveURL),
              legacyNames.isSubset(of: remoteImageNames) else {
            return
        }
        try? fileManager.removeItem(at: legacyArchiveURL)
    }

    static func stageSessionImages(
        from backupFolder: URL,
        to stagedContainerURL: URL,
        existingContainerURL: URL? = nil,
        using fileManager: FileManager,
        ensureDownloaded: @escaping @Sendable (URL, TimeInterval) async -> Bool = ensureDownloaded
    ) async throws -> [String: String] {
        let stagedSessionsURL = stagedContainerURL.appendingPathComponent("Sessions", isDirectory: true)
        let destination = stagedSessionsURL.appendingPathComponent("Images", isDirectory: true)

        let backupItems = try fileManager.contentsOfDirectory(
            at: backupFolder, includingPropertiesForKeys: nil
        )
        let hasLegacyArchive = backupItems.contains {
            cloudItemName($0.lastPathComponent) == imagesArchiveName
        }

        let folder = backupFolder.appendingPathComponent(imagesFolderName, isDirectory: true)
        let remoteNames: [String]
        if fileManager.fileExists(atPath: folder.path) {
            let folderItems = try fileManager.contentsOfDirectory(
                at: folder, includingPropertiesForKeys: nil
            )
            remoteNames = Array(Set(folderItems.compactMap { cloudItemName($0.lastPathComponent) })).sorted()
        } else {
            remoteNames = []
        }

        guard hasLegacyArchive || !remoteNames.isEmpty else {
            try preserveExistingSessionImagesForPhotoFreeBackup(
                stagedSessionsURL: stagedSessionsURL,
                existingContainerURL: existingContainerURL,
                using: fileManager
            )
            return [:]
        }

        if hasLegacyArchive {
            try await restoreLegacyImagesArchive(
                from: backupFolder,
                to: destination,
                using: fileManager,
                ensureDownloaded: ensureDownloaded
            )
        }

        if !remoteNames.isEmpty {
            try fileManager.createDirectory(at: destination, withIntermediateDirectories: true)
            for name in remoteNames {
                try? fileManager.startDownloadingUbiquitousItem(at: folder.appendingPathComponent(name))
            }
            let deadline = Date.now.addingTimeInterval(1800.0)
            for name in remoteNames {
                try Task.checkCancellation()
                let source = folder.appendingPathComponent(name)
                guard await ensureDownloaded(source, max(1.0, deadline.timeIntervalSinceNow)) else {
                    throw BackupError.downloadTimedOut
                }
                let target = destination.appendingPathComponent(name)
                if fileManager.fileExists(atPath: target.path) {
                    try fileManager.removeItem(at: target)
                }
                try fileManager.copyItem(at: source, to: target)
            }
        }

        guard fileManager.fileExists(atPath: destination.path) else { return [:] }
        return try imageSignatures(at: destination, using: fileManager)
    }

    private static func preserveExistingSessionImagesForPhotoFreeBackup(
        stagedSessionsURL: URL,
        existingContainerURL: URL?,
        using fileManager: FileManager
    ) throws {
        guard fileManager.fileExists(atPath: stagedSessionsURL.path) else { return }
        let stagedEntries = try fileManager.contentsOfDirectory(
            at: stagedSessionsURL, includingPropertiesForKeys: [.isDirectoryKey], options: .skipsHiddenFiles
        )
        let hasOnlyEmptyImages: Bool
        if stagedEntries.isEmpty {
            hasOnlyEmptyImages = true
        } else if stagedEntries.count == 1,
                  stagedEntries[0].lastPathComponent == imagesFolderName,
                  (try? stagedEntries[0].resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true,
                  (try? fileManager.contentsOfDirectory(
                    at: stagedEntries[0], includingPropertiesForKeys: nil, options: .skipsHiddenFiles
                  ).isEmpty) == true {
            hasOnlyEmptyImages = true
        } else {
            hasOnlyEmptyImages = false
        }

        if hasOnlyEmptyImages {
            try fileManager.removeItem(at: stagedSessionsURL)
            return
        }

        let destination = stagedSessionsURL.appendingPathComponent(imagesFolderName, isDirectory: true)
        try fileManager.createDirectory(at: destination, withIntermediateDirectories: true)
        guard let existingContainerURL else { return }
        let existingImagesURL = existingContainerURL
            .appendingPathComponent("Sessions", isDirectory: true)
            .appendingPathComponent(imagesFolderName, isDirectory: true)
        guard fileManager.fileExists(atPath: existingImagesURL.path) else { return }
        for item in try fileManager.contentsOfDirectory(
            at: existingImagesURL, includingPropertiesForKeys: nil, options: .skipsHiddenFiles
        ) {
            let target = destination.appendingPathComponent(item.lastPathComponent)
            if !fileManager.fileExists(atPath: target.path) {
                try fileManager.copyItem(at: item, to: target)
            }
        }
    }

    private static func restoreLegacyImagesArchive(
        from backupFolder: URL,
        to destination: URL,
        using fileManager: FileManager,
        ensureDownloaded: @escaping @Sendable (URL, TimeInterval) async -> Bool
    ) async throws {
        let archiveURL = backupFolder.appendingPathComponent(imagesArchiveName)
        guard await ensureDownloaded(archiveURL, 600.0) else {
            throw BackupError.downloadTimedOut
        }

        let extractionURL = fileManager.temporaryDirectory
            .appendingPathComponent("DJDXRestore-\(UUID().uuidString)", isDirectory: true)
        defer { try? fileManager.removeItem(at: extractionURL) }
        try ZipArchive.unzip(fileAt: archiveURL, to: extractionURL)

        try fileManager.createDirectory(at: destination, withIntermediateDirectories: true)
        let root = try unwrappedRoot(of: extractionURL, using: fileManager)
        for item in try fileManager.contentsOfDirectory(
            at: root, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]
        ) {
            let target = destination.appendingPathComponent(item.lastPathComponent)
            if fileManager.fileExists(atPath: target.path) {
                try fileManager.removeItem(at: target)
            }
            try fileManager.moveItem(at: item, to: target)
        }
    }

    // MARK: Manifest

    private static func imageSignatures(at directory: URL, using fileManager: FileManager) throws -> [String: String] {
        let keys: [URLResourceKey] = [.isRegularFileKey, .fileSizeKey, .contentModificationDateKey]
        let items = try fileManager.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles]
        )
        var signatures: [String: String] = [:]
        for item in items {
            let values = try item.resourceValues(forKeys: Set(keys))
            guard values.isRegularFile == true else { continue }
            guard let size = values.fileSize,
                  let modified = values.contentModificationDate else {
                throw BackupError.imageMetadataUnavailable
            }
            signatures[item.lastPathComponent] = "\(size):\(Int(modified.timeIntervalSince1970))"
        }
        return signatures
    }

    private static func cloudItemName(_ fileName: String) -> String? {
        if fileName.hasPrefix("."), fileName.hasSuffix(".icloud") {
            return String(fileName.dropFirst().dropLast(".icloud".count))
        }
        return fileName.hasPrefix(".") ? nil : fileName
    }

    private static func loadImagesManifest(from manifestURL: URL?) -> [String: String] {
        guard let url = manifestURL,
              let data = try? Data(contentsOf: url),
              let manifest = try? JSONDecoder().decode([String: String].self, from: data) else {
            return [:]
        }
        return manifest
    }

    static func saveImagesManifest(_ manifest: [String: String], to manifestURL: URL?) {
        guard let url = manifestURL,
              let data = try? JSONEncoder().encode(manifest) else { return }
        try? FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true
        )
        try? data.write(to: url, options: .atomic)
    }

    static func unwrappedRoot(of extractionURL: URL, using fileManager: FileManager) throws -> URL {
        let items = try fileManager.contentsOfDirectory(
            at: extractionURL, includingPropertiesForKeys: [.isDirectoryKey]
        )
        if items.count == 1,
           (try? items[0].resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true {
            return items[0]
        }
        return extractionURL
    }
}
