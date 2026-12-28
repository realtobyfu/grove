import Foundation
import SwiftData

/// Finds the notes for `MarginNotes` on the device, away from the main thread.
/// Reads the library through a context of its own and writes nothing.
enum MarginNotesFinder {
    /// The newest notes are compared, and the first paragraphs of a very long
    /// article, so that the work has an end.
    static let maxNotes = 500
    private static let maxParagraphs = 200

    /// Notes for an article whose paragraphs are `paragraphs`. `pieces` are the
    /// ones being read, whose own notes are left out.
    static func find(
        for paragraphs: [String],
        leavingOut pieces: Set<UUID>,
        in container: ModelContainer
    ) async -> [MarginNotes.Placement] {
        let notes = ownNotes(in: ModelContext(container), leavingOut: pieces)
        guard !notes.isEmpty, !Task.isCancelled else { return [] }
        let vectors = await NoteVectors.shared.vectors(for: notes.map(\.text))

        var matches: [MarginNotes.Match] = []
        for (index, paragraph) in paragraphs.prefix(maxParagraphs).enumerated()
        where MarginNotes.isLongEnough(paragraph, letters: MarginNotes.minParagraphLetters) {
            guard !Task.isCancelled else { return [] }
            guard let near = await EmbeddingIndexService.shared.embed(paragraph) else { continue }
            for (position, vector) in vectors.enumerated() {
                guard let vector, vector.language == near.language else { continue }
                let score = EmbeddingIndexService.cosineSimilarity(near.vector, vector.vector)
                if score >= MarginNotes.minScore {
                    matches.append(MarginNotes.Match(paragraph: index, note: position, score: score))
                }
            }
        }
        return MarginNotes.place(matches, notes: notes)
    }

    /// What the user wrote, newest first: their words on other pieces, and
    /// their notes. Text saved from a chat is left out, because AI wrote it.
    static func ownNotes(in context: ModelContext, leavingOut pieces: Set<UUID>) -> [MarginNotes.Note] {
        let messages: [ChatMessage] = context.fetchAll()
        let chatTexts = Set(messages.filter { $0.role != .user }.map { trimmed($0.content) })

        var found: [(date: Date, note: MarginNotes.Note)] = []
        func add(_ text: String, on item: Item, date: Date) {
            guard !chatTexts.contains(trimmed(text)) else { return }
            for passage in MarginNotes.passages(in: text) {
                let title = MarginNotes.shownTitle(item.title, for: passage)
                found.append((date, MarginNotes.Note(itemID: item.id, title: title, text: passage)))
            }
        }

        let blocks: [ReflectionBlock] = context.fetchAll(predicate: #Predicate<ReflectionBlock> { $0.content != "" })
        for block in blocks {
            guard let item = block.item, block.conversation == nil, isUsable(item, leavingOut: pieces),
                  !item.chatTextIDs.contains(block.id) else { continue }
            add(block.content, on: item, date: block.createdAt)
        }

        let items: [Item] = context.fetchAll()
        for item in items where item.type == .note && isUsable(item, leavingOut: pieces) {
            guard let content = item.content, !item.hasLLMOverview,
                  !item.chatTextIDs.contains(item.id) else { continue }
            add(content, on: item, date: item.updatedAt)
        }

        return found.sorted { $0.date > $1.date }.prefix(maxNotes).map(\.note)
    }

    private static func isUsable(_ item: Item, leavingOut pieces: Set<UUID>) -> Bool {
        item.status != .dismissed && !pieces.contains(item.id)
    }

    private static func trimmed(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

/// Note vectors, kept in memory while the app runs, so that only the first
/// article after a launch has to work them out. Never written to disk.
private actor NoteVectors {
    static let shared = NoteVectors()

    private var known: [String: EmbeddingIndexService.EmbeddedText] = [:]

    func vectors(for texts: [String]) async -> [EmbeddingIndexService.EmbeddedText?] {
        var result: [String: EmbeddingIndexService.EmbeddedText] = [:]
        for text in texts {
            if let vector = known[text] {
                result[text] = vector
            } else {
                guard !Task.isCancelled else { break }
                result[text] = await EmbeddingIndexService.shared.embed(text)
            }
        }
        if !Task.isCancelled { known = result }
        return texts.map { result[$0] }
    }
}
