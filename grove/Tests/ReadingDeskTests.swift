import Foundation
import SwiftData
import Testing
@testable import grove

@MainActor
struct ReadingDeskTests {
    private func makeContext() throws -> ModelContext {
        let configuration = ModelConfiguration(
            "ReadingDeskTests",
            schema: SharedModelContainer.schema,
            isStoredInMemoryOnly: true,
            cloudKitDatabase: .none
        )
        return ModelContext(try ModelContainer(for: SharedModelContainer.schema, configurations: [configuration]))
    }

    private func makeItem(
        _ title: String, status: ItemStatus = .active, progress: Double = 0, in context: ModelContext
    ) -> Item {
        let item = Item(title: title, type: .article)
        item.status = status
        item.readingProgress = progress
        context.insert(item)
        return item
    }

    @Test func storedFormatIsStable() {
        let item = Item(title: "A", type: .article)
        let date = Date(timeIntervalSince1970: 1_800_000_000)
        item.deskedAt = date
        item.finishedAt = date
        #expect(item.metadata["deskedAt"] == "2027-01-15T08:00:00Z")
        #expect(item.metadata["finishedAt"] == "2027-01-15T08:00:00Z")
        #expect(item.deskedAt == date)
        item.deskedAt = nil
        #expect(item.metadata["deskedAt"] == nil)
    }

    @Test func titleSplitsAtWholeWords() {
        func split(_ progress: Double) -> [String] {
            let parts = ReadingDesk.splitTitle("The valley the glacier left behind", progress: progress)
            return [parts.read, parts.rest]
        }
        #expect(split(0) == ["", "The valley the glacier left behind"])
        #expect(split(0.01) == ["The", " valley the glacier left behind"])
        #expect(split(0.61) == ["The valley the glacier", " left behind"])
        #expect(split(0.99) == ["The valley the glacier left", " behind"])
        #expect(split(1) == ["The valley the glacier left behind", ""])
        #expect(ReadingDesk.splitTitle("Settings", progress: 0.4).read == "Settings")
        #expect(ReadingDesk.splitTitle("", progress: 0.4).rest == "")
    }

    @Test func readingTheDeskChangesNothing() throws {
        let context = try makeContext()
        let old = makeItem("Old inbox item", status: .inbox, progress: 0.4, in: context)
        let before = old.metadata

        #expect(ReadingDesk.placed(in: [old]).isEmpty)
        #expect(ReadingDesk.partRead(in: [old], limit: 5).map(\.title) == ["Old inbox item"])
        #expect(old.status == .inbox)
        #expect(old.metadata == before)
    }

    @Test func aPieceTakenOffTheDeskIsNotOfferedAgain() throws {
        let context = try makeContext()
        let item = makeItem("A", progress: 0.4, in: context)
        ReadingDesk.place(item, in: context)
        ReadingDesk.putBack(item, in: context)
        #expect(ReadingDesk.placed(in: [item]).isEmpty)
        #expect(ReadingDesk.partRead(in: [item], limit: 5).isEmpty)

        ReadingDesk.place(item, in: context)
        #expect(ReadingDesk.placed(in: [item]).count == 1)
        #expect(item.offDeskAt == nil)
    }

    @Test func aSixthPieceIsShownAndNothingIsDropped() throws {
        let context = try makeContext()
        let items = (0..<6).map { makeItem("\($0)", in: context) }
        for (offset, item) in items.enumerated() {
            ReadingDesk.place(item, in: context, now: Date(timeIntervalSince1970: Double(offset)))
        }
        #expect(ReadingDesk.placed(in: items).map(\.title) == ["5", "4", "3", "2", "1", "0"])
    }

    @Test func finishingKeepsTheItemActiveAndItsSentenceSearchable() throws {
        let context = try makeContext()
        let item = makeItem("A", progress: 1, in: context)
        ReadingDesk.place(item, in: context)
        ReadingDesk.finish(item, sentence: "  Check after every step. ", in: context)

        #expect(item.status == .active)
        #expect(item.finishedAt != nil)
        #expect(item.deskedAt == nil)
        #expect(ReadingDesk.sentence(for: item) == "Check after every step.")
        #expect(item.reflections.count == 1)

        ReadingDesk.reopen(item, in: context)
        #expect(item.finishedAt == nil)
        #expect(ReadingDesk.placed(in: [item]).count == 1)
        #expect(item.reflections.count == 1)
    }

    @Test func finishingWithoutASentenceWritesNoReflection() throws {
        let context = try makeContext()
        let item = makeItem("A", in: context)
        ReadingDesk.finish(item, sentence: "  \n", in: context)
        #expect(item.finishedAt != nil)
        #expect(item.reflections.isEmpty)
        #expect(item.sentenceBlockID == nil)
    }

    @Test func minutesLeftFollowsProgress() throws {
        let context = try makeContext()
        let item = makeItem("A", progress: 0.5, in: context)
        #expect(ReadingDesk.minutesLeft(item) == nil)
        item.readTimeMinutes = 9
        #expect(ReadingDesk.minutesLeft(item) == 5)
        item.readingProgress = 1
        #expect(ReadingDesk.minutesLeft(item) == 1)
    }

    @Test func nearbySeparatesWhatWasWrittenFromWhatIsUnread() throws {
        let context = try makeContext()
        let source = makeItem("Source", in: context)
        let written = makeItem("Written", in: context)
        ReadingDesk.finish(written, sentence: "My words.", in: context)
        let unread = makeItem("Unread", in: context)
        let dismissed = makeItem("Dismissed", status: .dismissed, in: context)
        let all = [source, written, unread, dismissed]

        let result = NearbyReading.split(all.map(\.id), of: all, excluding: source, limit: 3)
        #expect(result.written.map(\.title) == ["Written"])
        #expect(result.unread.map(\.title) == ["Unread"])
    }

    // MARK: - Boards

    @Test func positionsAreAddedAndNeverReplaced() throws {
        let context = try makeContext()
        let board = Board(title: "Agents")
        context.insert(board)

        BoardThinking.record("First view.", as: .position, for: board, in: context)
        BoardThinking.record("Second view.", as: .position, for: board, in: context)
        BoardThinking.record("Added a check to my build.", as: .use, for: board, in: context)

        #expect(Set(BoardThinking.entries(.position, for: board).map(\.content)) == ["First view.", "Second view."])
        #expect(BoardThinking.entries(.use, for: board).map(\.content) == ["Added a check to my build."])
        #expect(board.items.count == 1)
        #expect(board.boardDescription == nil)
        #expect(BoardThinking.passages(in: board).isEmpty)
    }

    @Test func passagesIncludeArchivedSourcesButNotDismissedOnes() throws {
        let context = try makeContext()
        let board = Board(title: "Agents")
        context.insert(board)
        for (title, status) in [("Archived", ItemStatus.archived), ("Dismissed", .dismissed)] {
            let item = makeItem(title, status: status, in: context)
            item.boards.append(board)
            let block = ReflectionBlock(item: item, blockType: .keyInsight, highlight: title)
            context.insert(block)
            item.reflections.append(block)
        }
        try context.save()
        #expect(BoardThinking.passages(in: board).compactMap(\.highlight) == ["Archived"])
    }
}
