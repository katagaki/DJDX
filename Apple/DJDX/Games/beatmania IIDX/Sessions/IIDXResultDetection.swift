import Vision

struct IIDXResultDetection: Sendable {
    let label: String
    let confidence: Float
    let box: CGRect

    private static let classNames = [
        "dj_level_now", "dj_level_prev", "clear_type_now", "clear_type_prev",
        "score_now", "score_prev", "score_delta", "miss_count_now", "miss_count_prev",
        "miss_count_delta", "pacemaker_aa", "judge_pgreat", "judge_great", "judge_good",
        "judge_bad", "judge_poor", "song_title", "song_artist", "difficulty_label",
        "notes_count", "stage_label", "combo_break"
    ]

    private static func className(for identifier: String) -> String {
        if let index = Int(identifier), classNames.indices.contains(index) {
            return classNames[index]
        }
        return identifier
    }

    static func prewarm(model: VNCoreMLModel, image: CGImage) {
        let request = VNCoreMLRequest(model: model)
        request.imageCropAndScaleOption = .scaleFill
        _ = try? VNImageRequestHandler(cgImage: image).perform([request])
    }

    static func detect(model: VNCoreMLModel, image: CGImage) async throws -> [Self] {
        let handler = VNImageRequestHandler(cgImage: image)
        func run(_ scaling: VNImageCropAndScaleOption, using handler: VNImageRequestHandler) throws -> [String: Self] {
            let request = VNCoreMLRequest(model: model)
            request.imageCropAndScaleOption = scaling
            try handler.perform([request])
            var grouped: [String: [Self]] = [:]
            for observation in request.results as? [VNRecognizedObjectObservation] ?? [] {
                guard let label = observation.labels.first else { continue }
                let name = className(for: label.identifier)
                grouped[name, default: []].append(Self(label: name, confidence: label.confidence, box: observation.boundingBox))
            }
            var best = grouped.compactMapValues { $0.max { $0.confidence < $1.confidence } }
            if let notes = best["notes_count"] {
                for name in ["song_title", "song_artist"] {
                    let nearby = grouped[name]?.filter { abs($0.box.midY - notes.box.midY) < 5 * notes.box.height }
                    if let match = nearby?.max(by: { $0.confidence < $1.confidence }) {
                        best[name] = match
                    }
                }
            }
            if let top = best["judge_pgreat"], let bottom = best["judge_poor"] {
                let step = (top.box.midY - bottom.box.midY) / 4
                for (index, name) in ["judge_great", "judge_good", "judge_bad"].enumerated() where step > 0 {
                    let center = top.box.midY - CGFloat(index + 1) * step
                    let aligned = grouped[name]?.filter { abs($0.box.midY - center) < step * 0.45 }
                    if let match = aligned?.max(by: { $0.confidence < $1.confidence }) {
                        best[name] = match
                    }
                }
            }
            return best
        }

        var best = try run(.scaleFill, using: handler)
        if best["score_now"] == nil || best["notes_count"] == nil || best["song_title"] == nil,
           best["judge_pgreat"] != nil, best["judge_great"] != nil || best["judge_poor"] != nil,
           let retry = try? run(.scaleFit, using: handler) {
            best.merge(retry) { original, _ in original }
        }
        if best["song_title"] == nil || best["difficulty_label"] == nil || best["notes_count"] == nil,
           let bottom = best["judge_poor"]?.box, let score = best["score_now"]?.box {
            let width = CGFloat(image.width)
            let height = CGFloat(image.height)
            let inset = max(0, bottom.minY - 0.12)
            let rect = CGRect(x: 0, y: 0, width: width, height: height * (1 - inset)).integral
            if inset > 0.05, let cropped = image.cropping(to: rect),
               let retry = try? run(.scaleFill, using: VNImageRequestHandler(cgImage: cropped)),
               let other = retry["score_now"], abs(other.box.midX - score.midX) < 0.08 {
                let ratio = rect.height / height
                for key in ["song_title", "song_artist", "difficulty_label", "notes_count"] {
                    guard let found = retry[key], best[key] == nil || found.confidence > (best[key]?.confidence ?? 0) else { continue }
                    var box = found.box
                    box.origin.y = 1 - ratio + box.minY * ratio
                    box.size.height *= ratio
                    if key == "song_title", let notes = best["notes_count"]?.box,
                       box.midY < notes.midY || box.midY > notes.midY + 5 * notes.height { continue }
                    best[key] = Self(label: key, confidence: found.confidence, box: box)
                }
            }
        }
        if best["difficulty_label"] == nil, best["notes_count"] == nil,
           let artist = best["song_artist"]?.box, let title = best["song_title"]?.box,
           artist.midX > 0.8, artist.midY < 0.15, image.width <= image.height * 5 / 4 {
            let height = title.midY - artist.midY
            if (0.015...0.06).contains(height) {
                let box = CGRect(x: artist.midX - 4.5 * height, y: artist.minY - 1.5 * height,
                                 width: 5 * height, height: 1.4 * height)
                best["difficulty_label"] = Self(label: "difficulty_label", confidence: 0, box: box)
            }
        }
        if best["notes_count"] == nil, let difficulty = best["difficulty_label"]?.box,
           difficulty.width > 2.5 * difficulty.height {
            let height = difficulty.height
            if let title = best["song_title"], abs(title.box.midX - difficulty.maxX) > difficulty.width * 2 {
                best.removeValue(forKey: "song_title")
            }
            let box = CGRect(x: difficulty.maxX + difficulty.width * 0.6, y: difficulty.midY - height / 2,
                             width: difficulty.width, height: height)
            best["notes_count"] = Self(label: "notes_count", confidence: 0, box: box)
        }
        if best["difficulty_label"] == nil, let notes = best["notes_count"]?.box,
           notes.minX > notes.width * 1.4 {
            let box = CGRect(x: notes.minX - notes.width * 1.25, y: notes.minY,
                             width: notes.width, height: notes.height)
            best["difficulty_label"] = Self(label: "difficulty_label", confidence: 0, box: box)
        }
        if best["song_artist"] == nil, let notes = best["notes_count"], let difficulty = best["difficulty_label"] {
            let height = notes.box.height
            let center = (notes.box.minX + difficulty.box.maxX) / 2
            let box = CGRect(x: center - notes.box.width, y: notes.box.maxY - 0.08 * height,
                             width: 2 * notes.box.width, height: height)
            best["song_artist"] = Self(label: "song_artist", confidence: 0, box: box)
        }
        if best["song_title"] == nil, let artist = best["song_artist"], let notes = best["notes_count"],
           abs(artist.box.midY - notes.box.midY) < 2 * notes.box.height {
            let height = notes.box.height
            let inset = notes.confidence == 0 && notes.box.midX > 1 ? 0.15 : -0.2
            let box = CGRect(x: artist.box.midX - 3 * height, y: artist.box.maxY + inset * height,
                             width: 6 * height, height: 1.4 * height)
            best["song_title"] = Self(label: "song_title", confidence: 0, box: box)
        }
        return Array(best.values)
    }
}
