import SwiftUI

struct IIDXChartTraitList: View {

    var traits: [IIDXChartTrait]?

    var body: some View {
        VStack(alignment: .leading, spacing: 8.0) {
            if let traits {
                if traits.isEmpty {
                    Text("Scores.Viewer.ChartType.None")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(traits, id: \.self) { trait in
                        HStack(spacing: 6.0) {
                            IIDXChartTraitIcon(trait: trait, size: 22.0)
                            Text(trait.localizedName)
                                .font(.playline(size: 13.0))
                                .lineLimit(1)
                                .minimumScaleFactor(0.6)
                        }
                    }
                }
            } else {
                HStack(spacing: 8.0) {
                    ProgressView()
                        .controlSize(.small)
                    Text("Scores.Viewer.ChartType.Analyzing")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }
}
