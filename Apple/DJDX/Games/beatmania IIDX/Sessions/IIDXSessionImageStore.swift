import Foundation
import ImageIO
import UIKit
import UniformTypeIdentifiers

final class IIDXSessionImageStore: @unchecked Sendable {
    static let shared = IIDXSessionImageStore()

    static let maxDimension: Int = 2048
    static let compressionQuality: Double = 0.8

    private let directory: URL
    private let lock = NSLock()
    private var inFlightImages: [String: UIImage] = [:]

    init(directory: URL) {
        self.directory = directory
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    private convenience init() {
        self.init(
            directory: SharedContainer.containerURL
                .appendingPathComponent("Sessions", isDirectory: true)
                .appendingPathComponent("Images", isDirectory: true)
        )
    }

    static func filename(for id: String) -> String {
        "\(id).heic"
    }

    func url(for filename: String) -> URL {
        directory.appendingPathComponent(filename)
    }

    func stageInFlight(_ image: CGImage, filename: String) {
        let uiImage = UIImage(cgImage: image)
        lock.lock()
        inFlightImages[filename] = uiImage
        lock.unlock()
    }

    private func clearInFlight(filename: String) {
        lock.lock()
        inFlightImages.removeValue(forKey: filename)
        lock.unlock()
    }

    @discardableResult
    func write(_ imageData: Data, id: String) -> String? {
        let filename = Self.filename(for: id)
        let encoded = Self.encode(imageData) ?? imageData
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try encoded.write(to: url(for: filename), options: .atomic)
            clearInFlight(filename: filename)
            return filename
        } catch {
            debugPrint("Failed to write session image: \(error)")
            return nil
        }
    }

    @discardableResult
    func write(_ image: CGImage, id: String, fallbackData: Data? = nil) -> String? {
        let filename = Self.filename(for: id)
        guard let encoded = Self.encode(image) ?? fallbackData else { return nil }
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try encoded.write(to: url(for: filename), options: .atomic)
            clearInFlight(filename: filename)
            return filename
        } catch {
            debugPrint("Failed to write session image: \(error)")
            return nil
        }
    }

    static func decodeUpright(_ imageData: Data, maxDimension: Int = maxDimension) -> CGImage? {
        IIDXResultReader.uprightCGImage(from: imageData, maxDimension: CGFloat(maxDimension))
    }

    static func encode(
        _ image: CGImage,
        compressionQuality: Double = compressionQuality
    ) -> Data? {
        let output = NSMutableData()
        let type = (UTType.heic.identifier as CFString)
        guard let destination = CGImageDestinationCreateWithData(output, type, 1, nil) else { return nil }
        CGImageDestinationAddImage(destination, image, [
            kCGImageDestinationLossyCompressionQuality: compressionQuality
        ] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return output as Data
    }

    static func encode(
        _ imageData: Data,
        maxDimension: Int = maxDimension,
        compressionQuality: Double = compressionQuality
    ) -> Data? {
        guard let image = decodeUpright(imageData, maxDimension: maxDimension) else { return nil }
        return encode(image, compressionQuality: compressionQuality)
    }

    func data(for filename: String) -> Data? {
        try? Data(contentsOf: url(for: filename))
    }

    func image(for filename: String) -> UIImage? {
        if let data = data(for: filename), let image = UIImage(data: data) {
            return image
        }
        lock.lock()
        let fallback = inFlightImages[filename]
        lock.unlock()
        return fallback
    }

    func delete(filename: String) {
        clearInFlight(filename: filename)
        try? FileManager.default.removeItem(at: url(for: filename))
        let id = (filename as NSString).deletingPathExtension
        try? FileManager.default.removeItem(at: ocrJSONURL(id: id))
    }

    private func ocrJSONURL(id: String) -> URL {
        directory.appendingPathComponent("\(id).ocr.json")
    }
}
