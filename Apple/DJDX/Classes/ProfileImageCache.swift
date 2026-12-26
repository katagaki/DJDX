import UIKit

enum ProfileImageCache {
    static func download(from url: URL) async -> (UIImage, Data)? {
        guard let (data, response) = try? await URLSession.shared.data(for: URLRequest(url: url)),
              let httpResponse = response as? HTTPURLResponse,
              (200...299).contains(httpResponse.statusCode),
              let image = UIImage(data: data) else { return nil }
        return (image, data)
    }

    static func load(named fileName: String) -> UIImage? {
        UIImage(contentsOfFile: SharedContainer.imagesURL.appendingPathComponent(fileName).path)
    }

    static func save(_ imageData: Data, named fileName: String) {
        try? FileManager.default.createDirectory(at: SharedContainer.imagesURL, withIntermediateDirectories: true)
        try? imageData.write(to: SharedContainer.imagesURL.appendingPathComponent(fileName))
    }
}
