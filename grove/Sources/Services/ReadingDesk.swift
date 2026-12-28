import Foundation
import SwiftData
import SwiftUI

/// What is being read now. The desk is a short list the user keeps, plus
/// pieces they started and left. Nothing here changes an item on its own:
/// every write follows something the user did.
@MainActor
enum ReadingDesk {
    /// How many pieces the desk is meant for. More are allowed and all shown,
    /// so two devices that each add one never lose either.
    static let comfortableSize = 5

    // MARK: - What is on it

    /// Pieces the user put here, last opened first.
    static func placed(in items: [Item]) -> [Item] {
        items
            .filter { $0.deskedAt != nil && isReadable($0) }
            .sorted { ($0.deskedAt ?? .distantPast) > ($1.deskedAt ?? .distantPast) }
    }

    /// Pieces started and left, offered while the desk has room. Worked out
    /// on the spot and never stored, so an old library is not rearranged.
    static func partRead(in items: [Item], limit: Int) -> [Item] {
        guard limit > 0 else { return [] }
        return Array(
            items
                .filter {
                    $0.deskedAt == nil && $0.offDeskAt == nil && $0.type != .note && isReadable($0)
                        && $0.readingProgress >= 0.03 && $0.readingProgress < 0.97
                }
                .sorted { $0.updatedAt > $1.updatedAt }
                .prefix(limit)
        )
    }

    private static func isReadable(_ item: Item) -> Bool {
        item.finishedAt == nil && item.status != .archived && item.status != .dismissed
    }

    static func minutesLeft(_ item: Item) -> Int? {
        guard let minutes = item.readTimeMinutes, minutes > 0 else { return nil }
        let left = Double(minutes) * (1 - min(max(item.readingProgress, 0), 1))
        return max(1, Int(left.rounded(.up)))
    }

    /// Splits a title where reading stopped, at the nearest whole word. A
    /// piece that was started always has a word read, and one that is not
    /// finished always has a word left, when there are two or more.
    static func splitTitle(_ title: String, progress: Double) -> (read: String, rest: String) {
        guard progress > 0 else { return ("", title) }
        guard progress < 1 else { return (title, "") }
        let words = title.split(separator: " ", omittingEmptySubsequences: true)
        guard words.count > 1 else { return (title, "") }

        let target = Double(title.count) * progress
        var best = 1
        var length = 0
        var smallestGap = Double.infinity
        for count in 1..<words.count {
            length += words[count - 1].count + (count > 1 ? 1 : 0)
            let gap = abs(Double(length) - target)
            if gap < smallestGap {
                smallestGap = gap
                best = count
            }
        }
        return (words[..<best].joined(separator: " "), " " + words[best...].joined(separator: " "))
    }

    /// The title in ink as far as it was read, and in grey after that.
    static func shadedTitle(_ item: Item) -> AttributedString {
        let parts = splitTitle(item.title, progress: item.readingProgress)
        var read = AttributedString(parts.read)
        read.foregroundColor = Color.textPrimary
        var rest = AttributedString(parts.rest)
        rest.foregroundColor = Color.textMuted
        return read + rest
    }

    /// The last thing the user wrote about this, for a small sheet.
    static func lastWords(on item: Item) -> String? {
        item.reflections
            .sorted { $0.createdAt > $1.createdAt }
            .lazy
            .map { $0.content.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { !$0.isEmpty }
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
