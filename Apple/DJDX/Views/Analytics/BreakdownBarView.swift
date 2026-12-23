import SwiftUI

struct BreakdownBarItem: Identifiable {
    var id: String { label }
    let label: String
    let count: Int
    let color: Color
    var metallicLabel: IIDXMetallicText?
    var levelBadge: String?
    var isFullCombo: Bool = false
    var styledLabel: ((Font.TextStyle) -> AnyView)?
}

struct BreakdownBarView: View {
    var items: [BreakdownBarItem]
    var isCompact: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: isCompact ? 6.0 : 12.0) {
            bar
            if isCompact {
                compactLegend
            } else {
                legend
            }
        }
    }

    private var compactItems: [BreakdownBarItem] {
        let top = Set(items.sorted { $0.count > $1.count }.prefix(3).map(\.id))
        return items.filter { top.contains($0.id) }
    }

    private var bar: some View {
        let total = max(1, items.reduce(0) { $0 + $1.count })
        let gap = isCompact ? DesignMetrics.barSegmentGap : 0.0
        let gaps = gap * CGFloat(max(items.count - 1, 0))
        return GeometryReader { proxy in
            HStack(spacing: gap) {
                ForEach(items) { item in
                    Group {
                        if item.isFullCombo {
                            FullComboRainbowFill()
                        } else {
                            item.color
                        }
                    }
                    .frame(width: (proxy.size.width - gaps) * CGFloat(item.count) / CGFloat(total))
                }
            }
        }
        .frame(height: isCompact ? DesignMetrics.barHeight : 18.0)
        .clipShape(.rect)
    }

    private var compactLegend: some View {
        HStack(spacing: 6.0) {
            ForEach(compactItems) { item in
                HStack(spacing: 2.0) {
                    if let metallicLabel = item.metallicLabel {
                        metallicLabel
                            .playline(.caption2, width: .standard)
                            .fixedSize()
                    } else if let styledLabel = item.styledLabel {
                        styledLabel(.caption2)
                            .fixedSize()
                    }
                    Text(verbatim: "\(item.count)")
                        .scaledFont(size: 10.0, relativeTo: .caption2) {
                            .scoreline(size: $0, weight: .bold, width: .condensed)
                        }
                        .fixedSize()
                }
            }
        }
        .squashedHorizontally()
    }

    private var legend: some View {
        FlowLayout(horizontalSpacing: 12.0, verticalSpacing: 6.0) {
            ForEach(items) { item in
                HStack(spacing: 4.0) {
                    if let metallicLabel = item.metallicLabel {
                        metallicLabel
                            .playline(.caption)
                    } else if let styledLabel = item.styledLabel {
                        styledLabel(.caption)
                    } else if let levelBadge = item.levelBadge {
                        RoundedRectangle(cornerRadius: 2.0)
                            .fill(item.color)
                            .frame(width: 8.0, height: 8.0)
                        LevelNumberBadge(level: levelBadge)
                    } else {
                        RoundedRectangle(cornerRadius: 2.0)
                            .fill(item.color)
                            .frame(width: 10.0, height: 10.0)
                        Text(verbatim: item.label)
                            .foregroundStyle(.secondary)
                    }
                    Text(verbatim: "\(item.count)")
                        .font(.scoreline(.caption, weight: .bold))
                        .fontWidth(.standard)
                        .foregroundStyle(.primary)
                }
                .font(.caption)
                .lineLimit(1)
                .fixedSize()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
