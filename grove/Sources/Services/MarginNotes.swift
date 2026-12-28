import Foundation

/// Which of the user's own earlier notes appear beside an article, and at
/// which paragraph. Text and numbers only, so it runs without the app.
enum MarginNotes {
    /// Something the user wrote, and the piece it was written on.
    struct Note: Equatable, Sendable {
        /// The piece that opens when the note is clicked.
        let itemID: UUID
        let title: String
        /// The user's words. Never text that anyone else wrote.
        let text: String
    }

    /// How close one paragraph is to one note, by their positions in the lists.
    struct Match: Equatable, Sendable {
        let paragraph: Int
        let note: Int
        let score: Double
    }

    struct Placement: Equatable, Sendable {
        let paragraph: Int
        let note: Note
    }

    static let isShownKey = "reader.showsYourNotes"

    static let limit = 3

    /// How close a note must be to a paragraph. A GUESS: nobody has measured
    /// it. Tune it on a real library, by hand, on at least 40 paragraphs. Too
    /// low and the margin fills with chance matches, which is worse than none.
    static let minScore = 0.7

    /// Letters a text needs before its closeness means anything.
    static let minParagraphLetters = 80
    static let minNoteLetters = 20

    // MARK: - Choosing

    /// The clearest matches, in reading order: one note per paragraph and one
    /// per piece, so a piece with many notes does not take the whole margin.
    static func place(
        _ matches: [Match],
        notes: [Note],
        limit: Int = limit,
        minScore: Double = minScore
    ) -> [Placement] {
        let ranked = matches
            .filter { $0.score >= minScore && notes.indices.contains($0.note) }
            .sorted {
                if $0.score != $1.score { return $0.score > $1.score }
                if $0.paragraph != $1.paragraph { return $0.paragraph < $1.paragraph }
                return $0.note < $1.note
            }

        var paragraphs: Set<Int> = []
        var pieces: Set<UUID> = []
        var texts: Set<String> = []
        var placed: [Placement] = []
        for match in ranked where placed.count < limit {
            let note = notes[match.note]
            guard !paragraphs.contains(match.paragraph),
                  !pieces.contains(note.itemID),
                  !texts.contains(note.text) else { continue }
            paragraphs.insert(match.paragraph)
            pieces.insert(note.itemID)
            texts.insert(note.text)
            placed.append(Placement(paragraph: match.paragraph, note: note))
        }
        return placed.sorted { $0.paragraph < $1.paragraph }
    }

    static func isLongEnough(_ text: String, letters needed: Int) -> Bool {
        var count = 0
        for character in text where character.isLetter {
            count += 1
            if count >= needed { return true }
        }
        return false
    }

    // MARK: - The user's words

    /// The paragraphs of a note that can stand alone, word for word. Quotes,
    /// headings, code, tables and pictures are left out: they are not what the
    /// user thought, and a quote is somebody else's.
    static func passages(in markdown: String) -> [String] {
        var blocks: [[String]] = [[]]
        var isInCode = false
        for line in markdown.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("```") || trimmed.hasPrefix("~~~") {
                isInCode.toggle()
                blocks.append([])
            } else if trimmed.isEmpty || isInCode || trimmed.hasPrefix("#") {
                blocks.append([])
            } else {
                blocks[blocks.count - 1].append(trimmed)
            }
        }
        return blocks
            .filter { lines in
                !lines.contains { $0.hasPrefix(">") || $0.hasPrefix("|") || $0.hasPrefix("![") }
            }
            .map { withoutMarkup($0.joined(separator: "\n")) }
            .filter { isLongEnough($0, letters: minNoteLetters) }
    }

    /// Drops Markdown signs and keeps every word.
    private static func withoutMarkup(_ text: String) -> String {
        [
            (#"\[\[([^\[\]\n]+)\]\]"#, "$1"),
            (#"\[([^\[\]\n]+)\]\([^()\s]+\)"#, "$1"),
            (#"\*\*([^*\n]+)\*\*"#, "$1"),
            (#"`([^`\n]+)`"#, "$1"),
        ].reduce(text) { result, rule in
            result.replacingOccurrences(of: rule.0, with: rule.1, options: .regularExpression)
        }
    }

    /// The name shown under a note, or nothing when the piece is a note named
    /// after its own words or never named.
    static func shownTitle(_ title: String, for text: String) -> String {
        let name = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard name != "Untitled Note", !text.hasPrefix(name) else { return "" }
        return name
    }
}
