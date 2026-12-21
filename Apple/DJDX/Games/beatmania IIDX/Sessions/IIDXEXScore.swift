import CoreGraphics
import Foundation

enum IIDXEXScore {
    static func correction(for regions: [DetectedRegion], crop: CGImage) async -> Int? {
        func number(_ label: String) -> Int? {
            guard let text = regions.first(where: { $0.label == label })?.text,
                  let value = Int(text), (0...9999).contains(value) else { return nil }
            return value
        }
        let previous = number("score_prev")
        let delta = number("score_delta")
        let perfect = number("judge_pgreat")
        let great = number("judge_great")

        func confirmed(_ score: Int) -> Bool {
            if let perfect, let great, 2 * perfect + great == score { return true }
            if let previous, let delta, abs(previous - score) == delta { return true }
            return false
        }

        if let current = number("score_now"), confirmed(current) { return nil }
        if let perfect, let great, let previous, let delta {
            let derived = 2 * perfect + great
            if derived <= 9999, abs(previous - derived) == delta { return derived }
        }
        guard (perfect != nil && great != nil) || (previous != nil && delta != nil),
              let contrast = enhanced(crop),
              let retry = await IIDXDigitRecognizer.recognize(cgImage: contrast),
              retry <= 9999, confirmed(retry) else { return nil }
        return retry
    }

    private static func enhanced(_ crop: CGImage) -> CGImage? {
        let width = crop.width, height = crop.height
        guard let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ), let data = context.data else { return nil }
        context.draw(crop, in: CGRect(x: 0, y: 0, width: width, height: height))
        let pixels = data.assumingMemoryBound(to: UInt8.self)
        for offset in stride(from: 0, to: width * height * 4, by: 4) {
            let green = UInt8(clamping: 2 * (Int(pixels[offset + 1]) - 128))
            pixels[offset] = green
            pixels[offset + 1] = green
            pixels[offset + 2] = green
        }
        return context.makeImage()
    }
}
