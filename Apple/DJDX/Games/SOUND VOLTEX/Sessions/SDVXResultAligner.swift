import CoreGraphics
import Foundation

struct SDVXProjection: Sendable {
    let values: [Double]

    func apply(_ point: CGPoint) -> CGPoint {
        let posX = Double(point.x), posY = Double(point.y)
        let scale = values[6] * posX + values[7] * posY + 1.0
        return CGPoint(x: (values[0] * posX + values[1] * posY + values[2]) / scale,
                       y: (values[3] * posX + values[4] * posY + values[5]) / scale)
    }
}

struct SDVXResultAlignment: Sendable {
    let layout: SDVXResultLayout
    let projection: SDVXProjection
    let matchCount: Int
    let error: CGFloat
}

enum SDVXResultAligner {
    private struct Observation {
        let line: OCRLine
        let candidates: [Int]
        let leading: CGPoint
        let trailing: CGPoint
    }

    private struct Match {
        let anchor: Int
        let point: CGPoint
        let error: CGFloat
    }

    private static let minimumMatches = 7
    private static let textTolerance = 0.34

    static func align(lines: [OCRLine], imageSize: CGSize) -> SDVXResultAlignment? {
        [SDVXResultLayout.standard, .withoutSCritical]
            .compactMap { align(lines: lines, imageSize: imageSize, layout: $0) }
            .max { ($0.matchCount, -$0.error) < ($1.matchCount, -$1.error) }
    }

    private static func align(lines: [OCRLine], imageSize: CGSize, layout: SDVXResultLayout) -> SDVXResultAlignment? {
        let anchors = layout.anchors
        let observations = lines.compactMap { observation(for: $0, imageSize: imageSize, anchors: anchors) }
        guard observations.count >= minimumMatches else { return nil }

        var best: (projection: SDVXProjection, count: Int, error: CGFloat)?
        for (index, first) in observations.enumerated() {
            for second in observations.dropFirst(index + 1) {
                for firstAnchor in first.candidates {
                    for secondAnchor in second.candidates where secondAnchor != firstAnchor {
                        guard let projection = similarity(
                            anchors[firstAnchor], first, anchors[secondAnchor], second, imageSize: imageSize
                        ) else { continue }
                        let matches = matches(for: projection, in: observations, anchors: anchors,
                                              tolerance: 16.0)
                        let error = matches.reduce(0.0) { $0 + $1.error }
                        if matches.count > (best?.count ?? 0)
                            || (matches.count == best?.count && error < best?.error ?? .infinity) {
                            best = (projection, matches.count, error)
                        }
                    }
                }
            }
        }
        guard let best, best.count >= minimumMatches - 1 else { return nil }

        var projection = best.projection
        for tolerance in [16.0, 12.0, 9.0, 7.0] as [CGFloat] {
            let matches = matches(for: projection, in: observations, anchors: anchors, tolerance: tolerance)
            guard matches.count >= minimumMatches,
                  let refined = homography(matches, anchors: anchors, imageSize: imageSize) else { return nil }
            projection = refined
        }
        let final = matches(for: projection, in: observations, anchors: anchors, tolerance: 7.0)
        guard final.count >= minimumMatches, spansTable(final, anchors: anchors) else { return nil }
        return SDVXResultAlignment(layout: layout, projection: projection, matchCount: final.count,
                                   error: final.reduce(0.0) { $0 + $1.error } / CGFloat(final.count))
    }

    private static func spansTable(_ matches: [Match], anchors: [SDVXResultLayout.Anchor]) -> Bool {
        let points = matches.map { anchors[$0.anchor].point }
        guard let minX = points.map(\.x).min(), let maxX = points.map(\.x).max(),
              let minY = points.map(\.y).min(), let maxY = points.map(\.y).max() else { return false }
        return maxX - minX > 400.0 && maxY - minY > 80.0
    }

    private static func observation(for line: OCRLine, imageSize: CGSize,
                                    anchors: [SDVXResultLayout.Anchor]) -> Observation? {
        let text = line.text.uppercased().filter { $0.isASCII && $0.isLetter }
        guard text.count >= 3 else { return nil }
        let candidates = anchors.indices.filter {
            text.editRatio(to: anchors[$0].text) <= textTolerance
        }
        guard !candidates.isEmpty else { return nil }
        let centerY = (1.0 - line.box.midY) * imageSize.height
        return Observation(line: line, candidates: candidates,
                           leading: CGPoint(x: line.box.minX * imageSize.width, y: centerY),
                           trailing: CGPoint(x: line.box.maxX * imageSize.width, y: centerY))
    }

    private static func point(_ observation: Observation, for anchor: SDVXResultLayout.Anchor) -> CGPoint {
        anchor.side == .leading ? observation.leading : observation.trailing
    }

    private static func similarity(
        _ first: SDVXResultLayout.Anchor, _ firstObservation: Observation,
        _ second: SDVXResultLayout.Anchor, _ secondObservation: Observation,
        imageSize: CGSize
    ) -> SDVXProjection? {
        let source = CGPoint(x: second.point.x - first.point.x, y: second.point.y - first.point.y)
        let start = point(firstObservation, for: first), end = point(secondObservation, for: second)
        let target = CGPoint(x: end.x - start.x, y: end.y - start.y)
        let length = source.x * source.x + source.y * source.y
        guard length > 3600.0 else { return nil }
        let cosine = (source.x * target.x + source.y * target.y) / length
        let sine = (source.x * target.y - source.y * target.x) / length
        let scale = hypot(cosine, sine)
        let width = scale * 1080.0 / min(imageSize.width, imageSize.height)
        guard cosine > 0.0, abs(sine) < cosine * 0.5, (0.25...3.0).contains(width) else { return nil }
        return SDVXProjection(values: [
            cosine, -sine, start.x - cosine * first.point.x + sine * first.point.y,
            sine, cosine, start.y - sine * first.point.x - cosine * first.point.y,
            0.0, 0.0
        ].map(Double.init))
    }

    private static func matches(for projection: SDVXProjection, in observations: [Observation],
                                anchors: [SDVXResultLayout.Anchor], tolerance: CGFloat) -> [Match] {
        let origin = projection.apply(.zero), unit = projection.apply(CGPoint(x: 100.0, y: 0.0))
        let scale = hypot(unit.x - origin.x, unit.y - origin.y) / 100.0
        guard scale > 0.0, scale.isFinite else { return [] }
        return anchors.enumerated().compactMap { index, anchor in
            let expected = projection.apply(anchor.point)
            let nearest = observations.filter { $0.candidates.contains(index) }
                .map { observation -> Match in
                    let actual = point(observation, for: anchor)
                    return Match(anchor: index, point: actual,
                                 error: hypot(actual.x - expected.x, actual.y - expected.y) / scale)
                }
                .min { $0.error < $1.error }
            guard let nearest, nearest.error <= tolerance else { return nil }
            return nearest
        }
    }

    private static func homography(_ matches: [Match], anchors: [SDVXResultLayout.Anchor],
                                   imageSize: CGSize) -> SDVXProjection? {
        let unit = Double(max(imageSize.width, imageSize.height)), span = 1000.0
        var normal = [[Double]](repeating: [Double](repeating: 0.0, count: 9), count: 8)
        func accumulate(_ row: [Double], _ value: Double) {
            for left in 0..<8 {
                for right in 0..<8 { normal[left][right] += row[left] * row[right] }
                normal[left][8] += row[left] * value
            }
        }
        for match in matches {
            let anchor = anchors[match.anchor].point
            let posX = Double(anchor.x) / span, posY = Double(anchor.y) / span
            let targetX = Double(match.point.x) / unit, targetY = Double(match.point.y) / unit
            accumulate([posX, posY, 1.0, 0.0, 0.0, 0.0, -posX * targetX, -posY * targetX], targetX)
            accumulate([0.0, 0.0, 0.0, posX, posY, 1.0, -posX * targetY, -posY * targetY], targetY)
        }
        normal[6][6] += 1e-4
        normal[7][7] += 1e-4
        guard let solution = solve(normal) else { return nil }
        return SDVXProjection(values: [
            solution[0] * unit / span, solution[1] * unit / span, solution[2] * unit,
            solution[3] * unit / span, solution[4] * unit / span, solution[5] * unit,
            solution[6] / span, solution[7] / span
        ])
    }

    private static func solve(_ system: [[Double]]) -> [Double]? {
        var matrix = system
        let count = matrix.count
        for column in 0..<count {
            guard let pivot = (column..<count).max(by: { abs(matrix[$0][column]) < abs(matrix[$1][column]) }),
                  abs(matrix[pivot][column]) > 1e-12 else { return nil }
            matrix.swapAt(column, pivot)
            for row in 0..<count where row != column {
                let factor = matrix[row][column] / matrix[column][column]
                for index in column...count { matrix[row][index] -= factor * matrix[column][index] }
            }
        }
        return (0..<count).map { matrix[$0][count] / matrix[$0][$0] }
    }
}
