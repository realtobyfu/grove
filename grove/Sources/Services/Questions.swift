import Foundation
import SwiftData

extension Board {
    /// A question is an ordinary board whose name ends in a question mark.
    /// Nothing is stored for it, so renaming a board is all it takes.
    var isQuestion: Bool { Self.isQuestion(title) }

    static func isQuestion(_ title: String) -> Bool {
        guard let last = title.trimmingCharacters(in: .whitespacesAndNewlines).last else { return false }
        return last == "?" || last == "？" || last == "؟"
    }
}

/// What the Questions page shows. Reading it changes nothing; every write
/// here follows something the user did.
@MainActor
enum Questions {
    /// The pieces of a question for its row: most read first, then newest.
    static func pieces(of board: Board) -> [Item] {
        // Progress is read once for each piece: it is parsed from stored text.
        var read: [(item: Item, progress: Double)] = []
        for item in board.items where item.status == .active && item.boardThinkingFor == nil {
            read.append((item: item, progress: item.shownProgress))
        }
        read.sort { a, b in
            if a.progress != b.progress { return a.progress > b.progress }
            return a.item.createdAt > b.item.createdAt
        }
        return read.map { $0.item }
    }

    /// Starts a question, with pieces for it if there are any. A board that
    /// already has this name gets them instead.
    @discardableResult
    static func add(_ text: String, with items: [Item] = [], in context: ModelContext) -> Board? {
        var title = BoardSuggestionEngine.cleanedBoardName(text)
        guard !title.isEmpty else { return nil }
        if !Board.isQuestion(title) { title += "?" }

        BoardViewModel(modelContext: context).createBoard(title: title, icon: nil)
        let boards: [Board] = context.fetchAll()
        guard let board = boards.first(where: {
            $0.title.localizedCaseInsensitiveCompare(title) == .orderedSame
        }) else { return nil }

        let viewModel = ItemViewModel(modelContext: context)
        for item in items { viewModel.assignToBoard(item, board: board) }
        return board
    }

    // MARK: - Nearby

    /// Unread pieces that no question holds yet, newest first. The number is
    /// limited because each is compared with every other one, and per
    /// newsletter so that a busy one leaves room for the rest.
    static func withoutQuestion(_ items: [Item], limit: Int = 200, limitPerNewsletter: Int = 20) -> [Item] {
        let waiting: [Item] = items.filter { isWaiting($0) }.sorted { a, b in a.createdAt > b.createdAt }
        var result: [Item] = []
        var issues: [String: Int] = [:]
        for item in waiting {
            if result.count >= limit { break }
            if let source = item.feedSourceID {
                let count = issues[source, default: 0]
                if count >= limitPerNewsletter { continue }
                issues[source] = count + 1
            }
            result.append(item)
        }
        return result
    }

    private static func isWaiting(_ item: Item) -> Bool {
        guard item.type != .note, item.status == .active || item.status == .inbox else { return false }
        guard item.finishedAt == nil, item.readingProgress < 0.5, !item.isSuggestionDismissed else { return false }
        // An issue that was opened and not kept is done with.
        if item.isFeedSuggestion && item.isFeedIssueRead { return false }
        return !item.boards.contains(where: \.isQuestion)
    }

    /// Whole texts score high against each other, so this is stricter than
    /// search. A starting value: tune it on a real library.
    private static let minScore = 0.7

    /// Unread pieces that seem to belong together, found on the device.
    static func nearby(among items: [Item]) async -> [UUID] {
        let waiting = withoutQuestion(items)
        guard waiting.count >= 3 else { return [] }
        let candidates = waiting.map(\.id)
        var sources: [UUID: String] = [:]
        for item in waiting { sources[item.id] = item.feedSourceID }
        await EmbeddingIndexService.shared.indexItems(items.map(EmbeddingIndexService.snapshot))
        return await EmbeddingIndexService.shared.closestGroup(
            among: candidates, minScore: minScore, dismissed: dismissedGroups(), sources: sources
        )
    }

    /// Groups the user called not related. Kept on this device, outside the
    /// library, because they say nothing about the pieces themselves.
    private static let dismissedKey = "grove.nearby.dismissedGroups"

    static func dismissedGroups(in defaults: UserDefaults = .standard) -> [Set<UUID>] {
        (defaults.array(forKey: dismissedKey) as? [[String]] ?? [])
            .map { Set($0.compactMap(UUID.init(uuidString:))) }
    }

    static func dismiss(_ group: [UUID], in defaults: UserDefaults = .standard) {
        let stored = defaults.array(forKey: dismissedKey) as? [[String]] ?? []
        defaults.set(Array((stored + [group.map(\.uuidString)]).suffix(100)), forKey: dismissedKey)
    }
}

extension Item {
    /// How much of its picture is in color. A finished piece counts as read
    /// wherever it was read, and a note is the user's own.
    var shownProgress: Double {
        finishedAt != nil || type == .note ? 1 : min(max(readingProgress, 0), 1)
    }
}
