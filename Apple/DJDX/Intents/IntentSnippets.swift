import OrderedCollections
import SwiftUI

struct ChartScoreSnippet: View {

    @Namespace var namespace

    let entry: ChartEntry

    var body: some View {
        Group {
            switch entry.record {
            case .iidx(let record, let level):
                IIDXScoreRow(namespace: namespace, songRecord: record, level: level,
                             score: record.score(for: level) ?? IIDXLevelScore())
            case .sdvx(let record):
                SDVXScoreRow(namespace: namespace, record: record)
            case .ddr(let record):
                DDRScoreRow(record: record)
            case .polarisChord(let record):
                PolarisChordScoreRow(record: record)
            case .gitadora(let record):
                GITADORAScoreRow(record: record)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.vertical, 8.0)
    }
}

struct RatingSnippet: View {

    let title: String
    let points: [TrendPoint]
    let color: Color
    let format: (Double) -> String

    var body: some View {
        VStack(alignment: .leading, spacing: 6.0) {
            Text(verbatim: title)
                .font(.playline(.caption))
                .foregroundStyle(.secondary)
            TrendCardContent(points: points, color: color, format: format)
                .frame(height: 120.0)
        }
        .padding()
    }
}

struct IIDXLevelLampsSnippet: View {

    let difficulty: Int
    let playType: IIDXPlayType
    let clearTypeCounts: OrderedDictionary<String, Int>
    let djLevelCounts: OrderedDictionary<String, Int>

    let columns = [GridItem(.adaptive(minimum: 120.0), spacing: 8.0, alignment: .leading)]

    var body: some View {
        VStack(alignment: .leading, spacing: 12.0) {
            HStack(spacing: 8.0) {
                LevelNumberBadge(level: String(difficulty))
                Text(verbatim: playType.displayName())
                    .font(.playline(.caption))
                    .foregroundStyle(.secondary)
                Spacer(minLength: 0.0)
            }
            lampBar
                .frame(height: 16.0)
            LazyVGrid(columns: columns, alignment: .leading, spacing: 6.0) {
                ForEach(clearTypeCounts.elements.filter { $0.value > 0 }, id: \.key) { clearType, count in
                    countRow(count) {
                        IIDXMetallicText.clearType(clearType, label: IIDXClearType.abbreviation(for: clearType))
                            .playline(.caption)
                    }
                }
            }
            Divider()
            LazyVGrid(columns: columns, alignment: .leading, spacing: 6.0) {
                ForEach(djLevelCounts.elements.filter { $0.value > 0 }, id: \.key) { djLevel, count in
                    countRow(count) {
                        IIDXMetallicText.djLevel(djLevel)
                            .playline(.caption)
                    }
                }
            }
        }
        .padding()
    }

    var lampBar: some View {
        let segments = clearTypeCounts.elements.filter { $0.value > 0 }
        let total = max(segments.reduce(0) { $0 + $1.value }, 1)
        return GeometryReader { geometry in
            HStack(spacing: 0.0) {
                ForEach(segments, id: \.key) { clearType, count in
                    Group {
                        if clearType == IIDXClearType.fullComboClear.rawValue {
                            FullComboRainbowFill()
                        } else {
                            IIDXClearType.color(for: clearType)
                        }
                    }
                    .frame(width: geometry.size.width * CGFloat(count) / CGFloat(total))
                }
            }
        }
    }

    func countRow(_ count: Int, @ViewBuilder label: () -> some View) -> some View {
        HStack(spacing: 6.0) {
            label()
            Spacer(minLength: 0.0)
            Text(count, format: .number)
                .font(.scoreline(.caption))
                .fontWidth(.standard)
                .monospacedDigit()
        }
    }
}
