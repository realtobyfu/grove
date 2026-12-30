import Foundation
import SwiftData

/// What is being read now. The desk is a short list the user keeps, plus
/// pieces they started and left. Nothing here changes an item on its own:
/// every write follows something the user did.
@MainActor
enum ReadingDesk {
    /// How many pieces the desk is meant for. More are allowed and all shown,
    /// so two devices that each add one never lose either.
    static let comfortableSize = 5

    /// Today offers what was read or written in the last three weeks, so that
    /// someone who comes by once a week still finds it and an old pile does
    /// not wait for them. Pieces the user put on the desk stay until taken off.
    static let recentDays = 21

    // MARK: - What is on it

    /// Pieces the user put here, last opened first.
    static func placed(in items: [Item]) -> [Item] {
        items
            .filter { $0.deskedAt != nil && isReadable($0) }
            .sorted { ($0.deskedAt ?? .distantPast) > ($1.deskedAt ?? .distantPast) }
    }

    /// Pieces started and left, offered while the desk has room. Worked out
    /// on the spot and never stored, so an old library is not rearranged.
    /// Older ones stay in the library; when the desk would be empty, the last
    /// of them is offered alone.
    static func partRead(in items: [Item], limit: Int, now: Date = .now) -> [Item] {
        guard limit > 0 else { return [] }
        let started = items
            .filter(isStarted)
            .map { (item: $0, readAt: readAt($0)) }
            .sorted { $0.readAt > $1.readAt }
        let recent = started.filter { isRecent($0.readAt, now: now) }
        if recent.isEmpty, placed(in: items).isEmpty {
            return started.prefix(1).map { $0.item }
        }
        return recent.prefix(limit).map { $0.item }
    }

    /// Whether the desk may offer this piece by itself.
    static func isOffered(_ item: Item, now: Date = .now) -> Bool {
        isStarted(item) && isRecent(readAt(item), now: now)
    }

    private static func isStarted(_ item: Item) -> Bool {
        item.deskedAt == nil && item.offDeskAt == nil && item.type != .note && isReadable(item)
            && isPartWay(item)
    }

    private static let startedProgress = 0.03

    /// What to remember of a report from the reader. The end of a long piece
    /// is reached by scrolling there. A piece that fits on one screen reports
    /// 2: it is only started, and stays on Today until the user finishes it.
    static func progressToStore(_ reported: Double, for item: Item) -> Double {
        guard reported >= 2 else { return min(max(reported, 0), 1) }
        if item.finishedAt != nil { return 1 }
        return isPartWay(item) ? item.readingProgress : startedProgress
    }

    /// Where to open a document, from 0. One that was finished opens at its
    /// first page again, as an article does.
    static func page(toOpen item: Item, of count: Int) -> Int {
        guard count > 1, item.finishedAt == nil || item.readingProgress < 0.99 else { return 0 }
        return min(max(Int((item.readingProgress * Double(count - 1)).rounded()), 0), count - 1)
    }

    private static func isPartWay(_ item: Item) -> Bool {
        item.readingProgress >= startedProgress && item.readingProgress < 0.97
    }

    private static func readAt(_ item: Item) -> Date {
        item.lastReadAt ?? item.updatedAt
    }

    /// The piece that stands first: the first one placed, or else the first
    /// one part-read. The same piece `DeskSection` leads with.
    static func lead(in items: [Item], now: Date = .now) -> Item? {
        placed(in: items).first ?? partRead(in: items, limit: 1, now: now).first
    }

    static func isEmpty(in items: [Item]) -> Bool {
        placed(in: items).isEmpty && partRead(in: items, limit: 1).isEmpty
    }

    private static func isRecent(_ date: Date, now: Date) -> Bool {
        date > now.addingTimeInterval(-Double(recentDays) * 86_400)
    }

    private static func isReadable(_ item: Item) -> Bool {
        item.finishedAt == nil && item.status != .archived && item.status != .dismissed
    }

    static func minutesLeft(_ item: Item) -> Int? {
        guard let minutes = item.readTimeMinutes, minutes > 0 else { return nil }
        let left = Double(minutes) * (1 - min(max(item.readingProgress, 0), 1))
        return max(1, Int(left.rounded(.up)))
    }

    /// What it is about: its one-line summary, or how it starts.
    static func about(_ item: Item) -> String? {
        [item.summary, item.previewText]
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { !$0.isEmpty && $0 != item.title }
    }

    /// The last thing the user wrote about this, for a small sheet.
    static func lastWords(on item: Item) -> String? {
        item.reflections
            .sorted { $0.createdAt > $1.createdAt }
            .lazy
            .map { $0.content.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { !$0.isEmpty }
    }

    // MARK: - Notes beside it

    /// Notes written or changed lately, newest first, filed or not. Leaves
    /// out notes on the desk and the ones that hold a board's positions.
    static func recentNotes(in items: [Item], limit: Int = 3, now: Date = .now) -> [Item] {
        Array(
            items
                .filter {
                    $0.type == .note && ($0.status == .active || $0.status == .inbox)
                        && isRecent($0.updatedAt, now: now)
                        && $0.boardThinkingFor == nil && $0.deskedAt == nil
                }
                .sorted { $0.updatedAt > $1.updatedAt }
                .prefix(limit)
        )
    }

    /// The note's title, or how it starts if it was saved without one.
    static func noteLine(_ note: Item) -> String {
        guard note.title == "Untitled Note" else { return note.title }
        let firstLine = (note.content ?? "")
            .split(whereSeparator: \.isNewline)
            .map { $0.drop { $0 == "#" || $0.isWhitespace } }
            .first { !$0.isEmpty }
        return firstLine.map(String.init) ?? note.title
    }

    // MARK: - Changing it

    /// Putting a piece on the desk is choosing it, so a feed suggestion or an
    /// inbox item becomes a normal library item.
    static func place(_ item: Item, in context: ModelContext, now: Date = .now) {
        item.promoteFromFeedSuggestionIfNeeded()
        if item.status == .inbox || item.status == .queued || item.status == .archived {
            item.status = .active
        }
        item.finishedAt = nil
        item.deskedAt = now
        item.offDeskAt = nil
        item.updatedAt = now
        try? context.save()
        FeedPictures.want([item], in: context)
    }

    static func putBack(_ item: Item, in context: ModelContext, now: Date = .now) {
        item.deskedAt = nil
        item.offDeskAt = now
        try? context.save()
    }

    /// Opening a piece from the desk brings it to the front.
    static func bringToFront(_ item: Item, in context: ModelContext, now: Date = .now) {
        guard item.deskedAt != nil else { return }
        item.deskedAt = now
        try? context.save()
    }

    /// Ends a read. The sentence is an ordinary reflection, so search, chat,
    /// export and older versions of the app all see it. `status` is left
    /// alone except for an unsorted item, which has now plainly been kept.
    static func finish(_ item: Item, sentence: String, in context: ModelContext, now: Date = .now) {
        let trimmed = sentence.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            let block = ReflectionBlock(
                item: item,
                blockType: .keyInsight,
                content: trimmed,
                position: (item.reflections.map(\.position).max() ?? -1) + 1
            )
            context.insert(block)
            item.reflections.append(block)
            item.sentenceBlockID = block.id
        }
        ReadingCapture.promoteAfterWriting(item, in: context)
        if item.status == .inbox || item.status == .queued {
            item.status = .active
        }
        item.finishedAt = now
        item.deskedAt = nil
        item.updatedAt = now
        try? context.save()
    }

    /// Takes back a finish. The sentence stays: it is the user's writing.
    static func reopen(_ item: Item, in context: ModelContext, now: Date = .now) {
        item.finishedAt = nil
        item.deskedAt = now
        item.offDeskAt = nil
        item.updatedAt = now
        try? context.save()
    }

    static func sentence(for item: Item) -> String? {
        guard let id = item.sentenceBlockID else { return nil }
        return item.reflections.first { $0.id == id }?.content
    }
}
