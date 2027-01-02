import CoreGraphics
import Foundation

struct IIDXJudgementReader: Sendable {
    private let regions: [DetectedRegion]
    private let image: CGImage

    static func refine(_ regions: [DetectedRegion], in image: CGImage) async -> [DetectedRegion] {
        let reader = Self(regions: regions, image: image)
        var output = regions
        func update(_ name: String, _ value: Int) {
            guard let index = output.firstIndex(where: { $0.label == name }) else { return }
            let region = output[index]
            output[index] = DetectedRegion(label: name, text: String(value), box: region.box,
                                           confidence: region.confidence)
        }
        await reader.refineScore(update: update)
        await reader.refineGood(update: update)
        await reader.refineMisses(update: update)
        return output
    }

    private func number(_ name: String) -> Int? {
        guard let text = regions.first(where: { $0.label == name })?.text,
              let value = Int(text), (0...9999).contains(value) else { return nil }
        return value
    }

    private func alternatives(
        _ name: String,
        offsets: [(CGFloat, CGFloat)] = [(0.06, 0.1), (0.12, 0), (-0.05, 0), (0, -0.14)]
    ) async -> [Int] {
        guard let region = regions.first(where: { $0.label == name }) else { return [] }
        let width = CGFloat(image.width), height = CGFloat(image.height)
        let box = region.box
        let rect = CGRect(x: box.minX * width, y: (1 - box.maxY) * height,
                          width: box.width * width, height: box.height * height)
        var values = [number(name)].compactMap { $0 }
        let primary = await recognizeCrops(offsets.map { horizontal, vertical in
            image.cropping(to: rect.insetBy(dx: -horizontal * rect.width, dy: -vertical * rect.height).integral)
        })
        values.append(contentsOf: primary)
        if values.isEmpty {
            let factors: [CGFloat] = [0.25, 0.5, 0.8]
            let fallback = await recognizeCrops(factors.map { factor in
                image.cropping(to: rect.insetBy(dx: -factor * rect.height, dy: -0.1 * rect.height).integral)
            })
            values.append(contentsOf: fallback)
        }
        return values
    }

    private func refineScore(update: (String, Int) -> Void) async {
        if let score = number("score_now"), score > 0,
           let perfect = number("judge_pgreat"), let great = number("judge_great"),
           2 * perfect + great != score {
            async let perfectsTask = alternatives("judge_pgreat")
            async let greatsTask = alternatives("judge_great")
            let (perfects, greats) = await (perfectsTask, greatsTask)
            let pairs = Set(perfects.filter { greats.contains(score - 2 * $0) })
            if pairs.count == 1, let match = pairs.first {
                update("judge_pgreat", match)
                update("judge_great", score - 2 * match)
            } else if pairs.isEmpty, score % 10 == 1, consensus(perfects) == perfect,
                      greats.contains(score / 10 - 2 * perfect),
                      consensus(await alternatives("score_now")) == score / 10 {
                update("score_now", score / 10)
                update("judge_great", score / 10 - 2 * perfect)
            } else if pairs.isEmpty, let stable = consensus(greats), stable <= score,
                      (score - stable).isMultiple(of: 2),
                      let previous = number("score_prev"), let delta = number("score_delta"),
                      abs(score - previous) == delta {
                update("judge_pgreat", (score - stable) / 2)
                update("judge_great", stable)
            } else if pairs.isEmpty, great > score {
                var candidates = Set(greats.filter { $0 <= score && (score - $0).isMultiple(of: 2) })
                if let text = regions.first(where: { $0.label == "notes_count" })?.text,
                   let notes = text.split(separator: " ").first.flatMap({ Int($0) }),
                   let good = number("judge_good"), let miss = number("miss_count_now") {
                    candidates = candidates.filter {
                        let judged = (score + $0) / 2 + good
                        return judged <= notes && notes <= judged + miss
                    }
                }
                if candidates.count == 1, let match = candidates.first {
                    update("judge_pgreat", (score - match) / 2)
                    update("judge_great", match)
                }
            }
        }
    }

    private func refineGood(update: (String, Int) -> Void) async {
        if let good = number("judge_good"), let score = number("score_now"), good > score,
           let perfect = number("judge_pgreat"), let great = number("judge_great"),
           let bad = number("judge_bad"), let poor = number("judge_poor"),
           let notes = regions.first(where: { $0.label == "notes_count" })?.text.split(separator: " ").first,
           let count = Int(notes), perfect + great + good > count,
           let reduced = await alternatives("judge_good").last, reduced < good,
           String(good).hasSuffix(String(reduced)), perfect + great + bad + reduced <= count + poor {
            update("judge_good", reduced)
        } else if let good = number("judge_good"), good > 0,
                  let box = regions.first(where: { $0.label == "judge_good" })?.box,
                  box.height * CGFloat(image.height) < 14 {
            let padded = await alternatives("judge_good", offsets: [(0.12, 0), (0.15, 0.05), (0.2, 0), (0.25, 0)])
            if padded.count == 5, let reading = padded.last, reading != good, reading > 0,
               String(reading).count == String(good).count, padded.dropFirst().allSatisfy({ $0 == reading }) {
                update("judge_good", reading)
            }
        }
    }

    private func refineMisses(update: (String, Int) -> Void) async {
        if number("miss_count_now") == nil || number("judge_poor") == nil,
           let bad = number("judge_bad") {
            async let missesTask = alternatives("miss_count_now")
            async let poorsTask = alternatives("judge_poor")
            let (misses, poors) = await (missesTask, poorsTask)
            let matches = Set(poors.filter { misses.contains($0 + bad) })
            if matches.count == 1, let poor = matches.first {
                update("judge_poor", poor)
                update("miss_count_now", bad + poor)
            }
        }

        if let miss = number("miss_count_now"), let bad = number("judge_bad"), let poor = number("judge_poor"),
           miss != bad + poor {
            async let missesTask = alternatives("miss_count_now")
            async let badsTask = alternatives("judge_bad")
            async let poorsTask = alternatives("judge_poor")
            let (misses, bads, poors) = await (missesTask, badsTask, poorsTask)
            let pairs = Set(bads.flatMap { bad in
                poors.filter { misses.contains(bad + $0) }.map { [bad, $0] }
            })
            if pairs.count > 1, consensus(bads) == bad, let total = consensus(misses),
               poors.filter({ $0 == total - bad }).count >= 2 {
                update("miss_count_now", total)
                update("judge_poor", total - bad)
            } else if miss < min(bad, poor), let stableBad = consensus(bads), let stablePoor = consensus(poors) {
                update("miss_count_now", stableBad + stablePoor)
                update("judge_bad", stableBad)
                update("judge_poor", stablePoor)
            } else if pairs.count == 1, let pair = pairs.first {
                update("miss_count_now", pair[0] + pair[1])
                update("judge_bad", pair[0])
                update("judge_poor", pair[1])
            } else if pairs.isEmpty, let total = consensus(misses), let verifiedBad = consensus(bads),
                      total >= verifiedBad, consensus(poors) == nil
                         || String(total - verifiedBad).hasPrefix(String(poor))
                         || confirmedMiss(total, previous: number("miss_count_prev"),
                                          delta: number("miss_count_delta")) {
                update("judge_poor", total - verifiedBad)
            }
        }
    }

    private func recognizeCrops(_ crops: [CGImage?]) async -> [Int] {
        await withTaskGroup(of: (Int, Int?).self) { group in
            for (index, crop) in crops.enumerated() {
                guard let crop else { continue }
                group.addTask {
                    guard let value = await IIDXDigitRecognizer.recognize(cgImage: crop),
                          value <= 9999 else { return (index, nil) }
                    return (index, value)
                }
            }
            var results = [Int?](repeating: nil, count: crops.count)
            for await (index, value) in group {
                results[index] = value
            }
            return results.compactMap { $0 }
        }
    }

    private func confirmedMiss(_ total: Int, previous: Int?, delta: Int?) -> Bool {
        guard let previous, let delta else { return false }
        return abs(total - previous) == delta
    }

    private func consensus(_ values: [Int]) -> Int? {
        values.first { value in values.filter { $0 == value }.count >= 3 }
    }
}
