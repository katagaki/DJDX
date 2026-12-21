import CoreGraphics
import CoreML
import Vision

enum IIDXDigitRecognizer {

    static let tightLabels: Set<String> = [
        "score_now", "score_prev", "score_delta", "miss_count_now", "notes_count",
        "judge_pgreat", "judge_great", "judge_good", "judge_bad", "judge_poor"
    ]

    static let modelName = "IIDXDigitsDetector"
    static let confidenceThreshold: Float = 0.25

    nonisolated(unsafe) private static let vnModel: VNCoreMLModel? = {
        guard let url = Bundle.main.url(forResource: modelName, withExtension: "mlmodelc") else { return nil }
        let configuration = MLModelConfiguration()
        configuration.computeUnits = .all
        guard let model = try? MLModel(contentsOf: url, configuration: configuration) else { return nil }
        return try? VNCoreMLModel(for: model)
    }()

    static var isAvailable: Bool { vnModel != nil }

    static func recognize(cgImage: CGImage) async -> Int? {
        guard let vnModel else { return nil }
        let candidates = ((try? await run(vnModel: vnModel, image: cgImage)) ?? [])
            .filter { $0.confidence >= confidenceThreshold && $0.identifier.count == 1 && Int($0.identifier) != nil }
            .sorted { $0.confidence > $1.confidence }
        var selected: [DigitBox] = []
        for candidate in candidates {
            let overlaps = selected.contains {
                $0.box.intersection(candidate.box).width > min($0.box.width, candidate.box.width) * 0.55
            }
            if !overlaps { selected.append(candidate) }
        }
        let digits = selected.sorted { $0.box.midX < $1.box.midX }
            .map(\.identifier)
        guard !digits.isEmpty else { return nil }
        return Int(digits.joined())
    }

    private struct DigitBox: Sendable {
        let identifier: String
        let confidence: Float
        let box: CGRect
    }

    private static func run(vnModel: VNCoreMLModel, image: CGImage) async throws -> [DigitBox] {
        let request = VNCoreMLRequest(model: vnModel)
        request.imageCropAndScaleOption = .scaleFit
        try VNImageRequestHandler(cgImage: image).perform([request])
        return (request.results as? [VNRecognizedObjectObservation] ?? []).compactMap { observation in
            guard let label = observation.labels.first else { return nil }
            return DigitBox(identifier: label.identifier, confidence: label.confidence, box: observation.boundingBox)
        }
    }
}
