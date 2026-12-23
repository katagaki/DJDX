import Foundation

enum SDVXDigitTemplates {
    static let minimumCorrelation: Float = 0.6

    static func classify(_ glyph: SDVXDigitReader.Glyph) -> (digit: Int, confidence: Float)? {
        guard let pixels = normalized(glyph.pixels) else { return nil }
        let scores = templates.map { template in zip(template, pixels).reduce(0.0) { $0 + $1.0 * $1.1 } }
        guard let best = scores.indices.max(by: { scores[$0] < scores[$1] }),
              scores[best] >= minimumCorrelation else { return nil }
        let runnerUp = scores.indices.filter { $0 != best }.map { scores[$0] }.max() ?? 0.0
        let margin = min(1.0, max(0.0, scores[best] - runnerUp) / 0.12)
        return (best, scores[best] * (0.5 + 0.5 * margin))
    }

    private static func normalized(_ pixels: [Float]) -> [Float]? {
        let mean = pixels.reduce(0.0, +) / Float(pixels.count)
        let centered = pixels.map { $0 - mean }
        let norm = centered.reduce(0.0) { $0 + $1 * $1 }.squareRoot()
        guard norm > 0.001 else { return nil }
        return centered.map { $0 / norm }
    }

    private static let templates: [[Float]] = encoded.compactMap { digit in
        normalized(digit.compactMap { $0.hexDigitValue.map(Float.init) })
    }

    private static let encoded: [String] = [
        "0038ceffffec830005dffffffffffd502efffdcccccfffe27fff61000015eff7" +
            "affc10000001bff9affb00000000affabffb00000000affabffb000000009ffb" +
            "bffb000000009ffbbffb000000009ffbbffb000000009ffbaffc10000000affa" +
            "6fff61000014eff81dfffdbbbbceffe203cffffffffffe600017adeeffec8400",
        "0000005dd4000000000000bffa000000000000bffb000000000000bffa000000" +
            "000000bffa000000000000bffa000000000000bffb000000000000bffb000000" +
            "000000affb000000000000affb000000000000affb000000000000affb000000" +
            "000000affb000000000000affb000000000000affa0000000000004dd4000000",
        "06deeeeeeeeb61000cfffffffffffa1005bccccccdefff7000000000002dffb0" +
            "000000000009ffc000000000000bffc00000366777afffa0002bfffffffffe30" +
            "02dfffffffffc40008fffa77777400000bffc100000000000cff900000000000" +
            "0cffb100000000000cfffcbbbbbbba400bffffffffffffc005cddddddddddc60",
        "06ceeeeeeedb71000cfffffffffffb2005bccccdcdefff8000000000002dffc0" +
            "000000000008ffd000000000000affd000000037779fff90000004fffffffe20" +
            "000004fffffffe100000004788bfff8000000000000bffd0000000000008ffd0" +
            "00000000002cffd0039aaaaabbdfff900bfffffffffffb2006deffffeeda7100",
        "00000005becbdc600000004effeeffd1000002dffd4affd100000bffe308ffd1" +
            "00008fff6008ffe10004fff90008ffe1002effc10008ffe101dffd200008ffe1" +
            "09fff900001bffe11efffeddddefffe10cffffffffffffe1029deeeeeeefffe1" +
            "00000000001affe1000000000008ffe1000000000007ffe1000000000003ce70",
        "06deeeeeeeeeec701dffffffffffffc01efffdcccccccb401dffb10000000000" +
            "1dff9000000000000dffd422222000001dfffffffffea2000cfffffffffffe30" +
            "049aaaaaaacfffa000000000001cffd0000000000008ffe1000000000008ffd0" +
            "00000000001cffc0039aaabbbbdfff800bfffffffffffa1007ceeeeeeeda6100",
        "006adeeeeeeeeec41afffffffffffff96ffffdddddddddb3affe511111111100" +
            "bffd100000000000bfff733233321000bfffffffffffe910bfffffffffffffc2" +
            "bfffebaaa9adfff8bffe30000001dffbbffc100000009ffbaffd10000000affb" +
            "9fff61000013effa4ffffdbbbbcefff608ffffffffffff800059dffeeeed9600",
        "07ceeeeeeeeeea401effffffffffffd107cdddddddffffe100000000006fff90" +
            "00000000009ffe200000000003fff700000000001bffd100000000006fff5000" +
            "00000001dffb000000000008ffe400000000002effa000000000009ffe200000" +
            "000003fff800000000000bffd100000000005fff6000000000004dd810000000",
        "0038ceefefeeb62007effffffffffea26fffda99999cffe7affe51111112affa" +
            "bffc100000006ffaaffe300000008ffa7fffc8777889eff81bffffffffffffd4" +
            "0affffffffffffd45effda88888bffe89ffe60000001bffaaffd200000007ffb" +
            "afff610000119ffb7fffea88888beff929efffffffffffb30148ceeefeeda610",
        "0059deeeeffe950008ffffffffffff804ffffdcdcdeffff49ffe41000015eff9" +
            "affc10000000affaaffb00000000affa9ffd20000001cffa7fffd999999cfffa" +
            "1cfffffffffffffb029efffffffffffb000134444446effb000000000000affb" +
            "000000000003dffa19ababbbbbcefff58fffffffffffffa14ceeeeeeddeda610"
    ]
}
