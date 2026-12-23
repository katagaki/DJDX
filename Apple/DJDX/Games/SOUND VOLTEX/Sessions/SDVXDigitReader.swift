import CoreGraphics
import Foundation

struct SDVXDigitReader {
    struct Glyph {
        let pixels: [Float]
        let aspect: Float
        let box: CGRect
    }

    struct Reading: Sendable, Equatable {
        let value: Int
        let confidence: Float
        let box: CGRect
    }

    static let glyphSize = 16
    static let glyphHeights: ClosedRange<CGFloat> = 9.5...19.0
    private static let digitPitch: CGFloat = 17.0

    private let width: Int
    private let height: Int
    private let whiteness: [UInt8]

    init?(panel: CGImage) {
        let (width, height) = (panel.width, panel.height)
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(
                data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8,
                bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
            ) else { return false }
            context.draw(panel, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard drawn else { return nil }
        var whiteness = [UInt8](repeating: 0, count: width * height)
        for index in whiteness.indices {
            whiteness[index] = min(pixels[index * 4], pixels[index * 4 + 1], pixels[index * 4 + 2])
        }
        self.width = width
        self.height = height
        self.whiteness = whiteness
    }

    func read(_ field: CGRect, heights: ClosedRange<CGFloat> = Self.glyphHeights) -> Reading? {
        let glyphs = glyphs(in: field, heights: heights)
        guard !glyphs.isEmpty, glyphs.count <= 4 else { return nil }
        var value = 0
        var confidence: Float = 1.0
        for glyph in glyphs {
            guard let match = SDVXDigitTemplates.classify(glyph) else { return nil }
            value = value * 10 + match.digit
            confidence = min(confidence, match.confidence)
        }
        let box = glyphs.dropFirst().reduce(glyphs[0].box) { $0.union($1.box) }
        return Reading(value: value, confidence: confidence, box: box)
    }

    func glyphs(in field: CGRect, heights: ClosedRange<CGFloat> = Self.glyphHeights) -> [Glyph] {
        let scale = SDVXResultRectifier.scale
        let bounds = SDVXResultLayout.panel
        let minX = max(0, Int((field.minX - bounds.minX) * scale))
        let minY = max(0, Int((field.minY - bounds.minY) * scale))
        let columns = min(width - minX, Int(field.width * scale))
        let rows = min(height - minY, Int(field.height * scale))
        guard columns > 0, rows > 0 else { return [] }
        var values = [Float](repeating: 0.0, count: columns * rows)
        for row in 0..<rows {
            for column in 0..<columns {
                values[row * columns + column] = Float(whiteness[(minY + row) * width + minX + column])
            }
        }
        guard let threshold = threshold(values) else { return [] }
        return components(values, columns: columns, rows: rows, threshold: threshold, heights: heights)
            .flatMap(split)
            .sorted { $0.minX < $1.minX }
            .map { rect in
                glyph(values, columns: columns, rows: rows, rect: rect, threshold: threshold,
                      origin: CGPoint(x: field.minX, y: field.minY))
            }
    }

    private func threshold(_ values: [Float]) -> Float? {
        let sorted = values.sorted()
        let dark = sorted[sorted.count / 3]
        let bright = sorted[Int(Float(sorted.count - 1) * 0.985)]
        guard bright - dark > 45.0 else { return nil }
        return dark + (bright - dark) * 0.5
    }

    private func components(_ values: [Float], columns: Int, rows: Int, threshold: Float,
                            heights: ClosedRange<CGFloat>) -> [CGRect] {
        let scale = SDVXResultRectifier.scale
        var visited = [Bool](repeating: false, count: values.count)
        var rects: [CGRect] = []
        for start in values.indices where !visited[start] && values[start] > threshold {
            var stack = [start]
            visited[start] = true
            var (left, right, top, bottom, count) = (columns, 0, rows, 0, 0)
            while let index = stack.popLast() {
                let (row, column) = (index / columns, index % columns)
                left = min(left, column); right = max(right, column)
                top = min(top, row); bottom = max(bottom, row)
                count += 1
                for (nextRow, nextColumn) in [(row - 1, column), (row + 1, column), (row, column - 1), (row, column + 1)]
                where nextRow >= 0 && nextRow < rows && nextColumn >= 0 && nextColumn < columns {
                    let next = nextRow * columns + nextColumn
                    guard !visited[next], values[next] > threshold else { continue }
                    visited[next] = true
                    stack.append(next)
                }
            }
            let rect = CGRect(x: left, y: top, width: right - left + 1, height: bottom - top + 1)
            guard heights.contains(rect.height / scale), rect.width >= rect.height * 0.16,
                  CGFloat(count) > rect.width * rect.height * 0.2 else { continue }
            rects.append(rect)
        }
        return rects
    }

    private func split(_ rect: CGRect) -> [CGRect] {
        let units = rect.width / SDVXResultRectifier.scale
        let pieces = Int(((units + 3.0) / Self.digitPitch).rounded())
        guard units > 19.0, pieces > 1 else { return [rect] }
        let width = rect.width / CGFloat(pieces)
        return (0..<pieces).map {
            CGRect(x: rect.minX + CGFloat($0) * width, y: rect.minY, width: width, height: rect.height)
        }
    }

    private func glyph(_ values: [Float], columns: Int, rows: Int, rect: CGRect, threshold: Float,
                       origin: CGPoint) -> Glyph {
        let size = Self.glyphSize
        let step = rect.height / CGFloat(size)
        let startX = rect.midX - rect.height / 2.0
        var pixels = [Float](repeating: 0.0, count: size * size)
        for row in 0..<size {
            for column in 0..<size {
                var sum: Float = 0.0
                for (offsetX, offsetY) in [(0.25, 0.25), (0.75, 0.25), (0.25, 0.75), (0.75, 0.75)] {
                    let posX = Int(startX + (CGFloat(column) + offsetX) * step)
                    let posY = Int(rect.minY + (CGFloat(row) + offsetY) * step)
                    guard posX >= Int(rect.minX), posX < Int(rect.maxX), posX >= 0, posX < columns,
                          posY >= 0, posY < rows else { continue }
                    sum += values[posY * columns + posX] > threshold ? 0.25 : 0.0
                }
                pixels[row * size + column] = sum
            }
        }
        let scale = SDVXResultRectifier.scale
        let box = CGRect(x: origin.x + rect.minX / scale, y: origin.y + rect.minY / scale,
                         width: rect.width / scale, height: rect.height / scale)
        return Glyph(pixels: pixels, aspect: Float(rect.width / rect.height), box: box)
    }
}
