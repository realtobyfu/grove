import Foundation

/// Shared fuzzy matching scorer used by search surfaces.
enum FuzzySearchScorer {
    /// Returns a score from 0.0 to 1.0 for how well `normalizedQuery` matches `normalizedText`.
    /// Inputs should already be normalized (typically lowercased) by the caller.
    static func score(normalizedQuery: String, in normalizedText: String) -> Double {
        guard !normalizedQuery.isEmpty, !normalizedText.isEmpty else { return 0 }

        if normalizedText == normalizedQuery { return 1.0 }
        if normalizedText.hasPrefix(normalizedQuery) { return 0.95 }

        if normalizedText.contains(normalizedQuery) {
            if let range = normalizedText.range(of: normalizedQuery) {
                let idx = normalizedText.distance(from: normalizedText.startIndex, to: range.lowerBound)
                if idx == 0 {
                    return 0.9
                }

                let charBefore = normalizedText[normalizedText.index(range.lowerBound, offsetBy: -1)]
                if charBefore == " " || charBefore == "-" || charBefore == "_" || charBefore == "/" {
                    return 0.85
                }

                let positionPenalty = Double(idx) / Double(normalizedText.count) * 0.2
                return max(0.6 - positionPenalty, 0.4)
            }
            return 0.5
        }

        let queryWords = normalizedQuery.split(separator: " ")
        if queryWords.count > 1 {
            let allFound = queryWords.allSatisfy { word in
                normalizedText.contains(word)
            }
            if allFound {
                return 0.55
            }
        }

        // Allows for a slip in typing. Letters that merely occur in order
        // somewhere in the text are no match: a long text holds nearly any
        // word that way, and then no search would ever come up empty.
        let missing = queryWords.filter { !normalizedText.contains($0) }
        guard !missing.isEmpty, missing.allSatisfy({ $0.count >= 4 }) else { return 0 }
        let textWords = normalizedText.split { !$0.isLetter && !$0.isNumber }
        let isNear = missing.allSatisfy { word in
            textWords.contains { isSlip(word, of: $0) }
        }
        return isNear ? 0.4 : 0
    }

    /// Whether two words differ by one letter added, left out, changed or
    /// swapped with the next, or by two in a word of eight letters or more.
    /// The first letter must be right, and short words must match exactly.
    private static func isSlip(_ typed: Substring, of word: Substring) -> Bool {
        guard typed.first == word.first else { return false }
        let allowed = typed.count >= 8 ? 2 : 1
        guard abs(typed.count - word.count) <= allowed else { return false }

        let a = Array(typed), b = Array(word)
        var beforeLast: [Int] = []
        var last = Array(0...b.count)
        for i in 1...a.count {
            var row = [i]
            for j in 1...b.count {
                var best = min(last[j] + 1, row[j - 1] + 1, last[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1))
                if i > 1, j > 1, a[i - 1] == b[j - 2], a[i - 2] == b[j - 1] {
                    best = min(best, beforeLast[j - 2] + 1)
                }
                row.append(best)
            }
            beforeLast = last
            last = row
        }
        return last[b.count] <= allowed
    }
}
