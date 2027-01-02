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

    @discardableResult
    func write(_ imageData: Data, id: String) -> String? {
        let encoded = Self.encode(imageData) ?? imageData
        return lock.withLock { writeEncoded(encoded, filename: Self.filename(for: id)) }
    }

    @discardableResult
    func write(_ image: CGImage, id: String, fallbackData: Data? = nil) -> String? {
        guard let encoded = Self.encode(image) ?? fallbackData else { return nil }
        return lock.withLock { writeEncoded(encoded, filename: Self.filename(for: id)) }
    }

    private func validFilename(_ filename: String) -> Bool {
        !filename.isEmpty && filename != "." && filename != ".." && filename == (filename as NSString).lastPathComponent
    }

    private func writeEncoded(_ encoded: Data, filename: String) -> String? {
        guard validFilename(filename) else { return nil }
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try encoded.write(to: url(for: filename), options: .atomic)
            inFlightImages.removeValue(forKey: filename)
            return filename
        } catch {
            debugPrint("Failed to write session image: \(error)")
            return nil
        }
    }

    func replace(_ data: Data, filename: String, ifUnchanged original: Data?) -> UIImage? {
        guard validFilename(filename), let image = UIImage(data: data) else { return nil }
        return lock.withLock {
            if let original {
                guard self.data(for: filename) == original else { return nil }
            } else if FileManager.default.fileExists(atPath: url(for: filename).path) {
                return nil
            }
            guard writeEncoded(data, filename: filename) != nil else { return nil }
            try? FileManager.default.removeItem(at: ocrJSONURL(id: (filename as NSString).deletingPathExtension))
            return image
        }
    }

    enum Rotation: Int {
        case left = 1, upsideDown, right
    }

    static func rotated(_ data: Data, by rotation: Rotation) -> Data? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let type = CGImageSourceGetType(source),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] else {
            return nil
        }
        let value = properties[kCGImagePropertyOrientation] as? UInt32 ?? 1
        let orientation = CGImagePropertyOrientation(rawValue: value) ?? .up
        let normal: [CGImagePropertyOrientation] = [.up, .left, .down, .right]
        let mirrored: [CGImagePropertyOrientation] = [.upMirrored, .leftMirrored, .downMirrored, .rightMirrored]
        let cycle = normal.contains(orientation) ? normal : mirrored
        guard let index = cycle.firstIndex(of: orientation) else { return nil }
        let output = NSMutableData()
        let options = [kCGImageDestinationOrientation: cycle[(index + rotation.rawValue) % 4].rawValue] as CFDictionary
        guard let destination = CGImageDestinationCreateWithData(output, type, 1, nil),
              CGImageDestinationCopyImageSource(destination, source, options, nil) else { return nil }
        return output as Data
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
        guard validFilename(filename) else { return nil }
        return try? Data(contentsOf: url(for: filename))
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
        guard validFilename(filename) else { return }
        lock.withLock {
            inFlightImages.removeValue(forKey: filename)
            try? FileManager.default.removeItem(at: url(for: filename))
            try? FileManager.default.removeItem(at: ocrJSONURL(id: (filename as NSString).deletingPathExtension))
        }
    }

    private func ocrJSONURL(id: String) -> URL {
        directory.appendingPathComponent("\(id).ocr.json")
    }
}
