import SwiftUI

struct RewindShareCard: View {
    let summary: RewindSummary
    let profileName: String?
    let accentColor: Color
    var isForExport: Bool = true

    static let width: CGFloat = 390.0

    var body: some View {
        VStack(alignment: .leading, spacing: 16.0) {
            HStack(alignment: .center, spacing: 10.0) {
                if let iconResource = summary.game.iconResource {
                    Image(iconResource)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 36.0, height: 36.0)
                        .clipShape(.rect(cornerRadius: 8.0))
                }
                VStack(alignment: .leading, spacing: 1.0) {
                    Text(verbatim: summary.game.displayName)
                        .font(.playline(size: 15.0))
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    if let profileName, !profileName.isEmpty {
                        Text(verbatim: profileName)
                            .font(.playline(size: 11.0, weight: .regular))
                            .foregroundStyle(.white.opacity(0.7))
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 8.0)
            }
            if isForExport {
                HStack(alignment: .lastTextBaseline, spacing: 8.0) {
                    Text(verbatim: "REWIND")
                        .font(.playline(size: 26.0, weight: .heavy, width: .expanded))
                    Text(verbatim: summary.edition.title)
                        .font(.playline(size: 26.0, weight: .heavy, width: .expanded))
                }
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            }
            Grid(horizontalSpacing: 4.0, verticalSpacing: 4.0) {
                GridRow {
                    stat(summary.importCount, unit: "Rewind.Imports.Unit")
                    stat(summary.lampUpgradeCount, unit: "Rewind.Lamps.Unit")
                }
                GridRow {
                    stat(summary.scoreUpdateCount, unit: "Rewind.Jumps.Unit")
                    stat(summary.gradeUpgradeCount, unit: "Rewind.Grades.Unit")
                }
            }
            if let hardestClear = summary.hardestClear {
                VStack(alignment: .leading, spacing: 6.0) {
                    Text("Rewind.Hardest.Header")
                        .font(.playline(size: 13.0))
                        .foregroundStyle(.white.opacity(0.85))
                        .padding(.horizontal, 4.0)
                    RewindRows(entries: [hardestClear.chart.entry()])
                }
            }
            if let topSong = summary.mostPlayed.first {
                VStack(alignment: .leading, spacing: 6.0) {
                    Text("Rewind.Plays.Header")
                        .font(.playline(size: 13.0))
                        .foregroundStyle(.white.opacity(0.85))
                        .padding(.horizontal, 4.0)
                    RewindRows(entries: [{
                        var entry = topSong.chart.entry()
                        entry.metrics = [ShareCardMetric("×\(topSong.plays)", style: Color.white, typeface: .score)]
                        return entry
                    }()])
                }
            }
            HStack {
                if let bestMonth = summary.bestMonth {
                    Text("Rewind.Months.Best.\(RewindPageView.monthName(bestMonth.date))")
                        .font(.playline(size: 11.0, weight: .regular))
                        .foregroundStyle(.white.opacity(0.7))
                }
                Spacer()
                Text(verbatim: "DJDX")
                    .font(.playline(size: 11.0))
                    .foregroundStyle(.white.opacity(0.7))
            }
            .padding(.horizontal, 4.0)
        }
        .padding(isForExport ? 20.0 : 0.0)
        .frame(width: isForExport ? Self.width : nil)
        .background {
            if isForExport {
                LinearGradient(
                    colors: [accentColor, accentColor.mix(with: .black, by: 0.8)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            }
        }
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
    }

    func stat(_ value: Int, unit: LocalizedStringKey) -> some View {
        VStack(alignment: .leading, spacing: 0.0) {
            Text(value, format: .number)
                .font(.scoreline(size: 26.0))
            Text(unit)
                .font(.playline(size: 11.0, weight: .regular))
                .foregroundStyle(.white.opacity(0.75))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10.0)
        .background(.black.opacity(0.35))
    }
}
