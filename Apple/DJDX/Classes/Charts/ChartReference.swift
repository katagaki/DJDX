import Foundation

struct ChartReference: Hashable, Sendable {
    var game: Game
    var playStyle: String
    var difficulty: String
    var title: String

    private static let prefix = "chart"

    var identifier: String {
        [Self.prefix, String(game.rawValue), playStyle, difficulty, title].joined(separator: ":")
    }

    init(game: Game, playStyle: String, difficulty: String, title: String) {
        self.game = game
        self.playStyle = playStyle
        self.difficulty = difficulty
        self.title = title
    }

    init?(identifier: String) {
        let parts = identifier.split(separator: ":", maxSplits: 4, omittingEmptySubsequences: false)
        guard parts.count == 5, parts[0] == Self.prefix,
              let rawGame = Int(parts[1]), let game = Game(rawValue: rawGame),
              !parts[4].isEmpty else {
            return nil
        }
        self.init(game: game, playStyle: String(parts[2]), difficulty: String(parts[3]), title: String(parts[4]))
    }

    var deepLinkURL: URL {
        var components = URLComponents()
        components.scheme = "djdx"
        components.host = "open"
        var queryItems = [
            URLQueryItem(name: "type", value: "detail"),
            URLQueryItem(name: "game", value: game.deepLinkName),
            URLQueryItem(name: "songName", value: title),
            URLQueryItem(name: "difficulty", value: difficulty)
        ]
        if !playStyle.isEmpty {
            queryItems.append(URLQueryItem(name: "style", value: playStyle))
        }
        components.queryItems = queryItems
        return components.url!
    }

    var chartLabel: String {
        switch game {
        case .iidxArcade, .iidxInfinitas:
            let playType = IIDXPlayType(rawValue: playStyle)?.displayName() ?? ""
            return "\(playType) \(difficulty)"
        case .danceDanceRevolution:
            return "\(playStyle.uppercased()) \(difficulty)"
        case .soundVoltex, .polarisChord:
            return difficulty
        case .gitadora:
            return "\(playStyle) \(difficulty)"
        }
    }
}

extension Game {
    var deepLinkName: String {
        switch self {
        case .iidxArcade: "iidx"
        case .iidxInfinitas: "infinitas"
        case .soundVoltex: "sdvx"
        case .polarisChord: "polaris"
        case .danceDanceRevolution: "ddr"
        case .gitadora: "gitadora"
        }
    }
}
