import CoreGraphics
import Foundation

struct SessionImageRecognition: Sendable {
    var image: CGImage?
    var allowsRotation = true

    func read(
        filename: String,
        store: IIDXSessionImageStore = .shared,
        detect: @Sendable (CGImage) async throws -> [DetectedRegion]
    ) async throws -> [DetectedRegion] {
        let data = image == nil ? store.data(for: filename) : nil
        guard let image = image ?? data.flatMap({ IIDXSessionImageStore.decodeUpright($0) }) else {
            throw IIDXResultReaderError.invalidImage
        }
        let regions = try await detect(image)
        guard allowsRotation else { return regions }
        let detected = fieldLabels(in: regions)
        guard !detected.contains("score_now"), detected.count < 3,
              let original = data ?? store.data(for: filename) else { return regions }

        for rotation in [IIDXSessionImageStore.Rotation.left, .right, .upsideDown] {
            try Task.checkCancellation()
            guard let rotated = IIDXSessionImageStore.rotated(original, by: rotation),
                  let candidate = IIDXSessionImageStore.decodeUpright(rotated) else { continue }
            let result = try await detect(candidate)
            let labels = fieldLabels(in: result)
            guard labels.contains("score_now"), labels.count >= 5 else { continue }
            try Task.checkCancellation()
            guard store.replace(rotated, filename: filename, ifUnchanged: original) != nil else { return regions }
            return result
        }
        return regions
    }

    private func fieldLabels(in regions: [DetectedRegion]) -> Set<String> {
        Set(regions.filter { $0.confidence > 0 }.map(\.label))
    }
}
