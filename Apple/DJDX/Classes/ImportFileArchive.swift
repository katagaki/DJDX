import Foundation
import UniformTypeIdentifiers

enum ImportFileArchive {
    static let dateFormat = "yyyy-MM-dd-HH-mm-ss"

    static func save(_ contents: String, suffix: String = "", type: UTType = .commaSeparatedText) {
        guard let documentsDirectoryURL = FileManager
            .default.urls(for: .documentDirectory, in: .userDomainMask).first else { return }
        let dateFormatter = DateFormatter()
        dateFormatter.dateFormat = dateFormat
        let fileName = dateFormatter.string(from: .now) + suffix
        let fileURL = documentsDirectoryURL.appendingPathComponent(fileName, conformingTo: type)
        try? contents.write(to: fileURL, atomically: true, encoding: .utf8)
    }
}
