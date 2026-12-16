import AppIntents

struct DJDXShortcuts: AppShortcutsProvider {

    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: StartSessionIntent(),
            phrases: [
                "Start a session in \(.applicationName)",
                "Start a \(.applicationName) session"
            ],
            shortTitle: "Intents.StartSession.ShortTitle",
            systemImageName: "figure.walk"
        )
        AppShortcut(
            intent: GetChartScoreIntent(),
            phrases: [
                "What's my score in \(.applicationName)",
                "Check my score in \(.applicationName)"
            ],
            shortTitle: "Intents.ChartScore.ShortTitle",
            systemImageName: "music.note.list"
        )
        AppShortcut(
            intent: GetVolforceIntent(),
            phrases: [
                "What's my VOLFORCE in \(.applicationName)",
                "Show my VOLFORCE in \(.applicationName)"
            ],
            shortTitle: "Intents.Volforce.ShortTitle",
            systemImageName: "chart.line.uptrend.xyaxis"
        )
        AppShortcut(
            intent: GetFlareSkillIntent(),
            phrases: [
                "What's my FLARE SKILL in \(.applicationName)",
                "Show my FLARE SKILL in \(.applicationName)"
            ],
            shortTitle: "Intents.FlareSkill.ShortTitle",
            systemImageName: "flame"
        )
        AppShortcut(
            intent: GetIIDXLevelLampsIntent(),
            phrases: [
                "Show my clear lamps in \(.applicationName)",
                "Show my IIDX lamps in \(.applicationName)"
            ],
            shortTitle: "Intents.IIDXLamps.ShortTitle",
            systemImageName: "chart.bar.xaxis"
        )
        AppShortcut(
            intent: OpenGameIntent(),
            phrases: [
                "Open \(\.$game) in \(.applicationName)",
                "Show my \(\.$game) play data in \(.applicationName)"
            ],
            shortTitle: "Intents.OpenGame.ShortTitle",
            systemImageName: "gamecontroller"
        )
    }
}
