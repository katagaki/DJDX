import CoreSpotlight
import UIKit
import UniformTypeIdentifiers

actor SpotlightIndexer {

    static let shared = SpotlightIndexer()

    private static let schemaVersion = 1
    private static let batchSize = 1000

    private var isRefreshing = false
    private var needsAnotherPass = false

    func refresh() async {
        guard !isRefreshing else {
            needsAnotherPass = true
            return
        }
        isRefreshing = true
        repeat {
            needsAnotherPass = false
            for game in ChartCatalog.games {
                await refresh(game)
            }
        } while needsAnotherPass
        isRefreshing = false
    }

    private func refresh(_ game: Game) async {
        let fingerprint = await ChartCatalog.fingerprint(for: game).map { "\(Self.schemaVersion)|\($0)" } ?? ""
        let key = "Spotlight.Fingerprint.\(game.rawValue)"
        guard UserDefaults.standard.string(forKey: key) != fingerprint else { return }

        let index = CSSearchableIndex.default()
        do {
            try await index.deleteSearchableItems(withDomainIdentifiers: [Self.domainIdentifier(for: game)])
            if !fingerprint.isEmpty {
                let thumbnail = await Self.thumbnailData(for: game)
                let items = await ChartCatalog.entries(for: game).map { Self.item(for: $0, thumbnail: thumbnail) }
                for start in stride(from: 0, to: items.count, by: Self.batchSize) {
                    let batch = Array(items[start..<min(start + Self.batchSize, items.count)])
                    try await index.indexSearchableItems(batch)
                }
            }
            UserDefaults.standard.set(fingerprint, forKey: key)
        } catch {
            debugPrint("Spotlight indexing failed for \(game.displayName): \(error)")
        }
    }

    private static func domainIdentifier(for game: Game) -> String {
        "com.tsubuzaki.DJDX.Charts.\(game.deepLinkName)"
    }

    private static func item(for entry: ChartEntry, thumbnail: Data?) -> CSSearchableItem {
        let reference = entry.reference
        let attributes = CSSearchableItemAttributeSet(contentType: .content)
        attributes.title = reference.title
        attributes.displayName = reference.title
        attributes.contentDescription = entry.subtitle
        attributes.thumbnailData = thumbnail
        if !entry.artist.isEmpty {
            attributes.artist = entry.artist
        }
        var keywords = [reference.game.displayName, reference.game.shortName, reference.difficulty]
        if !entry.level.isEmpty {
            keywords.append("LEVEL \(entry.level)")
        }
        attributes.keywords = keywords
        return CSSearchableItem(uniqueIdentifier: reference.identifier,
                                domainIdentifier: domainIdentifier(for: reference.game),
                                attributeSet: attributes)
    }

    @MainActor
    private static func thumbnailData(for game: Game) -> Data? {
        guard let resource = game.iconResource else { return nil }
        return UIImage(resource: resource).pngData()
    }
}
