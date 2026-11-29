import SwiftUI

struct LampClearRateSection: View {
    var snapshot: LampChartSnapshot
    var yourLamp: String

    private var tiles: [String] {
        LampChartSnapshot.lampOrder.dropFirst().reversed()
    }

    private let columns = [
        GridItem(.flexible(), spacing: DesignMetrics.gap),
        GridItem(.flexible(), spacing: DesignMetrics.gap),
        GridItem(.flexible(), spacing: DesignMetrics.gap)
    ]

    var body: some View {
        Section {
            VStack(alignment: .leading, spacing: DesignMetrics.gap) {
                distributionCard
                LazyVGrid(columns: columns, spacing: DesignMetrics.gap) {
                    ForEach(tiles, id: \.self) { lamp in
                        rateTile(lamp)
                    }
                }
            }
            .listRowInsets(.init(top: 0.0, leading: 16.0, bottom: 0.0, trailing: 16.0))
        } header: {
            HStack(spacing: 10.0) {
                Text("Scores.Viewer.Community")
                    .sectionHeaderTitle()
                    .foregroundStyle(.primary)
                Rectangle()
                    .fill(Color.hairline)
                    .frame(height: 1.0)
                HStack(spacing: 3.0) {
                    Image(systemName: "person.2.fill")
                        .font(.system(size: 9.0, weight: .bold))
                    Text(snapshot.players, format: .number)
                        .font(.scoreline(size: 11.0, weight: .bold))
                        .fontWidth(.standard)
                }
                .foregroundStyle(.secondary)
                .fixedSize()
            }
            .padding(.top, 8.0)
            .padding(.bottom, 6.0)
        }
        .clearSection()
    }

    private var distributionCard: some View {
        HStack(spacing: 6.0) {
            Text("Scores.Viewer.Community.ClearLamps")
                .cardLabel()
                .foregroundStyle(.secondary)
            LampDistributionBar(snapshot: snapshot, highlight: yourLamp)
                .frame(height: DesignMetrics.barHeight)
        }
        .padding(DesignMetrics.cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardBackground()
        .environment(\.cardRailColor, .gray)
    }

    private func rateTile(_ lamp: String) -> some View {
        let isYours = lamp == yourLamp
        return VStack(alignment: .leading, spacing: 2.0) {
            Text(snapshot.rate(orBetter: lamp) ?? 0, format: .percent.precision(.fractionLength(1)))
                .font(.scoreline(size: 20.0))
                .fontWidth(.standard)
                .foregroundStyle(.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            IIDXMetallicText.clearType(lamp, label: IIDXClearType.abbreviation(for: lamp))
                .font(.system(size: 10.0))
                .fixedSize()
        }
        .padding(.horizontal, DesignMetrics.cardPadding)
        .padding(.vertical, 4.0)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardBackground()
        .environment(\.cardRailColor, IIDXClearType.color(for: lamp))
        .opacity(isYours || !tiles.contains(yourLamp) ? 1.0 : 0.35)
    }
}

struct LampDistributionBar: View {
    var snapshot: LampChartSnapshot
    var highlight: String?

    private var shown: [String] {
        LampChartSnapshot.lampOrder.filter { snapshot.share(of: $0) > 0 }
    }

    var body: some View {
        GeometryReader { geometry in
            let gaps = DesignMetrics.barSegmentGap * CGFloat(max(shown.count - 1, 0))
            HStack(spacing: DesignMetrics.barSegmentGap) {
                ForEach(shown, id: \.self) { lamp in
                    Group {
                        if lamp == "FULLCOMBO CLEAR" {
                            FullComboRainbowFill()
                        } else {
                            IIDXClearType.color(for: lamp)
                        }
                    }
                    .frame(width: (geometry.size.width - gaps) * snapshot.share(of: lamp))
                    .overlay {
                        if highlight == lamp {
                            Rectangle().strokeBorder(.white, lineWidth: 1.5)
                        }
                    }
                }
            }
        }
    }
}
