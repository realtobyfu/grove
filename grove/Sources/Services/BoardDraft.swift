import Foundation

/// A question or a board as the start of a piece of writing: Markdown that any
/// editor or website can take.
///
/// It holds the user's words and the passages they quoted, and adds none of
/// its own. This file uses Foundation alone, so it can be run without the app.
struct BoardDraft: Sendable {
    struct Mark: Sendable {
        /// What the user wrote, kept as the Markdown they typed.
        var words = ""
        /// The author's text, kept as plain text.
        var passage = ""
    }

    struct Piece: Sendable {
        /// Nil for a note of the user's own, which is not a source.
        var title: String?
        var address: String?
        var marks: [Mark] = []
    }

    var title: String
    var date: Date
    /// What the user thinks so far.
    var opening = ""
    var pieces: [Piece] = []
    var uses: [String] = []

    // MARK: - The file

    func markdown(timeZone: TimeZone = .current) -> String {
        var blocks = [frontMatter(timeZone: timeZone)]
        var sources: [String] = []

        blocks.append(Self.ownWords(opening))

        for piece in pieces {
            let source = piece.title.map { Self.source(title: $0, address: piece.address) }
            var isUsed = false
            for mark in piece.marks {
                let words = Self.ownWords(mark.words)
                var quote = Self.quoteLines(mark.passage)
                guard !words.isEmpty || !quote.isEmpty else { continue }
                isUsed = true
                blocks.append(words)
                if !quote.isEmpty {
                    if let source { quote += ["", "\u{2014} \(source)"] }
                    blocks.append(quote.map { $0.isEmpty ? ">" : "> \($0)" }.joined(separator: "\n"))
                } else if let source {
                    blocks.append("(\(source))")
                }
            }
            if isUsed, let source, !sources.contains(source) { sources.append(source) }
        }

        let written = uses.map(Self.ownWords).filter { !$0.isEmpty }
        if !written.isEmpty { blocks += ["## Put to use"] + written }

        if !sources.isEmpty {
            blocks.append("## Sources")
            blocks.append(
                sources.enumerated()
                    .map { "\($0.offset + 1). \(Self.escapedLineStart($0.element))" }
                    .joined(separator: "\n")
            )
        }
        return blocks.filter { !$0.isEmpty }.joined(separator: "\n\n") + "\n"
    }

    private func frontMatter(timeZone: TimeZone) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let day = calendar.dateComponents([.year, .month, .day], from: date)
        let written = String(format: "%04d-%02d-%02d", day.year ?? 1970, day.month ?? 1, day.day ?? 1)
        let quoted = Self.oneLine(title)
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        return ["---", "title: \"\(quoted)\"", "date: \(written)", "draft: true", "---"].joined(separator: "\n")
    }

    /// The title in lower case with hyphens, without an extension. Other
    /// scripts keep their letters; only Latin ones lose their accents.
    var fileName: String {
        var slug = ""
        for character in Self.oneLine(title).precomposedStringWithCanonicalMapping.lowercased() {
            if character == "'" || character == "\u{2019}" { continue }
            let kept = Self.nameLetters(character)
            if !kept.isEmpty {
                slug += kept
            } else if !slug.isEmpty, !slug.hasSuffix("-") {
                slug += "-"
            }
        }
        // Short enough for any file system, which count bytes, not letters.
        if slug.count > 60 || slug.utf8.count > 180 {
            while slug.count > 60 || slug.utf8.count > 180 { slug.removeLast() }
            if let hyphen = slug.lastIndex(of: "-"), slug.distance(from: slug.startIndex, to: hyphen) >= 30 {
                slug = String(slug[..<hyphen])
            }
        }
        while slug.hasSuffix("-") { slug.removeLast() }
        return slug.isEmpty ? "draft" : slug
    }

    private static func nameLetters(_ character: Character) -> String {
        guard character.isLetter || character.isNumber, let first = character.unicodeScalars.first else { return "" }
        let isLatin = first.value < 0x250 || (0x1E00..<0x1F00).contains(first.value)
        let text = isLatin
            ? String(character).folding(options: .diacriticInsensitive, locale: nil)
            : String(character)
        var kept = String.UnicodeScalarView()
        for scalar in text.unicodeScalars {
            switch scalar.properties.generalCategory {
            case .lowercaseLetter, .uppercaseLetter, .titlecaseLetter, .modifierLetter, .otherLetter,
                 .decimalNumber, .letterNumber, .otherNumber, .spacingMark:
                kept.append(scalar)
            case .nonspacingMark where !(0xFE00...0xFE0F).contains(scalar.value):
                kept.append(scalar)
            default:
                break
            }
        }
        return String(kept)
    }

    // MARK: - Sources

    private static func source(title: String, address: String?) -> String {
        let line = oneLine(title)
        let name = escaped(line.isEmpty ? "Untitled" : line)
        guard let address = webAddress(address) else { return name }
        return "[\(name)](\(address))"
    }

    /// An address safe inside `( )`. Only web pages have one: a file on this
    /// computer means nothing to a reader. A name and password are left out.
    static func webAddress(_ raw: String?) -> String? {
        guard let address = CaptureLink.webAddress(raw),
              let url = URL(string: address),
              var parts = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return nil }
        parts.user = nil
        parts.password = nil
        guard var text = parts.string else { return nil }
        for (character, code) in [("(", "%28"), (")", "%29"), ("<", "%3C"), (">", "%3E"), ("\\", "%5C")] {
            text = text.replacingOccurrences(of: character, with: code)
        }
        // "&copy;" would be read as a sign.
        return text.replacingOccurrences(of: "&(?=#?[A-Za-z0-9]+;)", with: "&amp;", options: .regularExpression)
    }

    // MARK: - The author's words

    /// The lines of a passage as plain text, with at most one empty line
    /// between paragraphs.
    private static func quoteLines(_ passage: String) -> [String] {
        var lines: [String] = []
        for line in cleaned(passage).components(separatedBy: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty {
                if let last = lines.last, !last.isEmpty { lines.append("") }
            } else {
                lines.append(escapedLineStart(escaped(trimmed)))
            }
        }
        if lines.last == "" { lines.removeLast() }
        return lines
    }

    /// Plain text with every sign that Markdown would act on inside a line.
    static func escaped(_ text: String) -> String {
        let scalars = Array(text.unicodeScalars)
        var result = String.UnicodeScalarView()
        for (index, scalar) in scalars.enumerated() {
            switch scalar {
            case "\\", "`", "*", "[", "]", "<", "~":
                result.append("\\")
            case "_":
                // Inside a word it means nothing, and names read better plain.
                let isInside = index > 0 && index + 1 < scalars.count
                    && scalars[index - 1].properties.isAlphabetic && scalars[index + 1].properties.isAlphabetic
                if !isInside { result.append("\\") }
            default:
                break
            }
            result.append(scalar)
        }
        return String(result).replacingOccurrences(
            of: "&(?=#?[A-Za-z0-9]+;)", with: "\\\\&", options: .regularExpression
        )
    }

    /// Stops a line from becoming a heading, a list, a rule or a table.
    private static func escapedLineStart(_ line: String) -> String {
        line
            .replacingOccurrences(
                of: "^(?:[-+](?=[\\s|:-]|$)|[=|>]|:(?=[-:])|#{1,6}(?=\\s|$))", with: "\\\\$0", options: .regularExpression
            )
            .replacingOccurrences(of: "^([0-9]{1,9})([.)])(?=\\s|$)", with: "$1\\\\$2", options: .regularExpression)
    }

    // MARK: - The user's words

    /// The user's Markdown as they typed it, except for what only means
    /// something in Grove or on this computer, and for what would swallow the
    /// text after it: an open code block or stray HTML.
    static func ownWords(_ raw: String) -> String {
        var lines: [String] = []
        var openFence: (indent: String, marks: String)?

        for original in cleaned(raw).trimmingCharacters(in: .whitespacesAndNewlines).components(separatedBy: "\n") {
            let line = withoutPrivateLinks(original)
            let indent = String(line.prefix { $0 == " " || $0 == "\t" })
            let text = line.dropFirst(indent.count)
            let sign = text.first
            let marks = sign == "`" || sign == "~" ? String(text.prefix { $0 == sign }) : ""
            let rest = text.dropFirst(marks.count)

            if let fence = openFence {
                if marks.hasPrefix(fence.marks), rest.allSatisfy(\.isWhitespace) { openFence = nil }
                lines.append(line)
            } else if marks.count >= 3, sign == "~" || !rest.contains("`") {
                openFence = (indent, marks)
                lines.append(line)
            } else {
                lines.append(outsideCode(line))
            }
        }
        if let openFence { lines.append(openFence.indent + openFence.marks) }
        return lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Links into Grove or to a file keep their words and lose the address.
    private static func withoutPrivateLinks(_ line: String) -> String {
        line
            .replacingOccurrences(
                of: "!?\\[([^\\]]*)\\]\\(\\s*(?:<(?:grove:|file:)[^>]*>|(?:grove:|file:)(?:[^()]|\\([^()]*\\))*)\\s*\\)",
                with: "$1", options: [.regularExpression, .caseInsensitive]
            )
            .replacingOccurrences(
                of: "<?\\b(?:grove://|file:/)[^\\s<>)\\]]*>?",
                with: "", options: [.regularExpression, .caseInsensitive]
            )
    }

    /// Changes the text of a line and leaves `code` in it alone.
    private static func outsideCode(_ line: String) -> String {
        var result = ""
        var rest = Substring(line)
        while let code = rest.range(of: "(?<!`)(`+)(?!`).+?(?<!`)\\1(?!`)", options: .regularExpression) {
            result += plainWords(String(rest[..<code.lowerBound])) + rest[code]
            rest = rest[code.upperBound...]
        }
        return result + plainWords(String(rest))
    }

    private static func plainWords(_ text: String) -> String {
        var result = text
        // [[Title]] is how Grove links to another piece.
        while let link = result.range(of: "\\[\\[[^\\[\\]]+\\]\\]", options: .regularExpression) {
            result.replaceSubrange(link, with: escaped(String(result[link].dropFirst(2).dropLast(2))))
        }
        return result.replacingOccurrences(
            of: "(?<!\\\\)<(?=[A-Za-z/!?])(?!https?://|mailto:)", with: "\\\\<", options: .regularExpression
        )
    }

    // MARK: - Cleaning

    private static func oneLine(_ text: String) -> String {
        cleaned(text).split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    /// Ordinary line breaks and no characters that nobody can see or that a
    /// file may not hold.
    private static func cleaned(_ text: String) -> String {
        var kept = String.UnicodeScalarView()
        for scalar in text.replacingOccurrences(of: "\r\n", with: "\n").unicodeScalars {
            switch scalar.value {
            case 0x0A, 0x0D, 0x0B, 0x0C, 0x85, 0x2028, 0x2029:
                kept.append("\n")
            case 0x09:
                kept.append(scalar)
            case 0xFEFF, 0xFFFC, 0xFFFE, 0xFFFF:
                break
            default:
                if scalar.properties.generalCategory != .control { kept.append(scalar) }
            }
        }
        return String(kept)
    }
}
