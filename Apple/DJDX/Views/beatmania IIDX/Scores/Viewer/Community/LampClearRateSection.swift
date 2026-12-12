import SwiftUI

struct LampClearRateSection: View {
    var snapshot: LampChartSnapshot
    var yourLamp: String

    private var hasLamp: Bool {
        LampChartSnapshot.lampOrder.contains(yourLamp)
    }

    private var isFailed: Bool {
        yourLamp == LampChartSnapshot.lampOrder.first
    }

    var body: some View {
        Section {
            HStack(alignment: .center, spacing: 10.0) {
                if hasLamp {
                    standingStat
                }
                LampDistributionBar(snapshot: snapshot, highlight: hasLamp ? yourLamp : nil)
                    .frame(height: DesignMetrics.barHeight)
                clearRateStat
            }
            .padding(DesignMetrics.cardPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .cardBackground()
            .environment(\.cardRailColor, hasLamp ? IIDXClearType.color(for: yourLamp) : .gray)
            .listRowInsets(.init(top: 0.0, leading: 16.0, bottom: 0.0, trailing: 16.0))
        } header: {
            HStack(spacing: 10.0) {
                Text("Scores.Viewer.Community")
                    .sectionHeaderTitle()
                    .foregroundStyle(Color.primary)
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

    private var standingStat: some View {
        VStack(alignment: .leading, spacing: 2.0) {
            Text(isFailed ? LocalizedStringKey("Scores.Viewer.Community.SameLamp") : "Scores.Viewer.Community.Top")
                .cardLabel()
                .foregroundStyle(.secondary)
            percentText(isFailed ? snapshot.share(of: yourLamp) : snapshot.rate(orBetter: yourLamp) ?? 0)
                .font(.scoreline(size: 20.0))
                .foregroundStyle(.primary)
        }
        .fixedSize(horizontal: true, vertical: false)
    }

    private var clearRateStat: some View {
        VStack(alignment: .trailing, spacing: 2.0) {
            Text("Scores.Viewer.Community")
                .cardLabel()
                .foregroundStyle(.secondary)
            percentText(snapshot.clearRate)
                .font(.scoreline(size: 20.0))
                .foregroundStyle(.primary)
        }
        .fixedSize(horizontal: true, vertical: false)
    }

    private func percentText(_ rate: Double) -> some View {
        Text(rate, format: .percent.precision(.fractionLength(1)))
            .fontWidth(.standard)
            .lineLimit(1)
            .fixedSize()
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
                    .opacity(highlight == nil || highlight == lamp ? 1.0 : 0.3)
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
