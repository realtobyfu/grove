import Foundation

/// Other pieces close to one just finished: what the user already wrote, and
/// what they have not read yet. Uses the on-device index only. Closeness means
/// a similar subject; it says nothing about agreement, and the screens that
/// show it must not claim more.
@MainActor
enum NearbyReading {
    struct Result {
        var written: [Item] = []
        var unread: [Item] = []
        var isEmpty: Bool { written.isEmpty && unread.isEmpty }
    }

    /// Whole-item vectors over long texts sit closer together than a typed
    /// query does, so this is stricter than search. A starting value: tune it
    /// on a real library.
    private static let minScore = 0.6

    static func find(near item: Item, among items: [Item], limit: Int = 3) async -> Result {
        await EmbeddingIndexService.shared.indexItems(items.map(EmbeddingIndexService.snapshot))
        let matches = await EmbeddingIndexService.shared.search(
            query: EmbeddingIndexService.snapshot(item).text,
            limit: 40,
            minScore: minScore
        )
        return split(matches.map(\.id), of: items, excluding: item, limit: limit)
    }

    /// Keeps the index's order and sorts matches into the two groups.
    static func split(_ ids: [UUID], of items: [Item], excluding item: Item, limit: Int) -> Result {
        let byID = Dictionary(items.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var result = Result()
        for id in ids where id != item.id {
            guard let match = byID[id],
                  match.status != .dismissed, match.boardThinkingFor == nil else { continue }
            if match.type == .note || ReadingDesk.lastWords(on: match) != nil {
                if result.written.count < limit { result.written.append(match) }
            } else if match.finishedAt == nil, match.readingProgress < 0.5, !match.isSuggestionDismissed {
                if result.unread.count < limit { result.unread.append(match) }
            }
        }
        return result
    }

    static func sharedTags(_ a: Item, _ b: Item) -> [String] {
        let names = Set(a.tags.map(\.name))
        return b.tags.map(\.name).filter(names.contains).sorted()
    }
}
