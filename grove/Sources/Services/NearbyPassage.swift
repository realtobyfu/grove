import Foundation

/// Finds the passage of a stored text that sits closest to something else.
/// The words are always the text's own: a passage is a whole paragraph, or
/// whole sentences of a long one, and only its line breaks are made plain.
enum NearbyPassage {
    /// Passages longer than this are split between sentences.
    static let maxLength = 320
    /// A single sentence longer than this is text without punctuation, such
    /// as a transcript. It is left out.
    private static let maxSentenceLength = 600
    /// Bounds the work on very long pages.
    private static let maxScannedCharacters = 400_000

    // MARK: - Splitting

    /// Passages of an article's cleaned HTML, in reading order. Headings,
    /// captions, code and tables are left out. The HTML is used rather than
    /// its plain text because plain text can run two paragraphs together.
    static func passages(inHTML html: String, limit: Int = 40) -> [String] {
        var text = String(html.prefix(maxScannedCharacters))
        text = replacing("<!--[\\s\\S]*?-->", in: text, with: "")
        for tag in ["script", "style", "h[1-6]", "figcaption", "pre", "table", "nav"] {
            text = replacing("<(\(tag))\\b[^>]*>[\\s\\S]*?</\\1\\s*>", in: text, with: "\n")
        }
        // A line break in HTML is only a space. Paragraphs end where blocks do.
        text = replacing("\\s+", in: text, with: " ")
        text = replacing(
            "</?(p|div|li|ul|ol|dl|dt|dd|blockquote|section|article|aside|main|header|footer|figure|hr)\\b[^>]*>",
            in: text, with: "\n"
        )
        text = replacing("<br\\b[^>]*>\\s*<br\\b[^>]*>", in: text, with: "\n")
        text = replacing("<br\\b[^>]*>", in: text, with: " ")
        text = replacing("<[^>]*(>|$)", in: text, with: "")
        return passages(from: decodingEntities(text), limit: limit)
    }

    /// Passages of plain text or Markdown, one paragraph a line or with blank
    /// lines between. Headings, tables and code fences are left out.
    static func passages(inText text: String, limit: Int = 40) -> [String] {
        let kept = String(text.prefix(maxScannedCharacters))
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.hasPrefix("#") && !$0.hasPrefix("|") && !$0.hasPrefix("```") }
            .map { line in
                var line = replacing("^(>|[-*+]|\\d+\\.)\\s+", in: line, with: "")
                line = replacing("!\\[[^\\]]*\\]\\([^)]*\\)", in: line, with: "")
                line = replacing("\\[([^\\]]+)\\]\\([^)]*\\)", in: line, with: "$1")
                return line.replacingOccurrences(of: "**", with: "")
            }
        return passages(from: kept.joined(separator: "\n"), limit: limit)
    }

    private static func passages(from text: String, limit: Int) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        for line in text.components(separatedBy: .newlines) {
            let paragraph = line.split(whereSeparator: \.isWhitespace).joined(separator: " ")
            guard isProse(paragraph) else { continue }
            for piece in pieces(of: paragraph) where isProse(piece) && seen.insert(piece).inserted {
                result.append(piece)
            }
        }
        return spread(result, limit: limit)
    }

    /// Menus, labels and bylines are short or have no full stop.
    private static func isProse(_ text: String) -> Bool {
        if text.contains(where: { "。！？".contains($0) }) { return text.count >= 20 }
        return text.count >= 40 && text.contains(where: { ".!?…".contains($0) })
    }

    /// Whole sentences together, up to `maxLength`.
    private static func pieces(of paragraph: String) -> [String] {
        guard paragraph.count > maxLength else { return [paragraph] }
        var result: [String] = []
        var current = ""
        for sentence in sentences(in: paragraph) where sentence.count <= maxSentenceLength {
            if current.isEmpty {
                current = sentence
            } else if current.count + sentence.count + 1 <= maxLength {
                // Chinese and Japanese put no space between sentences.
                current += (current.last.map { "。！？」』".contains($0) } ?? false) ? sentence : " " + sentence
            } else {
                result.append(current)
                current = sentence
            }
        }
        if !current.isEmpty { result.append(current) }
        return result
    }

    /// Titles and shortenings that end in a full stop inside a sentence.
    private static let abbreviations: Set<String> = [
        "mr", "mrs", "ms", "dr", "prof", "st", "vs", "etc", "e.g", "i.e", "cf", "no", "fig", "al",
    ]

    static func sentences(in text: String) -> [String] {
        let characters = Array(text)
        var result: [String] = []
        var start = 0
        var index = 0
        while index < characters.count {
            let character = characters[index]
            let isWide = "。！？".contains(character)
            guard isWide || ".!?…".contains(character) else {
                index += 1
                continue
            }
            // Closing marks belong to the sentence they close.
            var end = index + 1
            while end < characters.count, ".!?…。！？\"'”’)]»」』".contains(characters[end]) { end += 1 }
            let endsHere: Bool
            if end == characters.count || isWide {
                endsHere = true
            } else {
                endsHere = characters[end].isWhitespace
                    && !(end + 1 < characters.count && characters[end + 1].isLowercase)
                    && !(character == "." && isAbbreviation(characters[start..<index]))
            }
            if endsHere {
                append(characters[start..<end], to: &result)
                start = end
            }
            index = end
        }
        append(characters[start...], to: &result)
        return result
    }

    private static func append(_ characters: ArraySlice<Character>, to result: inout [String]) {
        let sentence = String(characters).trimmingCharacters(in: .whitespaces)
        if !sentence.isEmpty { result.append(sentence) }
    }

    private static func isAbbreviation(_ before: ArraySlice<Character>) -> Bool {
        let word = String(before.reversed().prefix { !$0.isWhitespace && $0 != "(" }.reversed())
        // One letter is an initial, except "I".
        return (word.count == 1 && word != "I" && word.first?.isLetter == true) || abbreviations.contains(word.lowercased())
    }

    /// At most `limit`, taken evenly from start to end, so that the close of
    /// a long piece can be the passage as well as its opening.
    static func spread(_ passages: [String], limit: Int) -> [String] {
        guard limit > 0 else { return [] }
        guard passages.count > limit else { return passages }
        return (0..<limit).map { passages[$0 * passages.count / limit] }
    }

    // MARK: - Choosing

    /// The passage with the highest score, the earlier one when two are equal.
    /// Passages without a score are passed over.
    static func closest(in passages: [String], score: (String) -> Double?) -> String? {
        var best: (passage: String, score: Double)?
        for passage in passages {
            guard let value = score(passage), value > (best?.score ?? 0) else { continue }
            best = (passage, value)
        }
        return best?.passage
    }

    // MARK: - Markup

    private static func replacing(_ pattern: String, in text: String, with template: String) -> String {
        text.replacingOccurrences(of: pattern, with: template, options: [.regularExpression, .caseInsensitive])
    }

    /// The entities a browser writes when it hands over a page's HTML, and the
    /// quotation marks others add. The ampersand is last, so that text about
    /// entities stays as it was written.
    private static func decodingEntities(_ text: String) -> String {
        var result = text
        for (entity, character) in [
            ("&nbsp;", " "), ("&lt;", "<"), ("&gt;", ">"), ("&quot;", "\""), ("&#39;", "'"), ("&amp;", "&"),
        ] {
            result = result.replacingOccurrences(of: entity, with: character)
        }
        return result
    }
}
