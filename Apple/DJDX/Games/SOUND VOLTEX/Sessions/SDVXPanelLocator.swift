import CoreML
import Vision

enum SDVXPanelLocator {
    static let modelName = "SDVXResultDetector"
    private static let minimumConfidence: Float = 0.25

    nonisolated(unsafe) private static let vnModel: VNCoreMLModel? = {
        guard let url = Bundle.main.url(forResource: modelName, withExtension: "mlmodelc") else { return nil }
        let configuration = MLModelConfiguration()
        configuration.computeUnits = .all
        guard let model = try? MLModel(contentsOf: url, configuration: configuration) else { return nil }
        return try? VNCoreMLModel(for: model)
    }()

    static func prewarm(_ image: CGImage) {
        guard let vnModel else { return }
        let request = VNCoreMLRequest(model: vnModel)
        request.imageCropAndScaleOption = .scaleFit
        _ = try? VNImageRequestHandler(cgImage: image).perform([request])
    }

    static func align(_ image: CGImage) throws -> SDVXResultAlignment? {
        let full = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        guard let first = SDVXResultAligner.align(fields: try detect(in: image, area: full),
                                                  imageSize: full.size) else { return nil }
        let panel = SDVXResultAligner.bounds(of: SDVXResultLayout.panel, projection: first.projection)
        let area = panel.insetBy(dx: panel.width * -0.08, dy: panel.height * -0.12).integral.intersection(full)
        guard area.width < full.width * 0.95 || area.height < full.height * 0.95,
              let second = SDVXResultAligner.align(fields: try detect(in: image, area: area), imageSize: full.size),
              second.layout == first.layout, second.matchCount >= first.matchCount - 2 else { return first }
        return second
    }

    private static func detect(in image: CGImage, area: CGRect) throws -> [String: CGPoint] {
        guard let vnModel else { throw IIDXResultReaderError.modelUnavailable }
        guard let crop = image.cropping(to: area) else { return [:] }
        let request = VNCoreMLRequest(model: vnModel)
        request.imageCropAndScaleOption = .scaleFit
        try VNImageRequestHandler(cgImage: crop).perform([request])
        var best: [String: (center: CGPoint, confidence: Float)] = [:]
        for observation in request.results as? [VNRecognizedObjectObservation] ?? [] {
            guard let label = observation.labels.first, label.confidence >= minimumConfidence,
                  label.confidence > best[label.identifier]?.confidence ?? 0.0 else { continue }
            let box = observation.boundingBox
            best[label.identifier] = (CGPoint(x: area.minX + box.midX * area.width,
                                              y: area.minY + (1.0 - box.midY) * area.height), label.confidence)
        }
        return best.mapValues(\.center)
    }
}
