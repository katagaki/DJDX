import CoreGraphics
import CoreML
import CoreVideo

enum SDVXNumberRecognizer {
    struct Reading: Sendable {
        let value: Int
        let digits: Int
        let confidence: Float
        let box: CGRect
    }

    // Digits are right-aligned: `first` is the centre of the last digit in layout coordinates.
    struct Slots {
        let first: CGPoint
        let pitch: CGFloat
        let count: Int

        var area: CGRect {
            CGRect(x: first.x - pitch * 5.0, y: first.y - pitch * 0.75, width: pitch * 6.0, height: pitch * 1.5)
        }

        func box(digits: Int) -> CGRect {
            CGRect(x: first.x - pitch * (CGFloat(digits) - 0.5), y: first.y - pitch * 0.55,
                   width: pitch * CGFloat(digits), height: pitch * 1.1)
        }
    }

    static let modelName = "SDVXDigitsClassifier"
    private static let inputSize = CGSize(width: 192.0, height: 48.0)
    private static let blank = 10

    nonisolated(unsafe) private static let model: MLModel? = {
        guard let url = Bundle.main.url(forResource: modelName, withExtension: "mlmodelc") else { return nil }
        let configuration = MLModelConfiguration()
        configuration.computeUnits = .cpuOnly
        return try? MLModel(contentsOf: url, configuration: configuration)
    }()

    static func prewarm() {
        guard let model else { return }
        var buffer: CVPixelBuffer?
        CVPixelBufferCreate(nil, Int(inputSize.width), Int(inputSize.height),
                            kCVPixelFormatType_OneComponent8, nil, &buffer)
        guard let buffer,
              let input = try? MLDictionaryFeatureProvider(dictionary: ["image": MLFeatureValue(pixelBuffer: buffer)]) else {
            return
        }
        _ = try? model.predictions(fromBatch: MLArrayBatchProvider(array: [input]))
    }

    static func read(_ fields: [String: CGRect], in rectifier: SDVXResultRectifier) -> [String: Reading] {
        let requests = fields.flatMap { label, field in slots(for: label, field: field) }
        guard let model, let results = try? predict(requests.map(\.1), in: rectifier, model: model) else { return [:] }
        var readings: [String: Reading] = [:]
        for ((label, slots), result) in zip(requests, results) {
            guard let reading = decode(result, slots: slots) else { continue }
            readings[label] = reading
        }
        guard let high = readings.removeValue(forKey: "score_high"),
              let low = readings.removeValue(forKey: "score_low"), low.digits == 4 else { return readings }
        readings["score_now"] = Reading(value: high.value * 10_000 + low.value, digits: high.digits + 4,
                                        confidence: min(high.confidence, low.confidence),
                                        box: high.box.union(low.box))
        return readings
    }

    static func readLevel(in rectifier: SDVXResultRectifier,
                          minimumConfidence: Float) -> (text: String, box: CGRect, confidence: Float)? {
        let whole = Slots(first: CGPoint(x: 146.5, y: -278.3), pitch: 14.0, count: 2)
        let tenth = Slots(first: CGPoint(x: 164.7, y: -277.2), pitch: 12.0, count: 1)
        let integer = Slots(first: CGPoint(x: 155.0, y: -278.8), pitch: 14.0, count: 2)
        let slots = [whole, tenth, integer]
        guard let model, let results = try? predict(slots, in: rectifier, model: model),
              results.count == slots.count else { return nil }
        let readings = zip(results, slots).map { result, slots in
            decode(result, slots: slots).flatMap { $0.confidence >= minimumConfidence ? $0 : nil }
        }
        // The game has no decimals below 17, and only 17.5 at 17.
        if let whole = readings[0], let tenth = readings[1],
           (18...20).contains(whole.value) || (whole.value == 17 && tenth.value == 5) {
            return ("\(whole.value).\(tenth.value)", whole.box.union(tenth.box),
                    min(whole.confidence, tenth.confidence))
        }
        guard let integer = readings[2], integer.digits == 2, (1...17).contains(integer.value) else { return nil }
        return (String(integer.value), integer.box, integer.confidence)
    }

    private static func slots(for label: String, field: CGRect) -> [(String, Slots)] {
        func slots(_ offsetX: CGFloat, _ offsetY: CGFloat, pitch: CGFloat, count: Int) -> Slots {
            Slots(first: CGPoint(x: field.minX + offsetX, y: field.minY + offsetY), pitch: pitch, count: count)
        }
        switch label {
        case "score_now":
            return [("score_high", slots(151.0, 23.0, pitch: 41.0, count: 4)),
                    ("score_low", slots(276.0, 30.5, pitch: 29.4, count: 4))]
        case "ex_score":
            return [(label, slots(86.5, 14.5, pitch: 17.6, count: 5))]
        default:
            return [(label, slots(76.0, 12.5, pitch: 17.5, count: 5))]
        }
    }

    private static func decode(_ probabilities: MLShapedArray<Float>, slots: Slots) -> Reading? {
        var value = 0, scale = 1, digits = 0
        var confidence: Float = 1.0
        for slot in 0..<slots.count {
            let scores = probabilities[0][slot].scalars
            guard let best = scores.indices.max(by: { scores[$0] < scores[$1] }) else { return nil }
            confidence = min(confidence, scores[best])
            guard best != blank else { continue }
            guard digits == slot else { return nil }
            value += best * scale
            scale *= 10
            digits += 1
        }
        guard digits > 0 else { return nil }
        return Reading(value: value, digits: digits, confidence: confidence, box: slots.box(digits: digits))
    }

    private static func predict(_ slots: [Slots], in rectifier: SDVXResultRectifier,
                                model: MLModel) throws -> [MLShapedArray<Float>] {
        let inputs = try slots.map { slots in
            guard let buffer = pixelBuffer(rectifier.panel, area: rectifier.rect(of: slots.area)) else {
                throw IIDXResultReaderError.invalidImage
            }
            return try MLDictionaryFeatureProvider(dictionary: ["image": MLFeatureValue(pixelBuffer: buffer)])
        }
        let results = try model.predictions(fromBatch: MLArrayBatchProvider(array: inputs))
        return (0..<results.count).compactMap { index in
            results.features(at: index).featureValue(for: "digits")?.multiArrayValue
                .map { MLShapedArray<Float>(converting: $0) }
        }
    }

    private static func pixelBuffer(_ image: CGImage, area: CGRect) -> CVPixelBuffer? {
        var buffer: CVPixelBuffer?
        CVPixelBufferCreate(nil, Int(inputSize.width), Int(inputSize.height),
                            kCVPixelFormatType_OneComponent8, nil, &buffer)
        guard let buffer else { return nil }
        CVPixelBufferLockBaseAddress(buffer, [])
        defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
        guard let context = CGContext(
            data: CVPixelBufferGetBaseAddress(buffer), width: Int(inputSize.width), height: Int(inputSize.height),
            bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(buffer),
            space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
        ) else { return nil }
        context.setFillColor(gray: 0.0, alpha: 1.0)
        context.fill(CGRect(origin: .zero, size: inputSize))
        context.interpolationQuality = .high
        let bounds = CGRect(x: 0.0, y: 0.0, width: CGFloat(image.width), height: CGFloat(image.height))
        let cropRect = area.insetBy(dx: -2.0, dy: -2.0).integral.intersection(bounds)
        guard !cropRect.isEmpty, let cropped = image.cropping(to: cropRect) else { return buffer }
        let scaleX = inputSize.width / area.width, scaleY = inputSize.height / area.height
        context.draw(cropped, in: CGRect(
            x: (cropRect.minX - area.minX) * scaleX,
            y: inputSize.height - (cropRect.maxY - area.minY) * scaleY,
            width: cropRect.width * scaleX, height: cropRect.height * scaleY
        ))
        return buffer
    }
}
