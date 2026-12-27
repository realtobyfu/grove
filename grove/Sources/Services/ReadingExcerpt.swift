import Foundation

/// The lines around the place where reading stopped, for the desk.
struct ReadingExcerpt: Equatable, Sendable {
    /// The sentence just before the stopping place. Empty at the beginning.
    var before: String
    /// What comes next, starting at a sentence.
    var next: String

    /// Works on the article's HTML and not its plain text: Readability's
    /// `textContent` can join the end of one paragraph to the start of the
    /// next, and block tags are the only reliable boundary.
    static func make(html: String, progress: Double, length: Int = 600) -> ReadingExcerpt? {
        let blocks = paragraphs(inHTML: html)
        guard !blocks.isEmpty else { return nil }

        let total = blocks.reduce(0) { $0 + $1.count }
        let clamped = min(max(progress, 0), 1)
        var remaining = Int(Double(total) * clamped)
        var index = 0
        while index < blocks.count - 1, remaining >= blocks[index].count {
            remaining -= blocks[index].count
            index += 1
        }

        var before = ""
        var following: [String] = []
        let sentences = Self.sentences(in: blocks[index])
        var sentence = 0
        while sentence < sentences.count - 1, remaining >= sentences[sentence].count {
            remaining -= sentences[sentence].count
            sentence += 1
        }
        if sentence > 0 {
            before = sentences[sentence - 1]
        } else if index > 0 {
            before = Self.sentences(in: blocks[index - 1]).last ?? ""
        }
        following.append(sentences[sentence...].joined(separator: " "))

        var used = following[0].count
        var next = index + 1
        while used < length, next < blocks.count {
            following.append(blocks[next])
            used += blocks[next].count
            next += 1
        }
        return ReadingExcerpt(before: before, next: following.joined(separator: "\n\n"))
    }

    /// Paragraph texts in reading order, whitespace collapsed. Code blocks,
    /// scripts and figures are left out: they do not read as an excerpt.
    static func paragraphs(inHTML html: String) -> [String] {
        var text = html
        for tag in ["script", "style", "pre", "figure", "table"] {
            text = text.replacingOccurrences(
                of: "<\(tag)\\b[\\s\\S]*?</\(tag)>",
                with: "\u{1E}",
                options: [.regularExpression, .caseInsensitive]
            )
        }
        text = text.replacingOccurrences(
            of: "</?(p|div|section|article|h[1-6]|li|ul|ol|blockquote|br|hr|header|footer|aside|dl|dt|dd)\\b[^>]*>",
            with: "\u{1E}",
            options: [.regularExpression, .caseInsensitive]
        )
        text = text.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
        return text
            .components(separatedBy: "\u{1E}")
            .map { decodeEntities($0).split(whereSeparator: \.isWhitespace).joined(separator: " ") }
            .filter { !$0.isEmpty }
    }

    static func sentences(in paragraph: String) -> [String] {
        var result: [String] = []
        paragraph.enumerateSubstrings(
            in: paragraph.startIndex..., options: .bySentences
        ) { substring, _, _, _ in
            if let trimmed = substring?.trimmingCharacters(in: .whitespaces), !trimmed.isEmpty {
                result.append(trimmed)
            }
        }
        return result.isEmpty ? [paragraph] : result
    }

    private static func decodeEntities(_ text: String) -> String {
        guard text.contains("&") else { return text }
        var result = text
        // Numeric references, such as &#8217; and &#x2019;.
        while let range = result.range(of: "&#[xX]?[0-9a-fA-F]+;", options: .regularExpression) {
            let body = result[range].dropFirst(2).dropLast()
            let value = body.first == "x" || body.first == "X"
                ? UInt32(body.dropFirst(), radix: 16)
                : UInt32(body)
            let character = value.flatMap(Unicode.Scalar.init).map { String(Character($0)) } ?? ""
            result.replaceSubrange(range, with: character)
        }
        let named = [
            "&nbsp;": " ", "&lt;": "<", "&gt;": ">", "&quot;": "\"", "&apos;": "'",
            "&rsquo;": "’", "&lsquo;": "‘", "&rdquo;": "”", "&ldquo;": "“",
            "&mdash;": "—", "&ndash;": "–", "&hellip;": "…",
        ]
        for (entity, character) in named {
            result = result.replacingOccurrences(of: entity, with: character)
        }
        // Last, so "&amp;lt;" becomes "&lt;" and not "<".
        return result.replacingOccurrences(of: "&amp;", with: "&")
    }
}
