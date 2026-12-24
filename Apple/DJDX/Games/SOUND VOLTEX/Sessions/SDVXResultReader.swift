import CoreGraphics
import Foundation
import ImageIO

enum SDVXResultReader {

    static let digitLabels = Set(SDVXResultLayout.standard.numberFields.keys)
        .union(SDVXResultLayout.withoutSCritical.numberFields.keys)

    private static let maximumDimension: CGFloat = 2048.0
    private static let difficultyLabel = "difficulty_label"
    private static let minimumDigitConfidence: Float = 0.8
    private static let smallTextScales: [CGFloat] = [1.5, 1.0, SDVXResultRectifier.scale]
    private static let stackedScale: CGFloat = 1.5

    nonisolated(unsafe) private static var didPrewarm = false
    private static let prewarmLock = NSLock()

    private static func claimPrewarm() -> Bool {
        prewarmLock.lock(); defer { prewarmLock.unlock() }
        guard !didPrewarm else { return false }
        didPrewarm = true
        return true
    }

    static func prewarm() async {
        guard claimPrewarm() else { return }
        guard let image = warmupImage() else { return }
        await withTaskGroup(of: Void.self) { group in
            group.addTask { SDVXPanelLocator.prewarm(image) }
            group.addTask { SDVXNumberRecognizer.prewarm() }
            group.addTask {
                _ = try? await IIDXSessionTextRecognizer.recognize(
                    cgImage: image, languages: IIDXSessionTextRecognizer.numericLanguages
                )
            }
            group.addTask {
                _ = try? await IIDXSessionTextRecognizer.recognize(
                    cgImage: image, languages: IIDXSessionTextRecognizer.titleLanguages
                )
            }
        }
    }

    private static func warmupImage() -> CGImage? {
        let dimension = 64
        guard let context = CGContext(
            data: nil,
            width: dimension,
            height: dimension,
            bitsPerComponent: 8,
            bytesPerRow: dimension * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        context.setFillColor(red: 0.5, green: 0.5, blue: 0.5, alpha: 1.0)
        context.fill(CGRect(x: 0, y: 0, width: dimension, height: dimension))
        return context.makeImage()
    }

    static func detect(imageData: Data) async throws -> [DetectedRegion] {
        guard let image = uprightImage(from: imageData) else {
            throw IIDXSessionTextRecognizerError.invalidImage
        }
        return try await detect(cgImage: image)
    }

    static func detect(cgImage image: CGImage) async throws -> [DetectedRegion] {
        guard let alignment = try SDVXPanelLocator.align(image),
              let rectifier = SDVXResultRectifier(image: image, projection: alignment.projection) else { return [] }

        func region(_ label: String, _ text: String, _ field: CGRect, _ confidence: Float) -> DetectedRegion {
            let bounds = SDVXResultAligner.bounds(of: field, projection: alignment.projection)
            let width = CGFloat(image.width), height = CGFloat(image.height)
            return DetectedRegion(label: label, text: text,
                                  box: CGRect(x: bounds.minX / width, y: 1.0 - bounds.maxY / height,
                                              width: bounds.width / width, height: bounds.height / height),
                                  confidence: confidence)
        }

        async let numbersTask: [String: SDVXNumberRecognizer.Reading] = Task.detached(priority: .userInitiated) {
            SDVXNumberRecognizer.read(alignment.layout.numberFields, in: rectifier)
        }.value
        async let levelTask = Task.detached(priority: .userInitiated) {
            SDVXNumberRecognizer.readLevel(in: rectifier, minimumConfidence: minimumDigitConfidence)
        }.value
        async let titleTask: String = recognizeTitle(in: rectifier)
        async let asciiTask: [String: [OCRLine]] = recognizeStackedASCII(in: rectifier)

        let (numbers, level, titleJA, stacked) = await (numbersTask, levelTask, titleTask, asciiTask)

        var regions: [DetectedRegion] = []
        regions.reserveCapacity(alignment.layout.numberFields.count + 6)

        var fallbackNumbers: [String: CGRect] = [:]
        for (label, field) in alignment.layout.numberFields {
            guard let reading = numbers[label], reading.confidence >= minimumDigitConfidence else {
                fallbackNumbers[label] = field
                continue
            }
            regions.append(region(label, String(reading.value), reading.box, reading.confidence))
        }
        if fallbackNumbers["max_chain"] != nil,
           let earlyErr = numbers["early_error"], earlyErr.confidence >= minimumDigitConfidence, earlyErr.value == 0,
           let lateErr = numbers["late_error"], lateErr.confidence >= minimumDigitConfidence, lateErr.value == 0 {
            fallbackNumbers.removeValue(forKey: "max_chain")
        }
        if fallbackNumbers["ex_score"] != nil,
           let totalSCrit = numbers["total_scritical"], totalSCrit.confidence >= minimumDigitConfidence,
           totalSCrit.value == 0 {
            fallbackNumbers.removeValue(forKey: "ex_score")
        }

        var titleTexts: [String] = []
        if !titleJA.isEmpty { titleTexts.append(titleJA) }
        let titleEN = joinLines(stacked["song_title"] ?? [])
        if !titleEN.isEmpty, !titleTexts.contains(titleEN) { titleTexts.append(titleEN) }
        if !titleTexts.isEmpty, let field = SDVXResultLayout.textFields["song_title"] {
            regions.append(region("song_title", titleTexts.joined(separator: "\n"), field, 0.9))
        }

        var clearText = joinLines(stacked["clear_type"] ?? [])
        if !SDVXResultParser.hasBanner(clearText),
           let field = SDVXResultLayout.textFields["clear_type"],
           let crop = rectifier.crop(field) {
            let retry = await recognizeNumeric(crop)
            if !retry.isEmpty { clearText = retry }
        }
        if !clearText.isEmpty, let field = SDVXResultLayout.textFields["clear_type"] {
            regions.append(region("clear_type", clearText, field, 0.9))
        }

        var rateTypeText = joinLines(stacked["rate_type"] ?? [])
        if SDVXResultParser.needsGauge(banner: clearText), !SDVXResultParser.isGauge(rateTypeText),
           let field = SDVXResultLayout.textFields["rate_type"] {
            let retry = await readSmallText(field, in: rectifier, scales: Array(smallTextScales.dropFirst()),
                                            initial: rateTypeText, isGauge: true)
            if !retry.isEmpty { rateTypeText = retry }
        }
        if !rateTypeText.isEmpty, let field = SDVXResultLayout.textFields["rate_type"] {
            regions.append(region("rate_type", rateTypeText, field, 0.9))
        }

        if !SDVXResultParser.hasBanner(clearText),
           let field = SDVXResultLayout.textFields["rate_value"] {
            let rateValue = await readSmallText(field, in: rectifier, scales: smallTextScales,
                                                initial: "", isGauge: false)
            if !rateValue.isEmpty {
                regions.append(region("rate_value", rateValue, field, 0.9))
            }
        }

        if let field = SDVXResultLayout.textFields[difficultyLabel] {
            if let chart = chartMatch(in: stacked[difficultyLabel] ?? [], field: field) {
                regions.append(region(difficultyLabel, chart.text, chart.field, 0.9))
            } else if let chart = await chartLabel(in: rectifier, field: field,
                                                   initialLines: stacked[difficultyLabel] ?? []) {
                regions.append(region(difficultyLabel, chart.text, chart.field, 0.9))
            }
        }

        if let level {
            regions.append(region("level", level.text, level.box, level.confidence))
        }

        if !fallbackNumbers.isEmpty {
            let recovered = await withTaskGroup(of: (String, CGRect, String).self) { group in
                for (label, field) in fallbackNumbers {
                    guard let crop = rectifier.crop(field) else { continue }
                    group.addTask { (label, field, await recognizeNumeric(crop)) }
                }
                var results: [(String, CGRect, String)] = []
                for await result in group { results.append(result) }
                return results
            }
            for (label, field, text) in recovered where !text.isEmpty {
                regions.append(region(label, text, field, 0.6))
            }
        }

        return regions
    }

    private static func recognizeTitle(in rectifier: SDVXResultRectifier) async -> String {
        guard let field = SDVXResultLayout.textFields["song_title"],
              let crop = rectifier.crop(field) else { return "" }
        let lines = (try? await IIDXSessionTextRecognizer.recognize(
            cgImage: crop, languages: IIDXSessionTextRecognizer.titleLanguages
        )) ?? []
        return joinLines(lines)
    }

    private struct StackedBand {
        let label: String
        let image: CGImage
        let normalizedRect: CGRect
        let splitMinY: CGFloat
        let splitMaxY: CGFloat
    }

    private static func recognizeStackedASCII(in rectifier: SDVXResultRectifier) async -> [String: [OCRLine]] {
        let order: [(String, CGFloat)] = [
            (difficultyLabel, stackedScale),
            ("clear_type", stackedScale),
            ("rate_type", stackedScale),
            ("song_title", stackedScale)
        ]
        var crops: [(String, CGImage)] = []
        crops.reserveCapacity(order.count)
        for (label, scale) in order {
            guard let field = SDVXResultLayout.textFields[label],
                  let crop = rectifier.crop(field, scale: scale) else { continue }
            crops.append((label, crop))
        }
        guard !crops.isEmpty else { return [:] }

        let pad = 16
        let width = (crops.map(\.1.width).max() ?? 0) + pad * 2
        let height = crops.reduce(pad) { $0 + $1.1.height + pad }
        guard width > 0, height > 0, let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ) else { return [:] }
        context.setFillColor(red: 0, green: 0, blue: 0, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))

        let totalW = CGFloat(width), totalH = CGFloat(height)
        var bands: [StackedBand] = []
        bands.reserveCapacity(crops.count)
        var y = pad
        for (index, (label, crop)) in crops.enumerated() {
            context.draw(crop, in: CGRect(x: pad, y: y, width: crop.width, height: crop.height))
            let minY = CGFloat(y) / totalH
            let maxY = CGFloat(y + crop.height) / totalH
            let splitMinY = index == 0 ? 0.0 : (CGFloat(y) - CGFloat(pad) * 0.5) / totalH
            let splitMaxY = index == crops.count - 1 ? 1.0 : (CGFloat(y + crop.height) + CGFloat(pad) * 0.5) / totalH
            let normRect = CGRect(x: CGFloat(pad) / totalW, y: minY,
                                  width: CGFloat(crop.width) / totalW, height: maxY - minY)
            bands.append(StackedBand(label: label, image: crop, normalizedRect: normRect,
                                     splitMinY: splitMinY, splitMaxY: splitMaxY))
            y += crop.height + pad
        }
        guard let composite = context.makeImage() else { return [:] }

        let lines = (try? await IIDXSessionTextRecognizer.recognize(
            cgImage: composite, languages: IIDXSessionTextRecognizer.numericLanguages
        )) ?? []
        var grouped: [String: [OCRLine]] = [:]
        for line in lines {
            guard let band = bands.first(where: {
                line.box.midY >= $0.splitMinY && line.box.midY <= $0.splitMaxY
            }) else { continue }
            let localBox = CGRect(
                x: max(0.0, (line.box.minX - band.normalizedRect.minX) / band.normalizedRect.width),
                y: max(0.0, (line.box.minY - band.normalizedRect.minY) / band.normalizedRect.height),
                width: min(1.0, line.box.width / band.normalizedRect.width),
                height: min(1.0, line.box.height / band.normalizedRect.height)
            )
            grouped[band.label, default: []].append(OCRLine(text: line.text, box: localBox))
        }
        return grouped
    }

    private static func chartMatch(in lines: [OCRLine], field: CGRect) -> (text: String, field: CGRect)? {
        let rows = chartRows(from: lines)
        let matches = rows.map { (row: $0, ratio: SDVXResultParser.difficulty(in: $0.text).ratio) }
        guard let best = matches.min(by: { $0.ratio < $1.ratio }), best.ratio < 0.5 else { return nil }
        return (best.row.text, area(of: best.row.box, in: field))
    }

    private static func chartLabel(
        in rectifier: SDVXResultRectifier,
        field: CGRect,
        initialLines: [OCRLine]
    ) async -> (text: String, field: CGRect)? {
        var levelOnly = chartRows(from: initialLines).first { SDVXResultParser.bareLevel(in: $0.text) != nil }
        for scale in smallTextScales.dropFirst() {
            guard let crop = rectifier.crop(field, scale: scale) else { continue }
            let lines = (try? await IIDXSessionTextRecognizer.recognize(
                cgImage: crop, languages: IIDXSessionTextRecognizer.numericLanguages
            )) ?? []
            if let match = chartMatch(in: lines, field: field) { return match }
            levelOnly = levelOnly ?? chartRows(from: lines).first { SDVXResultParser.bareLevel(in: $0.text) != nil }
        }
        return levelOnly.map { ($0.text, area(of: $0.box, in: field)) }
    }

    private static func chartRows(from lines: [OCRLine]) -> [(text: String, box: CGRect)] {
        lines.map { line in
            let row = lines.filter {
                abs($0.box.midY - line.box.midY) < line.box.height * 0.5 && $0.box.minX >= line.box.minX
            }
                .sorted { $0.box.minX < $1.box.minX }
            return (row.map(\.text).joined(separator: " "), row.map(\.box).reduce(line.box) { $0.union($1) })
        }
    }

    private static func area(of box: CGRect, in field: CGRect) -> CGRect {
        CGRect(x: field.minX + box.minX * field.width, y: field.minY + (1.0 - box.maxY) * field.height,
               width: box.width * field.width, height: box.height * field.height)
    }

    private static func readSmallText(
        _ field: CGRect,
        in rectifier: SDVXResultRectifier,
        scales: [CGFloat],
        initial: String,
        isGauge: Bool
    ) async -> String {
        var first = initial
        for scale in scales {
            guard let crop = rectifier.crop(field, scale: scale) else { continue }
            let text = await recognizeNumeric(crop)
            if isGauge ? SDVXResultParser.isGauge(text) : !text.isEmpty { return text }
            if first.isEmpty { first = text }
        }
        return first
    }

    private static func recognizeNumeric(_ crop: CGImage) async -> String {
        let lines = (try? await IIDXSessionTextRecognizer.recognize(
            cgImage: crop, languages: IIDXSessionTextRecognizer.numericLanguages
        )) ?? []
        return joinLines(lines)
    }

    private static func joinLines(_ lines: [OCRLine]) -> String {
        lines.sorted { $0.box.minX < $1.box.minX }.map(\.text).joined(separator: " ")
    }

    private static func uprightImage(from data: Data) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                  kCGImageSourceCreateThumbnailFromImageAlways: true,
                  kCGImageSourceCreateThumbnailWithTransform: true,
                  kCGImageSourceThumbnailMaxPixelSize: maximumDimension
              ] as CFDictionary) else { return nil }
        return decoded(image)
    }

    // HEIC images decode lazily, and parallel readers can deadlock decoding the same one.
    private static func decoded(_ image: CGImage) -> CGImage {
        guard let context = CGContext(
            data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0,
            space: image.colorSpace ?? CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ) else { return image }
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return context.makeImage() ?? image
    }
}
