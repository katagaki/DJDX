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
    private struct Match {
        let source: CGPoint
        let target: CGPoint
        var error: CGFloat = 0.0
    }

    private static let minimumMatches = 8

    static func align(fields: [String: CGPoint], imageSize: CGSize) -> SDVXResultAlignment? {
        [SDVXResultLayout.standard, .withoutSCritical]
            .compactMap { align(fields: fields, imageSize: imageSize, layout: $0) }
            .max { ($0.matchCount, -$0.error) < ($1.matchCount, -$1.error) }
    }

    static func bounds(of field: CGRect, projection: SDVXProjection) -> CGRect {
        let corners = [
            CGPoint(x: field.minX, y: field.minY), CGPoint(x: field.maxX, y: field.minY),
            CGPoint(x: field.minX, y: field.maxY), CGPoint(x: field.maxX, y: field.maxY)
        ].map(projection.apply)
        let left = corners.map(\.x).min() ?? 0.0, right = corners.map(\.x).max() ?? 0.0
        let top = corners.map(\.y).min() ?? 0.0, bottom = corners.map(\.y).max() ?? 0.0
        return CGRect(x: left, y: top, width: right - left, height: bottom - top)
    }

    private static func align(fields: [String: CGPoint], imageSize: CGSize,
                              layout: SDVXResultLayout) -> SDVXResultAlignment? {
        let pairs = layout.fields.compactMap { label, field in
            fields[label].map { Match(source: CGPoint(x: field.midX, y: field.midY), target: $0) }
        }
        guard pairs.count >= minimumMatches else { return nil }

        var best: (projection: SDVXProjection, count: Int, error: CGFloat)?
        for (index, first) in pairs.enumerated() {
            for second in pairs.dropFirst(index + 1) {
                guard let projection = similarity(first, second, imageSize: imageSize) else { continue }
                let matches = matches(for: projection, in: pairs, tolerance: 40.0)
                let error = matches.reduce(0.0) { $0 + $1.error }
                if matches.count > (best?.count ?? 0)
                    || (matches.count == best?.count && error < best?.error ?? .infinity) {
                    best = (projection, matches.count, error)
                }
            }
        }
        guard var projection = best?.projection else { return nil }
        for tolerance in [40.0, 24.0, 16.0, 12.0] as [CGFloat] {
            let matches = matches(for: projection, in: pairs, tolerance: tolerance)
            guard matches.count >= minimumMatches,
                  let refined = homography(matches, imageSize: imageSize) else { return nil }
            projection = refined
        }
        let final = matches(for: projection, in: pairs, tolerance: 12.0)
        guard final.count >= minimumMatches, spansTable(final) else { return nil }
        return SDVXResultAlignment(layout: layout, projection: projection, matchCount: final.count,
                                   error: final.reduce(0.0) { $0 + $1.error } / CGFloat(final.count))
    }

    private static func spansTable(_ matches: [Match]) -> Bool {
        let points = matches.map(\.source)
        guard let minX = points.map(\.x).min(), let maxX = points.map(\.x).max(),
              let minY = points.map(\.y).min(), let maxY = points.map(\.y).max() else { return false }
        return maxX - minX > 300.0 && maxY - minY > 80.0
    }

    private static func similarity(_ first: Match, _ second: Match, imageSize: CGSize) -> SDVXProjection? {
        let source = CGPoint(x: second.source.x - first.source.x, y: second.source.y - first.source.y)
        let target = CGPoint(x: second.target.x - first.target.x, y: second.target.y - first.target.y)
        let length = source.x * source.x + source.y * source.y
        guard length > 22_500.0 else { return nil }
        let cosine = (source.x * target.x + source.y * target.y) / length
        let sine = (source.x * target.y - source.y * target.x) / length
        let width = hypot(cosine, sine) * 1080.0 / min(imageSize.width, imageSize.height)
        guard cosine > 0.0, abs(sine) < cosine * 0.5, (0.2...3.0).contains(width) else { return nil }
        return SDVXProjection(values: [
            cosine, -sine, first.target.x - cosine * first.source.x + sine * first.source.y,
            sine, cosine, first.target.y - sine * first.source.x - cosine * first.source.y,
            0.0, 0.0
        ].map(Double.init))
    }

    private static func matches(for projection: SDVXProjection, in pairs: [Match], tolerance: CGFloat) -> [Match] {
        let origin = projection.apply(.zero), unit = projection.apply(CGPoint(x: 100.0, y: 0.0))
        let scale = hypot(unit.x - origin.x, unit.y - origin.y) / 100.0
        guard scale > 0.0, scale.isFinite else { return [] }
        return pairs.compactMap { pair in
            let expected = projection.apply(pair.source)
            let error = hypot(pair.target.x - expected.x, pair.target.y - expected.y) / scale
            return error <= tolerance ? Match(source: pair.source, target: pair.target, error: error) : nil
        }
    }

    private static func homography(_ matches: [Match], imageSize: CGSize) -> SDVXProjection? {
        let unit = Double(max(imageSize.width, imageSize.height)), span = 1000.0
        var normal = [[Double]](repeating: [Double](repeating: 0.0, count: 9), count: 8)
        func accumulate(_ row: [Double], _ value: Double) {
            for left in 0..<8 {
                for right in 0..<8 { normal[left][right] += row[left] * row[right] }
                normal[left][8] += row[left] * value
            }
        }
        for match in matches {
            let posX = Double(match.source.x) / span, posY = Double(match.source.y) / span
            let targetX = Double(match.target.x) / unit, targetY = Double(match.target.y) / unit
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
