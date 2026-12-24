import CoreGraphics
import Foundation
import ImageIO

enum SDVXResultReader {

    static let digitLabels = Set(SDVXResultLayout.standard.numberFields.keys)
        .union(SDVXResultLayout.withoutSCritical.numberFields.keys)

    private static let maximumDimension: CGFloat = 3072.0
    private static let difficultyLabel = "difficulty_label"
    private static let minimumDigitConfidence: Float = 0.8
    private static let smallTextLabels: Set<String> = ["rate_type", "rate_value"]
    private static let smallTextScales: [CGFloat] = [1.5, 1.0, SDVXResultRectifier.scale]

    static func detect(imageData: Data) async throws -> [DetectedRegion] {
        guard let image = uprightImage(from: imageData) else {
            throw IIDXSessionTextRecognizerError.invalidImage
        }
        return try await detect(cgImage: image)
    }

    private static func detect(cgImage image: CGImage) async throws -> [DetectedRegion] {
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

        var regions: [DetectedRegion] = []
        var fields = SDVXResultLayout.textFields.filter { $0.key != difficultyLabel }
        let numbers = SDVXNumberRecognizer.read(alignment.layout.numberFields, in: rectifier)
        for (label, field) in alignment.layout.numberFields {
            guard let reading = numbers[label], reading.confidence >= minimumDigitConfidence else {
                fields[label] = field
                continue
            }
            regions.append(region(label, String(reading.value), reading.box, reading.confidence))
        }

        let recognized = await withTaskGroup(of: (String, CGRect, String).self) { group in
            for (label, field) in fields {
                let scales = smallTextLabels.contains(label) ? smallTextScales : [SDVXResultRectifier.scale]
                let crops = scales.compactMap { rectifier.crop(field, scale: $0) }
                group.addTask { (label, field, await text(in: crops, label: label)) }
            }
            var results: [(String, CGRect, String)] = []
            for await result in group { results.append(result) }
            return results
        }
        for (label, field, text) in recognized where !text.isEmpty {
            regions.append(region(label, text, field, alignment.layout.numberFields[label] == nil ? 0.9 : 0.6))
        }
        if let chart = await chartLabel(in: rectifier) {
            regions.append(region(difficultyLabel, chart.text, chart.field, 0.9))
        }
        return regions
    }

    private static func chartLabel(in rectifier: SDVXResultRectifier) async -> (text: String, field: CGRect)? {
        guard let field = SDVXResultLayout.textFields[difficultyLabel] else { return nil }
        var levelOnly: (text: String, box: CGRect)?
        for scale in smallTextScales {
            guard let crop = rectifier.crop(field, scale: scale) else { continue }
            let rows = await chartRows(in: crop)
            let matches = rows.map { (row: $0, ratio: SDVXResultParser.difficulty(in: $0.text).ratio) }
            if let best = matches.min(by: { $0.ratio < $1.ratio }), best.ratio < 0.5 {
                return (best.row.text, area(of: best.row.box, in: field))
            }
            levelOnly = levelOnly ?? rows.first { SDVXResultParser.bareLevel(in: $0.text) != nil }
        }
        return levelOnly.map { ($0.text, area(of: $0.box, in: field)) }
    }

    private static func chartRows(in crop: CGImage) async -> [(text: String, box: CGRect)] {
        let lines = (try? await IIDXSessionTextRecognizer.recognize(
            cgImage: crop, languages: IIDXSessionTextRecognizer.numericLanguages
        )) ?? []
        return lines.map { line in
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

    private static func text(in crops: [CGImage], label: String) async -> String {
        var first = ""
        for crop in crops {
            let text = await text(in: crop, label: label)
            if label != "rate_type" ? !text.isEmpty : SDVXResultParser.isGauge(text) { return text }
            if first.isEmpty { first = text }
        }
        return first
    }

    private static func text(in crop: CGImage, label: String) async -> String {
        var texts: [String] = []
        let isTitle = label == "song_title" || label == "song_artist"
        for languages in isTitle
            ? [IIDXSessionTextRecognizer.titleLanguages, IIDXSessionTextRecognizer.numericLanguages]
            : [IIDXSessionTextRecognizer.numericLanguages] {
            let lines = (try? await IIDXSessionTextRecognizer.recognize(cgImage: crop, languages: languages)) ?? []
            let text = lines.sorted { $0.box.minX < $1.box.minX }.map(\.text).joined(separator: " ")
            if !text.isEmpty, !texts.contains(text) { texts.append(text) }
        }
        return texts.joined(separator: "\n")
    }

    private static func uprightImage(from data: Data) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        return CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maximumDimension
        ] as CFDictionary)
    }
}
