import Foundation

struct ModelAvailability: Sendable {
    var detector: Bool
    var rank: Bool
    var clearType: Bool

    var anyMissing: Bool { !(detector && rank && clearType) }

    static func check(in outputDir: URL) -> ModelAvailability {
        let fm = FileManager.default
        func has(_ name: String) -> Bool {
            fm.fileExists(atPath: outputDir.appending(path: "\(name).mlpackage").path)
        }
        return ModelAvailability(
            detector: has("DJDXResultDetector"),
            rank: has("DJDXRankClassifier"),
            clearType: has("DJDXClearTypeClassifier"))
    }
}
