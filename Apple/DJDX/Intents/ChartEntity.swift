import AppIntents

struct ChartEntity: AppEntity {

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Intents.Chart.Type"
    static let defaultQuery = ChartEntityQuery()

    let id: String

    @Property(title: "Intents.Chart.SongTitle")
    var title: String

    @Property(title: "Intents.Chart.Artist")
    var artist: String

    @Property(title: "Intents.Game.Type")
    var game: String

    @Property(title: "Intents.Chart.Difficulty")
    var difficulty: String

    @Property(title: "Intents.Chart.Level")
    var level: String

    init(entry: ChartEntry) {
        id = entry.reference.identifier
        title = entry.reference.title
        artist = entry.artist
        game = entry.reference.game.displayName
        difficulty = entry.reference.chartLabel
        level = entry.level
    }

    var displayRepresentation: DisplayRepresentation {
        let subtitle = level.isEmpty ? "\(game) · \(difficulty)" : "\(game) · \(difficulty) · LEVEL \(level)"
        return DisplayRepresentation(title: "\(title)", subtitle: "\(subtitle)")
    }
}

struct ChartEntityQuery: EntityStringQuery {

    func entities(for identifiers: [String]) async throws -> [ChartEntity] {
        var entities: [ChartEntity] = []
        for identifier in identifiers {
            guard let reference = ChartReference(identifier: identifier),
                  let entry = await ChartCatalog.entry(for: reference) else { continue }
            entities.append(ChartEntity(entry: entry))
        }
        return entities
    }

    func entities(matching string: String) async throws -> [ChartEntity] {
        await ChartCatalog.search(string).map(ChartEntity.init(entry:))
    }

    func suggestedEntities() async throws -> [ChartEntity] {
        let game = Game.stored
        let entries = await ChartCatalog.entries(for: game).filter(\.hasScore)
        return entries.prefix(50).map(ChartEntity.init(entry:))
    }
}
