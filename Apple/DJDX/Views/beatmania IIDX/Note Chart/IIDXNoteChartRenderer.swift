import SwiftUI

struct IIDXNoteChartRenderer {

    struct Column {
        let lane: Int
        let x: CGFloat
        let width: CGFloat
    }

    private static let scratchWeight: CGFloat = 60.0
    private static let whiteWeight: CGFloat = 36.0
    private static let blueWeight: CGFloat = 28.0
    private static let sideGapWeight: CGFloat = 20.0

    let columns: [Column]
    let laneMap: [Int]
    let taps: [IIDXNoteChart.Note]
    let holds: [IIDXNoteChart.Note]
    let chart: IIDXNoteChart
    let bounds: ClosedRange<CGFloat>
    let noteHeight: CGFloat

    init(chart: IIDXNoteChart, laneMap: [Int], playSide: IIDXPlaySide,
         noteThickness: IIDXNoteChartNoteThickness, x: CGFloat, width: CGFloat) {
        self.chart = chart
        self.laneMap = laneMap
        taps = chart.notes.filter { $0.endTick == nil }
        holds = chart.notes.filter { $0.endTick != nil }
        bounds = x...(x + width)

        let lanes: [Int?] = switch (chart.playType, playSide) {
        case (.double, _): Array(0...7) + [nil] + Array(9...15) + [8]
        case (.single, .side2P): Array(1...7) + [0]
        default: Array(0...7)
        }
        func weight(_ lane: Int?) -> CGFloat {
            guard let lane else { return Self.sideGapWeight }
            if IIDXNoteChart.isScratch(lane: lane) { return Self.scratchWeight }
            return Self.isWhiteKey(lane) ? Self.whiteWeight : Self.blueWeight
        }
        let unit = width / lanes.reduce(0.0) { $0 + weight($1) }
        noteHeight = noteThickness.weight * unit
        var position = x
        var columns: [Column] = []
        for lane in lanes {
            let laneWidth = weight(lane) * unit
            if let lane { columns.append(Column(lane: lane, x: position, width: laneWidth)) }
            position += laneWidth
        }
        self.columns = columns
    }

    private static func isWhiteKey(_ lane: Int) -> Bool { (lane % 8) % 2 == 1 }

    static func color(lane: Int) -> Color {
        if IIDXNoteChart.isScratch(lane: lane) { return Color(red: 1.0, green: 0.22, blue: 0.2) }
        return isWhiteKey(lane) ? Color(white: 0.95) : Color(red: 0.26, green: 0.55, blue: 1.0)
    }

    // MARK: Drawing

    func drawLanes(in context: GraphicsContext, top: CGFloat, bottom: CGFloat) {
        for column in columns {
            let rect = CGRect(x: column.x, y: top, width: column.width, height: bottom - top)
            let isScratch = IIDXNoteChart.isScratch(lane: column.lane)
            context.fill(Path(rect), with: .color(isScratch ? Color(red: 0.11, green: 0.05, blue: 0.055)
                                                  : Color(white: Self.isWhiteKey(column.lane) ? 0.09 : 0.045)))
            for x in [rect.minX, rect.maxX] {
                context.fill(Path(CGRect(x: x - 0.25, y: top, width: 0.5, height: bottom - top)),
                             with: .color(.white.opacity(0.18)))
            }
        }
    }

    func drawGrid(in context: GraphicsContext, ticks: ClosedRange<Double>, y: (Double) -> CGFloat) {
        let width = bounds.upperBound - bounds.lowerBound
        func line(_ tick: Double, height: CGFloat, color: Color) {
            context.fill(Path(CGRect(x: bounds.lowerBound, y: y(tick) - height / 2.0, width: width, height: height)),
                         with: .color(color))
        }
        for measure in chart.measures where measure.tick <= ticks.upperBound
            && measure.tick + measure.length >= ticks.lowerBound {
            line(measure.tick, height: 1.0, color: .white.opacity(0.5))
            for beat in stride(from: IIDXNoteChart.ticksPerBeat, to: measure.length, by: IIDXNoteChart.ticksPerBeat) {
                line(measure.tick + beat, height: 0.5, color: .white.opacity(0.16))
            }
        }
        for tempo in chart.tempos.dropFirst() where ticks.contains(tempo.tick) {
            line(tempo.tick, height: 1.5, color: .green)
        }
    }

    func drawNotes(in context: GraphicsContext, ticks: ClosedRange<Double>, maximumNoteHeight: CGFloat = .infinity,
                   y: (Double) -> CGFloat) {
        let noteHeight = min(noteHeight, maximumNoteHeight)
        for hold in holds {
            guard let endTick = hold.endTick, hold.tick <= ticks.upperBound, endTick >= ticks.lowerBound,
                  let column = column(for: hold) else { continue }
            let start = y(max(hold.tick, ticks.lowerBound))
            let end = y(min(endTick, ticks.upperBound))
            let color = Self.color(lane: column.lane)
            context.fill(Path(CGRect(x: column.x + 2.0, y: end, width: column.width - 4.0, height: max(start - end, 0.0))),
                         with: .color(color.opacity(0.45)))
            if hold.tick >= ticks.lowerBound { drawNote(in: context, column: column, y: start, height: noteHeight) }
            if endTick <= ticks.upperBound { drawNote(in: context, column: column, y: end, height: noteHeight) }
        }
        for index in firstTap(atOrAfter: ticks.lowerBound)..<taps.count {
            let tap = taps[index]
            guard tap.tick <= ticks.upperBound else { break }
            guard let column = column(for: tap) else { continue }
            drawNote(in: context, column: column, y: y(tap.tick), height: noteHeight)
        }
    }

    private func drawNote(in context: GraphicsContext, column: Column, y: CGFloat, height: CGFloat) {
        let rect = CGRect(x: column.x + 0.75, y: y - height, width: column.width - 1.5, height: height)
        context.fill(Path(roundedRect: rect, cornerRadius: min(height / 4.0, 1.5)),
                     with: .color(Self.color(lane: column.lane)))
    }

    func activeLanes(atTime time: Double) -> Set<Int> {
        let flash = 0.09
        var lanes = Set(holds.filter { $0.time <= time && ($0.endTime ?? $0.time) >= time }.map { laneMap[$0.lane] })
        var index = firstTap(atOrAfter: chart.tick(atTime: max(time - flash, 0.0)))
        while index < taps.count, taps[index].time <= time {
            lanes.insert(laneMap[taps[index].lane])
            index += 1
        }
        return lanes
    }

    private func column(for note: IIDXNoteChart.Note) -> Column? {
        let lane = laneMap[note.lane]
        return columns.first { $0.lane == lane }
    }

    private func firstTap(atOrAfter tick: Double) -> Int {
        var low = 0
        var high = taps.count
        while low < high {
            let middle = (low + high) / 2
            if taps[middle].tick < tick { low = middle + 1 } else { high = middle }
        }
        return low
    }
}
