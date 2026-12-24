import CoreGraphics

struct SDVXResultLayout: Sendable, Equatable {
    let numberFields: [String: CGRect]

    var fields: [String: CGRect] { numberFields.merging(Self.textFields) { number, _ in number } }

    // Coordinates are 1/1080 of the screen width, with y = 0 at the top edge of the judgment table.
    static let panel = CGRect(x: 30.0, y: -300.0, width: 1010.0, height: 520.0)

    static let standard = SDVXResultLayout(
        noteRows: ["scritical", "critical", "near", "error"],
        timingRows: ["early_error", "early_near", "early_critical", "total_scritical",
                     "late_critical", "late_near", "late_error"]
    )

    static let withoutSCritical = SDVXResultLayout(
        noteRows: ["critical", "near", "error", nil],
        timingRows: [nil, "early_error", "early_near", "total_critical", "late_near", "late_error", nil]
    )

    static let textFields: [String: CGRect] = [
        "difficulty_label": CGRect(x: 30.0, y: -300.0, width: 190.0, height: 58.0),
        "clear_type": CGRect(x: 420.0, y: -243.0, width: 360.0, height: 38.0),
        "song_title": CGRect(x: 324.0, y: -206.0, width: 476.0, height: 41.0),
        "song_artist": CGRect(x: 384.0, y: -166.0, width: 416.0, height: 41.0),
        "rate_type": CGRect(x: 746.0, y: -13.0, width: 190.0, height: 24.0),
        "rate_value": CGRect(x: 938.0, y: -12.0, width: 72.0, height: 23.0)
    ]

    private init(noteRows: [String?], timingRows: [String?]) {
        var fields = [
            "score_now": CGRect(x: 364.0, y: -112.0, width: 290.0, height: 54.0),
            "ex_score": CGRect(x: 452.0, y: -44.0, width: 100.0, height: 29.0),
            "max_chain": CGRect(x: 262.0, y: 146.0, width: 98.0, height: 24.0)
        ]
        for (name, center) in zip(noteRows, [41.0, 70.0, 100.0, 129.0] as [CGFloat]) {
            guard let name else { continue }
            fields["chip_\(name)"] = CGRect(x: 180.0, y: center - 13.0, width: 100.0, height: 26.0)
            guard center == 41.0 || name == "error" else { continue }
            fields["long_\(name)"] = CGRect(x: 291.0, y: center - 13.0, width: 98.0, height: 26.0)
            fields["tsumami_\(name)"] = CGRect(x: 400.0, y: center - 13.0, width: 96.0, height: 26.0)
        }
        for (name, center) in zip(timingRows, [29.0, 57.0, 87.0, 116.0, 145.0, 174.0, 204.0] as [CGFloat]) {
            guard let name else { continue }
            fields[name] = CGRect(x: 686.0, y: center - 13.0, width: 92.0, height: 26.0)
        }
        if !noteRows.contains("scritical") { fields["ex_score"] = nil }
        self.numberFields = fields
    }
}
