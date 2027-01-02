import Foundation
import ImageIO
import UIKit

enum SharedContainer {
    static let containerURL = FileManager.default.temporaryDirectory
        .appendingPathComponent("DJDXImages-\(UUID().uuidString)", isDirectory: true)
}

@main
struct SessionImageTests {
    private static let store = IIDXSessionImageStore(directory: SharedContainer.containerURL)
    private static let filename = "play.heic"
    private static let fields = ["score_now", "song_title", "difficulty_label", "judge_pgreat", "judge_great"]
        .map { DetectedRegion(label: $0, text: "123", box: .zero, confidence: 0.9) }

    static func main() async throws {
        let original = IIDXSessionImageStore.encode(marker())!
        defer { try? FileManager.default.removeItem(at: SharedContainer.containerURL) }
        checkMirroredPhoto()
        try await checkOrientations(original)
        try await checkUncertainResults(original)
        try await checkReplacement(original)
        print("Session image tests passed")
    }

    private static func marker() -> CGImage {
        let context = CGContext(data: nil, width: 96, height: 64, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpaceCreateDeviceRGB(),
                                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        context.setFillColor(gray: 0, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: 96, height: 64))
        context.setFillColor(gray: 1, alpha: 1)
        context.fill(CGRect(x: 0, y: 32, width: 48, height: 32))
        return context.makeImage()!
    }

    private static func markedCorner(_ image: CGImage) -> Int {
        let context = CGContext(data: nil, width: 2, height: 2, bitsPerComponent: 8, bytesPerRow: 2,
                                space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0)!
        context.interpolationQuality = .none
        context.draw(image, in: CGRect(x: 0, y: 0, width: 2, height: 2))
        let pixels = context.data!.assumingMemoryBound(to: UInt8.self)
        return (0..<4).max { pixels[$0] < pixels[$1] }!
    }

    private static func checkMirroredPhoto() {
        let source = UIImage(cgImage: marker(), scale: 1, orientation: .upMirrored)
        var photo = source.jpegData(compressionQuality: 0.9)!
        for corner in [1, 0, 2, 3, 1] {
            precondition(markedCorner(IIDXSessionImageStore.decodeUpright(photo)!) == corner)
            photo = IIDXSessionImageStore.rotated(photo, by: .left)!
        }
    }

    private static func checkOrientations(_ original: Data) async throws {
        var photo = original
        for (index, corner) in [0, 2, 3, 1, 0].enumerated() {
            let image = IIDXSessionImageStore.decodeUpright(photo)!
            precondition(markedCorner(image) == corner)
            precondition(image.width == (index.isMultiple(of: 2) ? 96 : 64))
            let previous = store.data(for: filename)
            precondition(store.replace(photo, filename: filename, ifUnchanged: previous) != nil)
            let request = SessionImageRecognition(image: index.isMultiple(of: 2) ? image : nil)
            let result = try await request.read(filename: filename, store: store) { candidate in
                markedCorner(candidate) == 0 ? fields : []
            }
            precondition(result.count == fields.count)
            let saved = store.data(for: filename)!
            precondition(markedCorner(IIDXSessionImageStore.decodeUpright(saved)!) == 0)
            precondition(store.image(for: filename)?.size == CGSize(width: 96, height: 64))
            if corner == 0 { precondition(saved == photo) }
            photo = IIDXSessionImageStore.rotated(photo, by: .left)!
        }
    }

    private static func checkUncertainResults(_ original: Data) async throws {
        let sideways = IIDXSessionImageStore.rotated(original, by: .right)!
        precondition(store.replace(sideways, filename: filename, ifUnchanged: store.data(for: filename)) != nil)
        let manual = SessionImageRecognition(allowsRotation: false)
        let result = try await manual.read(filename: filename, store: store) { candidate in
            precondition(markedCorner(candidate) == 1)
            return []
        }
        precondition(result.isEmpty && store.data(for: filename) == sideways)
        for weakResult in [[], Array(fields.dropFirst()), Array(repeating: fields[0], count: 5)] {
            let result = try await SessionImageRecognition().read(filename: filename, store: store) { candidate in
                markedCorner(candidate) == 0 ? weakResult : []
            }
            precondition(result.isEmpty && store.data(for: filename) == sideways)
        }
        let scored = try await SessionImageRecognition().read(filename: filename, store: store) { candidate in
            markedCorner(candidate) == 0 ? fields : [fields[0]]
        }
        precondition(scored.count == 1 && store.data(for: filename) == sideways)
    }

    private static func checkReplacement(_ original: Data) async throws {
        let previous = store.data(for: filename)!
        let sidecar = store.url(for: "play.ocr.json")
        try Data("{}".utf8).write(to: sidecar)
        precondition(store.replace(Data(), filename: filename, ifUnchanged: previous) == nil)
        precondition(store.data(for: filename) == previous && FileManager.default.fileExists(atPath: sidecar.path))
        let replacement = IIDXSessionImageStore.rotated(original, by: .upsideDown)!
        precondition(store.replace(replacement, filename: filename, ifUnchanged: nil) == nil)
        precondition(store.data(for: filename) == previous)
        let result = try await SessionImageRecognition().read(filename: filename, store: store) { candidate in
            guard markedCorner(candidate) == 0 else { return [] }
            precondition(store.replace(replacement, filename: filename, ifUnchanged: previous) != nil)
            return fields
        }
        precondition(result.isEmpty && store.data(for: filename) == replacement)
        precondition(!FileManager.default.fileExists(atPath: sidecar.path))
        store.delete(filename: filename)
        precondition(store.replace(original, filename: filename, ifUnchanged: replacement) == nil)
        precondition(store.replace(original, filename: filename, ifUnchanged: nil) != nil)
        precondition(store.data(for: filename) == original)
        precondition(store.replace(original, filename: "../outside.heic", ifUnchanged: nil) == nil)
    }
}
