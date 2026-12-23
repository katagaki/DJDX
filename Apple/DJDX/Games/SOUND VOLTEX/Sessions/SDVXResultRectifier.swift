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
        let bounds = SDVXResultLayout.panel
        let rect = CGRect(x: (field.minX - bounds.minX) * Self.scale, y: (field.minY - bounds.minY) * Self.scale,
                          width: field.width * Self.scale, height: field.height * Self.scale)
        return panel.cropping(to: rect.integral)
    }
}
