import CoreML
import Vision

enum IIDXPlayStyleRecognizer {
    nonisolated(unsafe) private static let model: VNCoreMLModel? = {
        guard let url = Bundle.main.url(forResource: "IIDXPlayStyleClassifier", withExtension: "mlmodelc") else {
            return nil
        }
        let configuration = MLModelConfiguration()
        configuration.computeUnits = .cpuOnly
        guard let classifier = try? MLModel(contentsOf: url, configuration: configuration) else { return nil }
        return try? VNCoreMLModel(for: classifier)
    }()

    static func prewarm(cgImage: CGImage) {
        guard let model else { return }
        let request = VNCoreMLRequest(model: model)
        request.imageCropAndScaleOption = .scaleFill
        _ = try? VNImageRequestHandler(cgImage: cgImage).perform([request])
    }

    static func recognize(in image: CGImage, notes: CGRect, score: CGRect?, difficulty: CGRect?) -> DetectedRegion? {
        let width = CGFloat(image.width)
        let height = CGFloat(image.height)
        guard let model, notes.height * height >= 6 else { return nil }
        for scale: CGFloat in [1, 0.72, 1.25, 0.9, 1.5, 0.6] {
            let unit = notes.height * height * scale
            let center = notes.midY + ((difficulty?.midY ?? notes.midY) - notes.midY) * 0.4
            let rect = CGRect(x: notes.minX * width - 1.4 * unit,
                              y: (1 - center) * height - 0.9 * unit,
                              width: 1.8 * unit, height: 1.8 * unit).integral
                .intersection(CGRect(x: 0, y: 0, width: width, height: height))
            guard rect.height >= 1.2 * unit, rect.width >= 1.6 * unit,
                  let crop = image.cropping(to: rect) else { continue }
            let request = VNCoreMLRequest(model: model)
            request.imageCropAndScaleOption = .scaleFill
            guard (try? VNImageRequestHandler(cgImage: crop).perform([request])) != nil,
                  let result = (request.results as? [VNClassificationObservation])?.first,
                  result.confidence >= 0.9, ["SP", "DP"].contains(result.identifier) else { continue }
            var style = result.identifier
            if style == "SP", let score {
                style = score.midX < notes.minX ? "SP 1P" : "SP 2P"
            }
            let box = CGRect(x: rect.minX / width, y: 1 - rect.maxY / height,
                             width: rect.width / width, height: rect.height / height)
            return DetectedRegion(label: "play_style", text: style, box: box, confidence: result.confidence)
        }
        return nil
    }
}
