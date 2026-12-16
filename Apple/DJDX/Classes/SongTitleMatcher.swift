import Foundation

enum SongTitleMatcher {

    struct LevelFingerprint: Hashable, Sendable {
        let normal: Int
        let hyper: Int
        let another: Int
        let leggendaria: Int

        var isValid: Bool {
            normal > 0 || hyper > 0 || another > 0 || leggendaria > 0
        }
    }

    private static let scalarLookalikes: [UnicodeScalar: String] = [
        "ø": "o",
        "æ": "ae",
        "œ": "oe",
        "ß": "ss",
        "§": "ss",
        "Ʞ": "k",
        "ꓘ": "k",
        "и": "n",
        "ё": "e",
        "ф": "o",
        "я": "r",
        "д": "a",
        "χ": "x",
        "τ": "t",
        "ε": "e",
        "λ": "l",
        "ο": "o",
        "σ": "s",
        "ς": "s",
        "α": "a",
        "β": "b",
        "μ": "u",
        "ω": "w",
        "×": "x",
        "ı": "i",
        "ł": "l",
        "đ": "d",
        "ð": "d",
        "þ": "th",
        "ç": "c"
    ]

    private static let canonicalAliases: [String: String] = [
        "code0": "codeo",
        "act0": "acto",
        "火影": "焱影",
        "crossroadleftstory": "crossroad"
    ]

    static func stripWikiFootnote(_ title: String) -> String {
        var end = title.endIndex
        while end > title.startIndex {
            let prev = title.index(before: end)
            if title[prev].isWhitespace {
                end = prev
            } else {
                break
            }
        }
        var digitStart = end
        while digitStart > title.startIndex {
            let prev = title.index(before: digitStart)
            if title[prev].isASCII && title[prev].isNumber {
                digitStart = prev
            } else {
                break
            }
        }
        if digitStart < end && digitStart > title.startIndex {
            let starIndex = title.index(before: digitStart)
            if title[starIndex] == "*" {
                return String(title[..<starIndex]).trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }
        return title.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func key(for title: String) -> String {
        let cleaned = stripWikiFootnote(title)
        let folded = cleaned
            .precomposedStringWithCompatibilityMapping
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
            .lowercased()

        var result = ""
        result.reserveCapacity(folded.utf8.count)
        for scalar in folded.unicodeScalars {
            if let mapped = scalarLookalikes[scalar] {
                result.append(mapped)
                continue
            }
            switch scalar.properties.generalCategory {
            case .uppercaseLetter, .lowercaseLetter, .titlecaseLetter, .modifierLetter, .otherLetter,
                 .decimalNumber, .letterNumber, .otherNumber:
                result.unicodeScalars.append(scalar)
            default:
                break
            }
        }
        return canonicalAliases[result] ?? result
    }
}

struct SongTitleIndex: Sendable {

    private var keys: Set<String> = []
    private var bucketsByFingerprint: [SongTitleMatcher.LevelFingerprint: [String]] = [:]

    mutating func insert(title: String, fingerprint: SongTitleMatcher.LevelFingerprint? = nil) {
        let key = SongTitleMatcher.key(for: title)
        guard !key.isEmpty else { return }
        keys.insert(key)
        if let fingerprint, fingerprint.isValid {
            bucketsByFingerprint[fingerprint, default: []].append(key)
        }
    }

    func contains(
        title: String,
        fingerprint: SongTitleMatcher.LevelFingerprint? = nil,
        maxEditRatio: Double = 0.25
    ) -> Bool {
        let key = SongTitleMatcher.key(for: title)
        guard !key.isEmpty else { return false }
        if keys.contains(key) {
            return true
        }
        if let fingerprint, fingerprint.isValid, let candidates = bucketsByFingerprint[fingerprint] {
            for candidate in candidates where key.editRatio(to: candidate) <= maxEditRatio {
                return true
            }
        }
        return false
    }
}
