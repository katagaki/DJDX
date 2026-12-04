import AppIntents
import Foundation

struct StartSessionIntent: AppIntent {

    static let title: LocalizedStringResource = "Intents.StartSession.Title"
    static let description = IntentDescription("Intents.StartSession.Description")
    static let supportedModes: IntentModes = .foreground

    @MainActor
    func perform() async throws -> some IntentResult {
        DeepLinkRouter.shared.open(URL(string: "djdx://session/start")!)
        return .result()
    }
}

struct OpenGameIntent: AppIntent {

    static let title: LocalizedStringResource = "Intents.OpenGame.Title"
    static let description = IntentDescription("Intents.OpenGame.Description")
    static let supportedModes: IntentModes = .foreground

    @Parameter(title: "Intents.Game.Type")
    var game: IntentGame

    @Parameter(title: "Intents.View.Type", default: .playData)
    var view: IntentGameView

    @MainActor
    func perform() async throws -> some IntentResult {
        var components = URLComponents()
        components.scheme = "djdx"
        components.host = "open"
        components.queryItems = [
            URLQueryItem(name: "game", value: game.game.deepLinkName),
            URLQueryItem(name: "view", value: view == .analytics ? "analytics" : "playdata")
        ]
        if let url = components.url {
            DeepLinkRouter.shared.open(url)
        }
        return .result()
    }
}

struct OpenChartIntent: OpenIntent {

    static let title: LocalizedStringResource = "Intents.OpenChart.Title"
    static let description = IntentDescription("Intents.OpenChart.Description")

    @Parameter(title: "Intents.Chart.Type")
    var target: ChartEntity

    @MainActor
    func perform() async throws -> some IntentResult {
        guard let reference = ChartReference(identifier: target.id) else { throw IntentError.chartNotFound }
        DeepLinkRouter.shared.open(reference.deepLinkURL)
        return .result()
    }
}
