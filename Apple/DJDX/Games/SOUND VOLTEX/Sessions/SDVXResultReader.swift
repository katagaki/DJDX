import CoreGraphics
import Foundation
import ImageIO

enum SDVXResultReader {

    static let digitLabels = Set(["level"])
        .union(SDVXResultLayout.standard.numberFields.keys)
        .union(SDVXResultLayout.withoutSCritical.numberFields.keys)

    private static let maximumDimension: CGFloat = 3072.0
    private static let difficultyLabel = "difficulty_label"
    private static let minimumDigitConfidence: Float = 0.6
    private static let tileSpan: CGFloat = 1.0 / 1.75
    private static let photoTiles: [CGRect] = [0.0, 1.0 - tileSpan].flatMap { posY in
        [0.0, 1.0 - tileSpan].map { CGRect(x: $0, y: posY, width: tileSpan, height: tileSpan) }
    }
    private static let liveTiles: [CGRect] = [0.0, 1.0 - tileSpan].map {
        CGRect(x: $0, y: 0.35, width: tileSpan, height: 0.4)
    }
    private static let recognizedNumbers: Set<String> = ["score_now", "ex_score"]

    static func detect(imageData: Data) async throws -> [DetectedRegion] {
        guard let image = uprightImage(from: imageData) else {
            throw IIDXSessionTextRecognizerError.invalidImage
        }
        return try await detect(cgImage: image, tiles: photoTiles)
    }

    static func detect(cgImage image: CGImage, tiles: [CGRect] = liveTiles) async throws -> [DetectedRegion] {
        let size = CGSize(width: image.width, height: image.height)
        let lines = try await IIDXSessionTextRecognizer.recognize(
            cgImage: image, languages: IIDXSessionTextRecognizer.numericLanguages
        )
        var alignment = SDVXResultAligner.align(lines: lines, imageSize: size)
        if alignment == nil {
            alignment = SDVXResultAligner.align(lines: await tiledLines(in: image, tiles: tiles), imageSize: size)
        }
        guard let alignment, let rectifier = SDVXResultRectifier(image: image, projection: alignment.projection) else {
            return []
        }

        func region(_ label: String, _ text: String, _ field: CGRect, _ confidence: Float) -> DetectedRegion {
            DetectedRegion(label: label, text: text,
                           box: imageBox(field, projection: alignment.projection, size: size),
                           confidence: confidence)
        }

        var regions: [DetectedRegion] = []
        var fields = SDVXResultLayout.textFields.filter { $0.key != difficultyLabel }
        for label in recognizedNumbers { fields[label] = alignment.layout.numberFields[label] }
        let digits = SDVXDigitReader(panel: rectifier.panel)
        if let digits {
            for (label, field) in alignment.layout.numberFields where !recognizedNumbers.contains(label) {
                guard let reading = digits.read(field), reading.confidence >= minimumDigitConfidence else {
                    fields[label] = field
                    continue
                }
                regions.append(region(label, String(reading.value), reading.box.insetBy(dx: -2.0, dy: -2.0),
                                      reading.confidence))
            }
        }

        let recognized = await withTaskGroup(of: (String, CGRect, String).self) { group in
            for (label, field) in fields {
                guard let crop = rectifier.crop(field) else { continue }
                group.addTask { (label, field, await text(in: crop, label: label)) }
            }
            var results: [(String, CGRect, String)] = []
            for await result in group { results.append(result) }
            return results
        }
        for (label, field, text) in recognized where !text.isEmpty {
            let isNumber = alignment.layout.numberFields[label] != nil
            regions.append(region(label, text, field, isNumber && !recognizedNumbers.contains(label) ? 0.6 : 0.9))
        }
        if let chart = await chartLabel(in: rectifier, digits: digits) {
            regions.append(region(difficultyLabel, chart.text, chart.field, 0.9))
            if let level = chart.level, level.confidence >= minimumDigitConfidence {
                regions.append(region("level", String(level.value), level.box.insetBy(dx: -2.0, dy: -2.0),
                                      level.confidence))
            }
        }
        return regions
    }

    // Vision on iOS misses the small table labels when the screen fills only part of the photo.
    private static func tiledLines(in image: CGImage, tiles: [CGRect]) async -> [OCRLine] {
        let width = CGFloat(image.width), height = CGFloat(image.height)
        var lines: [OCRLine] = []
        for unit in tiles {
            let tile = CGRect(x: unit.minX * width, y: unit.minY * height,
                              width: unit.width * width, height: unit.height * height)
                .integral.intersection(CGRect(x: 0.0, y: 0.0, width: width, height: height))
            guard let crop = image.cropping(to: tile),
                  let found = try? await IIDXSessionTextRecognizer.recognize(
                    cgImage: crop, languages: IIDXSessionTextRecognizer.numericLanguages
                  ) else { continue }
            lines += found.map { line in
                OCRLine(text: line.text, box: CGRect(
                    x: (tile.minX + line.box.minX * tile.width) / width,
                    y: 1.0 - (tile.minY + (1.0 - line.box.minY) * tile.height) / height,
                    width: line.box.width * tile.width / width,
                    height: line.box.height * tile.height / height
                ))
            }
        }
        return lines
    }

    private static func chartLabel(
        in rectifier: SDVXResultRectifier, digits: SDVXDigitReader?
    ) async -> (text: String, field: CGRect, level: SDVXDigitReader.Reading?)? {
        guard let field = SDVXResultLayout.textFields[difficultyLabel],
              let crop = rectifier.crop(field),
              let lines = try? await IIDXSessionTextRecognizer.recognize(
                cgImage: crop, languages: IIDXSessionTextRecognizer.numericLanguages
              ) else { return nil }
        let rows = lines.map { line in
            let row = lines.filter {
                abs($0.box.midY - line.box.midY) < line.box.height * 0.5 && $0.box.minX >= line.box.minX
            }
                .sorted { $0.box.minX < $1.box.minX }
            return (text: row.map(\.text).joined(separator: " "),
                    box: row.map(\.box).reduce(line.box) { $0.union($1) })
        }
        guard let row = rows.min(by: {
            SDVXResultParser.difficulty(in: $0.text).ratio < SDVXResultParser.difficulty(in: $1.text).ratio
        }), SDVXResultParser.difficulty(in: row.text).ratio < 0.5 else { return nil }
        let labelField = CGRect(x: field.minX + row.box.minX * field.width,
                                y: field.minY + (1.0 - row.box.maxY) * field.height,
                                width: row.box.width * field.width, height: row.box.height * field.height)
        let levelField = CGRect(x: labelField.minX + 52.0, y: labelField.midY - 12.0, width: 62.0, height: 24.0)
        return (row.text, labelField, digits?.read(levelField, heights: 8.0...17.0))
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

    private static func imageBox(_ field: CGRect, projection: SDVXProjection, size: CGSize) -> CGRect {
        let corners = [
            CGPoint(x: field.minX, y: field.minY), CGPoint(x: field.maxX, y: field.minY),
            CGPoint(x: field.minX, y: field.maxY), CGPoint(x: field.maxX, y: field.maxY)
        ].map(projection.apply)
        let left = corners.map(\.x).min() ?? 0.0
        let right = corners.map(\.x).max() ?? 0.0
        let top = corners.map(\.y).min() ?? 0.0
        let bottom = corners.map(\.y).max() ?? 0.0
        return CGRect(x: left / size.width, y: 1.0 - bottom / size.height,
                      width: (right - left) / size.width, height: (bottom - top) / size.height)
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
