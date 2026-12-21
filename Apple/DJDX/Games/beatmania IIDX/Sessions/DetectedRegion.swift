import CoreGraphics

struct DetectedRegion: Sendable {
    let label: String
    let text: String
    let box: CGRect
    let confidence: Float
    var recognitionFailed: Bool = false
}
