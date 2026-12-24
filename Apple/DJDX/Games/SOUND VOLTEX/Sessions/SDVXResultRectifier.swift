import CoreGraphics
import CoreImage

struct SDVXResultRectifier {
    static let scale: CGFloat = 3.0

    private static let context = CIContext(options: [.workingColorSpace: NSNull(), .cacheIntermediates: false])

    let panel: CGImage

    init?(image: CGImage, projection: SDVXProjection) {
        let bounds = SDVXResultLayout.panel
        let height = CGFloat(image.height)
        func corner(_ posX: CGFloat, _ posY: CGFloat) -> CIVector {
            let point = projection.apply(CGPoint(x: posX, y: posY))
            return CIVector(x: point.x, y: height - point.y)
        }
        let corrected = CIImage(cgImage: image).applyingFilter("CIPerspectiveCorrection", parameters: [
            "inputTopLeft": corner(bounds.minX, bounds.minY),
            "inputTopRight": corner(bounds.maxX, bounds.minY),
            "inputBottomLeft": corner(bounds.minX, bounds.maxY),
            "inputBottomRight": corner(bounds.maxX, bounds.maxY),
            "inputCrop": true
        ])
        let extent = corrected.extent
        guard extent.width > 100.0, extent.height > 50.0, extent.width < 12000.0, extent.height < 12000.0 else {
            return nil
        }
        let size = CGSize(width: bounds.width * Self.scale, height: bounds.height * Self.scale)
        let scaled = corrected
            .transformed(by: CGAffineTransform(translationX: -extent.minX, y: -extent.minY))
            .samplingLinear()
            .transformed(by: CGAffineTransform(scaleX: size.width / extent.width, y: size.height / extent.height))
        guard let panel = Self.context.createCGImage(scaled, from: CGRect(origin: .zero, size: size)) else {
            return nil
        }
        self.panel = panel
    }

    func crop(_ field: CGRect) -> CGImage? {
        panel.cropping(to: rect(of: field).integral)
    }

    func crop(_ field: CGRect, scale: CGFloat) -> CGImage? {
        guard let crop = crop(field) else { return nil }
        guard scale != Self.scale else { return crop }
        let size = CGSize(width: (CGFloat(crop.width) * scale / Self.scale).rounded(),
                          height: (CGFloat(crop.height) * scale / Self.scale).rounded())
        guard let context = CGContext(
            data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ) else { return crop }
        context.interpolationQuality = .high
        context.draw(crop, in: CGRect(origin: .zero, size: size))
        return context.makeImage()
    }

    func rect(of field: CGRect) -> CGRect {
        let bounds = SDVXResultLayout.panel
        return CGRect(x: (field.minX - bounds.minX) * Self.scale, y: (field.minY - bounds.minY) * Self.scale,
                      width: field.width * Self.scale, height: field.height * Self.scale)
    }
}
