import CoreImage
import CoreML
import ImageIO
import Vision

enum IIDXResultReaderError: Error {
    case modelUnavailable
    case invalidImage
}

enum IIDXResultReader {

    static let maxDimension: CGFloat = 2048.0

    private static let titleLabels: Set<String> = ["song_title", "song_artist"]
    private static let unusedTextLabels: Set<String> = ["dj_level_prev", "pacemaker_aa", "clear_type_prev"]
    private static let auxiliaryDigitLabels: Set<String> = [
        "score_prev", "score_delta", "miss_count_prev", "miss_count_delta"
    ]
    private static let retryLabels: Set<String> = [
        "score_now", "score_prev", "score_delta",
        "miss_count_now", "miss_count_prev", "miss_count_delta",
        "judge_pgreat", "judge_great", "judge_good", "judge_bad", "judge_poor",
        "notes_count", "difficulty_label", "play_style"
    ]

    static let digitLabels: Set<String> = [
        "score_now", "score_prev", "score_delta",
        "miss_count_now", "miss_count_prev", "miss_count_delta",
        "judge_pgreat", "judge_great", "judge_good", "judge_bad", "judge_poor",
        "notes_count", "combo_break"
    ]

    private static let retryContext = CIContext(
        options: [.workingColorSpace: NSNull(), .cacheIntermediates: false]
    )

    nonisolated(unsafe) private static let vnModel: VNCoreMLModel? = {
        let configuration = MLModelConfiguration()
        configuration.computeUnits = .all
        guard let url = Bundle.main.url(forResource: "IIDXResultDetector", withExtension: "mlmodelc"),
              let detector = try? MLModel(contentsOf: url, configuration: configuration) else { return nil }
        return try? VNCoreMLModel(for: detector)
    }()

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
            if let vnModel {
                group.addTask { IIDXResultDetection.prewarm(model: vnModel, image: image) }
            }
            group.addTask { _ = await IIDXDigitRecognizer.recognize(cgImage: image) }
            group.addTask { _ = await IIDXRankRecognizer.classify(cgImage: image) }
            group.addTask { IIDXPlayStyleRecognizer.prewarm(cgImage: image) }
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
        guard let image = uprightCGImage(from: imageData, maxDimension: maxDimension) else {
            throw IIDXResultReaderError.invalidImage
        }
        return try await detect(cgImage: image)
    }

    static func detect(cgImage image: CGImage) async throws -> [DetectedRegion] {
        let original = try await readRegions(image)
        func value(_ key: String, in rows: [DetectedRegion]) -> Int? {
            rows.first { $0.label == key }.flatMap { Int($0.text) }
        }
        guard let score = value("score_now", in: original),
              let perfect = value("judge_pgreat", in: original) else { return original }
        let skewed = image.width > image.height * 2 && score == 0 && perfect == 0
        let truncated = score > 0 && score < 2 * perfect && image.width < 900
        guard skewed || truncated else { return original }

        @Sendable func retry(scale: CGFloat = 1, shear: CGFloat = 0, contrast: Double = 1) async throws -> [DetectedRegion] {
            let transformed = CIImage(cgImage: image)
                .transformed(by: CGAffineTransform(a: 1, b: 0, c: -shear, d: scale, tx: 0, ty: 0))
                .applyingFilter("CIColorControls", parameters: ["inputContrast": contrast])
            guard let cg = retryContext.createCGImage(transformed, from: transformed.extent) else { return [] }
            return try await readRegions(cg, labels: retryLabels)
        }
        var result = original
        func assign(_ key: String, _ number: Int) {
            let box = original.first { $0.label == key }?.box ?? .zero
            result.removeAll { $0.label == key }
            result.append(DetectedRegion(label: key, text: String(number), box: box, confidence: 0))
        }
        if truncated {
            let enhanced = try await retry(contrast: 2.5)
            guard let ex = value("score_now", in: enhanced), let pg = value("judge_pgreat", in: enhanced),
                  let great = value("judge_great", in: original), ex == 2 * pg + great,
                  pg > perfect, pg % 1000 == perfect else { return original }
            assign("score_now", ex)
            assign("judge_pgreat", pg)
            let shifted = try await retry(scale: 1.5, shear: 0.25, contrast: 2.5)
            for key in ["judge_good", "judge_bad", "judge_poor"] where value(key, in: original) == nil {
                if let number = value(key, in: shifted) { assign(key, number) }
            }
        } else {
            async let enhancedTask = retry(contrast: 2.5)
            async let stretchedTask = retry(scale: 1.5)
            async let alignedTask = retry(scale: 1.5, shear: 0.25)
            async let tallTask = retry(scale: 2, shear: 0.25)
            let (enhanced, stretched, aligned, tall) = try await (
                enhancedTask, stretchedTask, alignedTask, tallTask
            )
            guard let ex = value("score_now", in: tall), let great = value("judge_great", in: aligned),
                  ex > great, (ex - great).isMultiple(of: 2),
                  let good = value("judge_good", in: aligned), good == value("judge_good", in: stretched),
                  let bad = value("judge_bad", in: aligned), bad == value("judge_bad", in: stretched),
                  let poor = value("judge_poor", in: enhanced),
                  let style = stretched.first(where: { $0.label == "play_style" }),
                  ex <= 10000, great > 0, good >= 0, bad >= 0, poor >= 0,
                  original.allSatisfy({ $0.label != "play_style" || $0.text == style.text }) else { return original }
            assign("score_now", ex)
            assign("judge_pgreat", (ex - great) / 2)
            assign("judge_great", great)
            assign("judge_good", good)
            assign("judge_bad", bad)
            assign("judge_poor", poor)
            assign("miss_count_now", bad + poor)
            result.removeAll { $0.label == "play_style" || $0.label == "dj_level_now" }
            result.append(DetectedRegion(label: style.label, text: style.text, box: style.box, confidence: 0))
        }
        return result
    }

    private static func readRegions(_ image: CGImage, labels: Set<String>? = nil) async throws -> [DetectedRegion] {
        guard let vnModel else { throw IIDXResultReaderError.modelUnavailable }

        let detections = try await IIDXResultDetection.detect(model: vnModel, image: image)

        var regions: [DetectedRegion] = []
        regions.reserveCapacity(detections.count + 1)

        let mergedTitlePair: (title: IIDXResultDetection, artist: IIDXResultDetection, union: CGRect)? = {
            guard labels == nil || (labels!.contains("song_title") && labels!.contains("song_artist")),
                  let title = detections.first(where: { $0.label == "song_title" }),
                  let artist = detections.first(where: { $0.label == "song_artist" }),
                  title.box.midY > artist.box.midY else { return nil }
            let union = title.box.union(artist.box)
            let horizontallyClose = max(title.box.minX, artist.box.minX)
                <= min(title.box.maxX, artist.box.maxX) + max(title.box.width, artist.box.width) * 0.25
            guard horizontallyClose,
                  union.height <= (title.box.height + artist.box.height) * 2.5 else { return nil }
            return (title, artist, union)
        }()

        let mergedAsciiPair: (difficulty: IIDXResultDetection, clearType: IIDXResultDetection)? = {
            guard labels == nil || (labels!.contains("difficulty_label") && labels!.contains("clear_type_now")),
                  let difficulty = detections.first(where: { $0.label == "difficulty_label" }),
                  let clearType = detections.first(where: { $0.label == "clear_type_now" }) else { return nil }
            return (difficulty, clearType)
        }()

        let notesDet = detections.first { $0.label == "notes_count" }
        let stageDet = detections.first { $0.label == "stage_label" }
        let scoreBox = detections.first { $0.label == "score_now" }?.box
        let difficultyBox = detections.first { $0.label == "difficulty_label" }?.box
        let shouldReadNotes = notesDet != nil && (labels?.contains("notes_count") ?? true)
        let shouldReadStage = stageDet != nil && (labels?.contains("stage_label") ?? true)

        let readDetections = await withTaskGroup(of: [DetectedRegion].self, returning: [DetectedRegion].self) { group in
            if let notesDet {
                group.addTask {
                    var batch: [DetectedRegion] = []
                    let style = IIDXPlayStyleRecognizer.recognize(
                        in: image, notes: notesDet.box, score: scoreBox, difficulty: difficultyBox
                    )
                    let hasStyle = style != nil
                    if let style { batch.append(style) }
                    if shouldReadNotes {
                        let (text, failed) = await read(notesDet, in: image, hasPlayStyle: hasStyle)
                        batch.append(DetectedRegion(
                            label: notesDet.label,
                            text: text,
                            box: notesDet.box,
                            confidence: notesDet.confidence,
                            recognitionFailed: failed
                        ))
                    } else {
                        batch.append(DetectedRegion(
                            label: notesDet.label, text: "", box: notesDet.box, confidence: notesDet.confidence
                        ))
                    }
                    if let stageDet {
                        if !hasStyle && shouldReadStage {
                            let (text, failed) = await read(stageDet, in: image, hasPlayStyle: false)
                            batch.append(DetectedRegion(
                                label: stageDet.label,
                                text: text,
                                box: stageDet.box,
                                confidence: stageDet.confidence,
                                recognitionFailed: failed
                            ))
                        } else {
                            batch.append(DetectedRegion(
                                label: stageDet.label, text: "", box: stageDet.box, confidence: stageDet.confidence
                            ))
                        }
                    }
                    return batch
                }
            } else if let stageDet {
                if shouldReadStage {
                    group.addTask {
                        let (text, failed) = await read(stageDet, in: image, hasPlayStyle: false)
                        return [DetectedRegion(
                            label: stageDet.label,
                            text: text,
                            box: stageDet.box,
                            confidence: stageDet.confidence,
                            recognitionFailed: failed
                        )]
                    }
                } else {
                    regions.append(DetectedRegion(
                        label: stageDet.label, text: "", box: stageDet.box, confidence: stageDet.confidence
                    ))
                }
            }

            if let pair = mergedTitlePair {
                group.addTask {
                    await readTitleAndArtist(title: pair.title, artist: pair.artist, union: pair.union, in: image)
                }
            }
            if let pair = mergedAsciiPair {
                group.addTask {
                    await readDifficultyAndClearType(difficulty: pair.difficulty, clearType: pair.clearType, in: image)
                }
            }
            for detection in detections {
                if detection.label == "notes_count" || detection.label == "stage_label" { continue }
                if mergedTitlePair != nil && titleLabels.contains(detection.label) { continue }
                if mergedAsciiPair != nil && (detection.label == "difficulty_label" || detection.label == "clear_type_now") {
                    continue
                }
                let shouldSkip = unusedTextLabels.contains(detection.label)
                    || auxiliaryDigitLabels.contains(detection.label)
                    || (labels.map { !$0.contains(detection.label) } ?? false)
                if shouldSkip {
                    regions.append(DetectedRegion(
                        label: detection.label,
                        text: "",
                        box: detection.box,
                        confidence: detection.confidence
                    ))
                    continue
                }
                group.addTask {
                    let (text, failed) = await read(detection, in: image, hasPlayStyle: false)
                    return [DetectedRegion(
                        label: detection.label,
                        text: text,
                        box: detection.box,
                        confidence: detection.confidence,
                        recognitionFailed: failed
                    )]
                }
            }
            var collected: [DetectedRegion] = []
            collected.reserveCapacity(detections.count + 1)
            for await batch in group {
                collected.append(contentsOf: batch)
            }
            return collected
        }
        regions.append(contentsOf: readDetections)
        let notesUsedDigitRecognizer = shouldReadNotes && regions.contains { $0.label == "play_style" }
        if notesUsedDigitRecognizer,
           let index = regions.firstIndex(where: { $0.label == "notes_count" }) {
            let count = Int(regions[index].text)
            let score = regions.first(where: { $0.label == "score_now" }).flatMap { Int($0.text) }
            let pg = regions.first(where: { $0.label == "judge_pgreat" }).flatMap { Int($0.text) }
            let gr = regions.first(where: { $0.label == "judge_great" }).flatMap { Int($0.text) }
            let gd = regions.first(where: { $0.label == "judge_good" }).flatMap { Int($0.text) }
            let bd = regions.first(where: { $0.label == "judge_bad" }).flatMap { Int($0.text) }
            let pr = regions.first(where: { $0.label == "judge_poor" }).flatMap { Int($0.text) }
            let judged = (pg ?? 0) + (gr ?? 0) + (gd ?? 0) + (bd ?? 0)
            let plausible = count.map { value in
                (100...5000).contains(value)
                    && (score == nil || score! <= value * 2)
                    && (pg == nil || gr == nil || gd == nil || bd == nil || value >= judged)
                    && (pg == nil || gr == nil || gd == nil || bd == nil || pr == nil || value <= judged + pr!)
            } ?? false
            if !plausible, let notesDet = detections.first(where: { $0.label == "notes_count" }) {
                let (text, failed) = await read(notesDet, in: image, hasPlayStyle: false)
                regions[index] = DetectedRegion(
                    label: notesDet.label,
                    text: text,
                    box: notesDet.box,
                    confidence: notesDet.confidence,
                    recognitionFailed: failed
                )
            }
        }
        if !regions.contains(where: { $0.label == "play_style" }),
           let difficulty = regions.first(where: { $0.label == "difficulty_label" }),
           let score = regions.first(where: { $0.label == "score_now" }) {
            let notes = regions.first { $0.label == "notes_count" }
            var badge = notes?.text.uppercased().prefix(while: { $0.isLetter }) ?? ""
            if let notes, notes.confidence > 0, difficulty.confidence > 0,
               score.box.midX > notes.box.maxX,
               notes.box.minX - difficulty.box.maxX > 1.15 * notes.box.width,
               abs(notes.box.midY - difficulty.box.midY) < notes.box.height {
                let box = notes.box.offsetBy(dx: -notes.box.width, dy: 0)
                if let crop = crop(box, from: image, tight: true) {
                    let result = await ocrText(enlarged(crop), languages: IIDXSessionTextRecognizer.numericLanguages)
                    if ["NORMAL", "HYPER", "ANOTHER", "LEGGENDARIA"].contains(where: result.text.uppercased().contains),
                       let index = regions.firstIndex(where: { $0.label == "difficulty_label" }) {
                        regions[index] = DetectedRegion(label: difficulty.label, text: result.text, box: box, confidence: 0)
                        badge = "SP"
                    }
                }
            } else if let notes, notes.box.maxX < difficulty.box.minX, score.box.midX > difficulty.box.maxX {
                badge = "SP"
            } else if difficulty.text.uppercased() == "DP" || badge.hasPrefix("DP") {
                badge = "DP"
            } else if badge != "SP", badge != "DP", notes?.confidence == 0 {
                let box = difficulty.box
                let width = box.width * 0.7
                let left = CGRect(x: box.minX - width, y: box.minY, width: width, height: box.height)
                if let crop = crop(left, from: image, tight: true) {
                    let result = await ocrText(enlarged(crop), languages: IIDXSessionTextRecognizer.numericLanguages)
                    badge = result.text.uppercased().prefix(while: { $0.isLetter })
                }
            }
            if badge == "SP" || badge == "DP" {
                let style = badge == "DP" ? "DP" : score.box.midX < difficulty.box.midX ? "SP 1P" : "SP 2P"
                regions.append(DetectedRegion(label: "play_style", text: style, box: difficulty.box, confidence: 0))
            }
        }
        if !regions.contains(where: { ["play_style", "notes_count", "difficulty_label"].contains($0.label) }),
           let title = regions.first(where: { $0.label == "song_title" }),
           let score = regions.first(where: { $0.label == "score_now" }),
           title.box.midY < 0.15, title.box.midX < 0.45, score.box.midX > 0.6 {
            regions.append(DetectedRegion(label: "play_style", text: "SP 2P", box: title.box, confidence: 0))
        }
        if let index = regions.firstIndex(where: { $0.label == "notes_count" }),
           let title = regions.first(where: { $0.label == "song_title" })?.text,
           title.isEmpty || title.uppercased() == "FAILED",
           let crop = crop(regions[index].box, from: image, tight: true),
           let count = await IIDXDigitRecognizer.recognize(cgImage: enlarged(crop)),
           (100...5000).contains(count),
           let score = regions.first(where: { $0.label == "score_now" }).flatMap({ Int($0.text) }),
           score <= count * 2,
           let old = Int(regions[index].text.prefix(while: { $0.isNumber })), old < score / 2 {
            let original = regions[index]
            regions[index] = DetectedRegion(label: original.label, text: String(count), box: original.box,
                                            confidence: original.confidence)
        }
        func intValue(_ label: String) -> Int? {
            guard let text = regions.first(where: { $0.label == label })?.text,
                  let value = Int(text), (0...9999).contains(value) else { return nil }
            return value
        }
        func populateAuxiliary(_ targetLabels: [String]) async {
            let pending = detections.filter { det in
                targetLabels.contains(det.label)
                    && (labels?.contains(det.label) ?? true)
                    && regions.first(where: { $0.label == det.label })?.text.isEmpty == true
            }
            guard !pending.isEmpty else { return }
            let resolved = await withTaskGroup(of: (String, String, Bool).self) { group in
                for det in pending {
                    group.addTask {
                        let (text, failed) = await read(det, in: image)
                        return (det.label, text, failed)
                    }
                }
                var out: [(String, String, Bool)] = []
                for await item in group { out.append(item) }
                return out
            }
            for (label, text, failed) in resolved {
                if let index = regions.firstIndex(where: { $0.label == label }) {
                    let orig = regions[index]
                    regions[index] = DetectedRegion(
                        label: orig.label, text: text, box: orig.box,
                        confidence: orig.confidence, recognitionFailed: failed
                    )
                }
            }
        }
        let scoreMatchesJudges: Bool = {
            guard let score = intValue("score_now"),
                  let perfect = intValue("judge_pgreat"),
                  let great = intValue("judge_great") else { return false }
            return 2 * perfect + great == score
        }()
        if !scoreMatchesJudges {
            await populateAuxiliary(["score_prev", "score_delta"])
        }
        if let index = regions.firstIndex(where: { $0.label == "score_now" }),
           let score = crop(regions[index].box, from: image, tight: true),
           let corrected = await IIDXEXScore.correction(for: regions, crop: score) {
            let original = regions[index]
            regions[index] = DetectedRegion(label: original.label, text: String(corrected),
                                            box: original.box, confidence: original.confidence)
        }
        if !regions.contains(where: { $0.label == "clear_type_now" && !$0.text.isEmpty }),
           let previous = regions.first(where: { $0.label == "clear_type_prev" }),
           let score = regions.first(where: { $0.label == "score_now" })?.box,
           let best = regions.first(where: { $0.label == "score_prev" })?.box, score.midX > best.midX {
            let box = previous.box.offsetBy(dx: score.midX - best.midX, dy: score.midY - best.midY)
            if let crop = crop(box, from: image, tight: false) {
                let retry = await ocrText(enlarged(crop), languages: IIDXSessionTextRecognizer.numericLanguages)
                if !retry.text.isEmpty {
                    regions.removeAll { $0.label == "clear_type_now" }
                    regions.append(DetectedRegion(label: "clear_type_now", text: retry.text, box: box, confidence: 0))
                }
            }
        }
        if let index = regions.firstIndex(where: { $0.label == "clear_type_now" }),
           let score = regions.first(where: { $0.label == "score_now" })?.box,
           let best = regions.first(where: { $0.label == "score_prev" })?.box,
           score.midX > best.midX {
            let current = regions[index].box
            let previous = regions.first(where: { $0.label == "clear_type_prev" })?.box ?? current
            let overlaps = previous.contains(CGPoint(x: current.midX, y: current.midY))
            if score.midX - best.midX > previous.width * 0.75,
               current.maxX < score.minX || (overlaps && previous.midX < score.minX) {
                let box = previous.offsetBy(dx: score.midX - best.midX, dy: score.midY - best.midY)
                    .insetBy(dx: -previous.width * 0.16, dy: -previous.height * 0.25)
                if let crop = crop(box, from: image, tight: true) {
                    let retry = await ocrText(enlarged(crop), languages: IIDXSessionTextRecognizer.numericLanguages)
                    if !retry.text.isEmpty {
                        regions[index] = DetectedRegion(label: "clear_type_now", text: retry.text, box: box, confidence: 0)
                    }
                }
            }
        }
        if let miss = intValue("miss_count_now"),
           let bad = intValue("judge_bad"),
           let poor = intValue("judge_poor"),
           miss != bad + poor {
            await populateAuxiliary(["miss_count_prev", "miss_count_delta"])
        }
        return await IIDXJudgementReader.refine(regions, in: image)
    }

    private static func readTitleAndArtist(
        title: IIDXResultDetection,
        artist: IIDXResultDetection,
        union: CGRect,
        in image: CGImage
    ) async -> [DetectedRegion] {
        guard let unionCrop = crop(union, from: image, tight: false) else {
            return [
                DetectedRegion(label: title.label, text: "", box: title.box, confidence: title.confidence),
                DetectedRegion(label: artist.label, text: "", box: artist.box, confidence: artist.confidence)
            ]
        }
        let padY = union.height * 0.10
        let cropMinY = max(0, union.minY - padY)
        let cropMaxY = min(1, union.maxY + padY)
        let cropHeight = max(1e-6, cropMaxY - cropMinY)
        let splitY = (title.box.minY + artist.box.maxY) / 2.0

        var titleLines: [OCRLine] = []
        var artistLines: [OCRLine] = []
        var failed = false
        do {
            let lines = try await IIDXSessionTextRecognizer.recognize(
                cgImage: unionCrop,
                languages: IIDXSessionTextRecognizer.titleLanguages
            )
            for line in lines {
                let imageMidY = cropMinY + line.box.midY * cropHeight
                if imageMidY >= splitY {
                    titleLines.append(line)
                } else {
                    artistLines.append(line)
                }
            }
        } catch {
            failed = true
        }

        func format(_ lines: [OCRLine]) -> String {
            lines
                .sorted { $0.box.height > $1.box.height }
                .map { $0.text.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
                .joined(separator: "\n")
        }

        var titleText = format(titleLines)
        var titleFailed = failed
        if titleText.isEmpty || titleText.count == 1,
           let tightCrop = Self.crop(title.box, from: image, tight: true) {
            let retry = await ocrText(enlarged(tightCrop), languages: IIDXSessionTextRecognizer.titleLanguages)
            if retry.text.count > titleText.count {
                titleText = retry.text
                titleFailed = retry.failed
            }
        }

        var artistText = format(artistLines)
        var artistFailed = failed
        if artistText.isEmpty,
           let tightCrop = Self.crop(artist.box, from: image, tight: true) {
            let retry = await ocrText(enlarged(tightCrop), languages: IIDXSessionTextRecognizer.titleLanguages)
            if retry.text.count > artistText.count {
                artistText = retry.text
                artistFailed = retry.failed
            }
        }

        return [
            DetectedRegion(label: title.label, text: titleText, box: title.box,
                           confidence: title.confidence, recognitionFailed: titleFailed),
            DetectedRegion(label: artist.label, text: artistText, box: artist.box,
                           confidence: artist.confidence, recognitionFailed: artistFailed)
        ]
    }

    private static func readDifficultyAndClearType(
        difficulty: IIDXResultDetection,
        clearType: IIDXResultDetection,
        in image: CGImage
    ) async -> [DetectedRegion] {
        guard let diffCrop = crop(difficulty.box, from: image, tight: false),
              let clearCrop = crop(clearType.box, from: image, tight: false),
              let combined = stackVertically(top: diffCrop, bottom: clearCrop) else {
            async let diffRead = read(difficulty, in: image)
            async let clearRead = read(clearType, in: image)
            let (diff, clear) = await (diffRead, clearRead)
            return [
                DetectedRegion(label: difficulty.label, text: diff.text, box: difficulty.box,
                               confidence: difficulty.confidence, recognitionFailed: diff.failed),
                DetectedRegion(label: clearType.label, text: clear.text, box: clearType.box,
                               confidence: clearType.confidence, recognitionFailed: clear.failed)
            ]
        }

        var diffLines: [OCRLine] = []
        var clearLines: [OCRLine] = []
        var failed = false
        do {
            let lines = try await IIDXSessionTextRecognizer.recognize(
                cgImage: combined.image,
                languages: IIDXSessionTextRecognizer.numericLanguages
            )
            for line in lines {
                if line.box.midY >= combined.splitY {
                    diffLines.append(line)
                } else {
                    clearLines.append(line)
                }
            }
        } catch {
            failed = true
        }

        func format(_ lines: [OCRLine]) -> String {
            lines
                .sorted { $0.box.height > $1.box.height }
                .map { $0.text.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
                .joined(separator: "\n")
        }

        var diffText = format(diffLines)
        var diffFailed = failed
        if diffText.isEmpty || !diffText.contains(where: \.isNumber) {
            let retry = await ocrText(diffCrop, languages: IIDXSessionTextRecognizer.numericLanguages)
            if retry.text.contains(where: \.isNumber) || retry.text.count > diffText.count {
                diffText = retry.text
                diffFailed = retry.failed
            }
        }
        if diffText.isEmpty, let tightCrop = Self.crop(difficulty.box, from: image, tight: true) {
            let retry = await ocrText(enlarged(tightCrop), languages: IIDXSessionTextRecognizer.numericLanguages)
            if retry.text.count > diffText.count {
                diffText = retry.text
                diffFailed = retry.failed
            }
        }

        var clearText = format(clearLines)
        var clearFailed = failed
        let clearUpper = clearText.uppercased()
        let clearLooksValid = clearUpper.contains("CLEAR") || clearUpper.contains("FAIL")
            || clearUpper.contains("COMBO") || clearUpper.contains("PLAY")
        if !clearLooksValid {
            let retry = await ocrText(clearCrop, languages: IIDXSessionTextRecognizer.numericLanguages)
            if !retry.text.isEmpty {
                clearText = retry.text
                clearFailed = retry.failed
            }
        }
        if clearText.uppercased().contains("M-CLEAR"),
           let tightCrop = Self.crop(clearType.box, from: image, tight: true) {
            let retry = await ocrText(tightCrop, languages: IIDXSessionTextRecognizer.numericLanguages)
            if retry.text.uppercased().contains("H-CLEAR") {
                clearText = retry.text
                clearFailed = retry.failed
            }
        }

        return [
            DetectedRegion(label: difficulty.label, text: diffText, box: difficulty.box,
                           confidence: difficulty.confidence, recognitionFailed: diffFailed),
            DetectedRegion(label: clearType.label, text: clearText, box: clearType.box,
                           confidence: clearType.confidence, recognitionFailed: clearFailed)
        ]
    }

    private static func stackVertically(top: CGImage, bottom: CGImage) -> (image: CGImage, splitY: CGFloat)? {
        let pad = 16
        let width = max(top.width, bottom.width) + pad * 2
        let height = top.height + bottom.height + pad * 3
        guard width > 0, height > 0, let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ) else { return nil }
        context.setFillColor(red: 0, green: 0, blue: 0, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.draw(bottom, in: CGRect(x: pad, y: pad, width: bottom.width, height: bottom.height))
        context.draw(top, in: CGRect(x: pad, y: pad * 2 + bottom.height, width: top.width, height: top.height))
        guard let image = context.makeImage() else { return nil }
        let splitY = (CGFloat(bottom.height) + 1.5 * CGFloat(pad)) / CGFloat(height)
        return (image, splitY)
    }

    private static func read(
        _ detection: IIDXResultDetection,
        in image: CGImage,
        hasPlayStyle: Bool = false
    ) async -> (text: String, failed: Bool) {
        let tight = IIDXDigitRecognizer.tightLabels.contains(detection.label)
        guard let crop = crop(detection.box, from: image, tight: tight) else { return ("", false) }
        if detection.label == "dj_level_now" {
            let aspectRatio = (detection.box.width * CGFloat(image.width))
                / max(1, detection.box.height * CGFloat(image.height))
            let grade = await IIDXRankRecognizer.classify(cgImage: crop)
            return (IIDXRankRecognizer.resolveAFamily(grade, aspectRatio: aspectRatio) ?? "", false)
        }
        if detection.label == "notes_count" {
            if hasPlayStyle,
               let value = await IIDXDigitRecognizer.recognize(cgImage: crop),
               (100...5000).contains(value) {
                return (String(value), false)
            }
            let text = await ocrText(enlarged(crop), languages: IIDXSessionTextRecognizer.numericLanguages)
            if text.text.range(of: #"[0-9]{3,4}"#, options: .regularExpression) != nil { return text }
            if let digits = crop.cropping(to: CGRect(x: 0, y: 0, width: crop.width / 2, height: crop.height)),
               let value = await IIDXDigitRecognizer.recognize(cgImage: digits) {
                if value >= 100 { return (String(value), false) }
                return await ocrText(enlarged(digits), languages: IIDXSessionTextRecognizer.numericLanguages)
            }
            return text
        }
        if titleLabels.contains(detection.label) || detection.label == "difficulty_label" {
            let languages = titleLabels.contains(detection.label)
                ? IIDXSessionTextRecognizer.titleLanguages : IIDXSessionTextRecognizer.numericLanguages
            let result = await ocrText(crop, languages: languages)
            if result.text.isEmpty || (detection.label == "song_title" && result.text.count == 1),
               let tightCrop = Self.crop(detection.box, from: image, tight: true) {
                let retry = await ocrText(enlarged(tightCrop), languages: languages)
                if retry.text.count > result.text.count { return retry }
            }
            return result
        }
        if detection.label.hasPrefix("judge_"), image.width <= 640 {
            let box = detection.box
            let inset = box.insetBy(dx: -0.1 * box.width, dy: 0.1 * box.height)
            if detection.label == "judge_good", let adjusted = Self.crop(inset, from: image, tight: true),
               let value = await IIDXDigitRecognizer.recognize(cgImage: enlarged(adjusted)) {
                return (String(value), false)
            }
            let large = enlarged(crop)
            let text = await ocrText(large, languages: IIDXSessionTextRecognizer.numericLanguages)
            if let value = Int(text.text), (0...9999).contains(value) { return text }
            if let value = await IIDXDigitRecognizer.recognize(cgImage: large) { return (String(value), false) }
        }
        if digitLabels.contains(detection.label) {
            if let value = await IIDXDigitRecognizer.recognize(cgImage: crop) {
                return (String(value), false)
            }
            if auxiliaryDigitLabels.contains(detection.label) {
                return ("", false)
            }
        }
        let result = await ocrText(crop, languages: IIDXSessionTextRecognizer.numericLanguages)
        if detection.label == "clear_type_now", result.text.uppercased().contains("M-CLEAR"),
           let tightCrop = Self.crop(detection.box, from: image, tight: true) {
            let retry = await ocrText(tightCrop, languages: IIDXSessionTextRecognizer.numericLanguages)
            if retry.text.uppercased().contains("H-CLEAR") { return retry }
        }
        return result
    }

    // MARK: - Per-region OCR

    private static func enlarged(_ crop: CGImage) -> CGImage {
        let width = min(2048, crop.width * 96 / crop.height)
        guard crop.height < 96, width > 0, let context = CGContext(
            data: nil, width: width, height: 96, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ) else { return crop }
        context.interpolationQuality = .high
        context.draw(crop, in: CGRect(x: 0, y: 0, width: width, height: 96))
        return context.makeImage() ?? crop
    }

    private static func ocrText(_ crop: CGImage, languages: [String]) async -> (text: String, failed: Bool) {
        let lines: [OCRLine]
        do {
            lines = try await IIDXSessionTextRecognizer.recognize(cgImage: crop, languages: languages)
        } catch {
            return ("", true)
        }
        let text = lines
            .sorted { $0.box.height > $1.box.height }
            .map { $0.text.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: "\n")
        return (text, false)
    }

    private static func crop(_ box: CGRect, from image: CGImage, tight: Bool) -> CGImage? {
        let width = CGFloat(image.width), height = CGFloat(image.height)
        let padX = tight ? 0 : box.width * 0.06, padY = tight ? 0 : box.height * 0.10
        let minX = max(0, (box.minX - padX)) * width
        let maxX = min(1, (box.maxX + padX)) * width
        // Vision boxes use a bottom-left origin; CGImage cropping uses top-left.
        let minY = max(0, (1.0 - box.maxY - padY)) * height
        let maxY = min(1, (1.0 - box.minY + padY)) * height
        let rect = CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY).integral
        guard rect.width >= 1, rect.height >= 1 else { return nil }
        return image.cropping(to: rect)
    }

    // MARK: - Image

    private static func uprightCGImage(from data: Data, maxDimension: CGFloat) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxDimension
        ] as CFDictionary) else { return nil }
        return decoded(image)
    }

    // HEIC images decode lazily, and the parallel field readers deadlock decoding the same one.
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
