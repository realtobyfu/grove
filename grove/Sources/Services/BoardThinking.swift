import Foundation
import SwiftData

/// What the user thinks about a board's subject, and what they did with it.
///
/// Both are kept as dated reflections on one ordinary note filed in the board.
/// Earlier positions are never overwritten, the note exports and syncs like
/// any other, and an older version of the app simply shows a note.
@MainActor
enum BoardThinking {
    enum Kind {
        case position
        case use

        var blockType: ReflectionBlockType {
            switch self {
            case .position: .keyInsight
            case .use: .connection
            }
        }
    }

    /// Newest first. Two devices may each have started a note before syncing,
    /// so every matching note counts.
    static func entries(_ kind: Kind, for board: Board) -> [ReflectionBlock] {
        notes(for: board)
            .flatMap(\.reflections)
            .filter { $0.blockType == kind.blockType && !$0.content.isEmpty }
            .sorted { $0.createdAt > $1.createdAt }
    }

    static func record(_ text: String, as kind: Kind, for board: Board, in context: ModelContext) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        let note: Item
        if let existing = notes(for: board).first {
            note = existing
        } else {
            note = Item(title: "Where I stand: \(board.title)", type: .note)
            note.status = .active
            note.boardThinkingFor = board.id
            context.insert(note)
            note.boards.append(board)
        }
        let block = ReflectionBlock(
            item: note,
            blockType: kind.blockType,
            content: trimmed,
            position: (note.reflections.map(\.position).max() ?? -1) + 1
        )
        context.insert(block)
        note.reflections.append(block)
        note.updatedAt = .now
        try? context.save()
    }

    private static func notes(for board: Board) -> [Item] {
        board.items
            .filter { $0.boardThinkingFor == board.id }
            .sorted { $0.createdAt < $1.createdAt }
    }

    // MARK: - Passages

    /// Every mark and note made on the board's items, newest first. Archived
    /// items count: putting a source away does not take back what was said.
    static func passages(in board: Board) -> [ReflectionBlock] {
        board.items
            .filter { $0.status != .dismissed && $0.boardThinkingFor == nil }
            .flatMap(\.reflections)
            .filter { !$0.content.isEmpty || !($0.highlight ?? "").isEmpty }
            .sorted { $0.createdAt > $1.createdAt }
    }
}
