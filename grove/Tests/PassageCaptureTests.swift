import Foundation
import SwiftData
import Testing
@testable import grove

/// Passages from other apps end up as ordinary highlights, on one item per page.
@MainActor
struct PassageCaptureTests {
    private let page = URL(string: "https://example.com/article")!

    @Test func aNewPageJoinsTheLibraryWithThePassageAndTheWords() throws {
        let context = try makeContext()
        let board = Board(title: "Research")
        context.insert(board)

        let result = ReadingCapture.addPassage(
            "A line worth keeping", words: "  Because of this  ",
            fromPage: page, board: board, using: offlineCapture(context), in: context
        )

        #expect(!result.isDuplicate)
        #expect(result.item.sourceURL == page.absoluteString)
        #expect(result.item.status == .active)
        #expect(result.item.boards.map(\.id) == [board.id])
        let block = try #require(result.item.reflections.first)
        #expect(result.item.reflections.count == 1)
        #expect(block.highlight == "A line worth keeping")
        #expect(block.content == "Because of this")
        #expect(block.blockType == .keyInsight)
        #expect(block.position == 0)
    }

    @Test func aPageAlreadyInTheLibraryGetsThePassage() throws {
        let context = try makeContext()
        let item = insertArticle(in: context)
        ReadingCapture.addBlock(highlight: "First", words: "Mine", to: item, in: context)
        try context.save()

        let result = ReadingCapture.addPassage(
            "Second", words: "",
            fromPage: URL(string: "https://example.com/article/?utm_source=x#part")!,
            using: offlineCapture(context), in: context
        )

        #expect(result.isDuplicate)
        #expect(result.item.id == item.id)
        #expect(try context.fetchCount(FetchDescriptor<Item>()) == 1)
        let blocks = item.reflections.sorted { $0.position < $1.position }
        #expect(blocks.map(\.highlight) == ["First", "Second"])
        #expect(blocks.map(\.content) == ["Mine", ""])
        #expect(item.title == "An Article")
    }

    /// A board or question shows only sorted items, so an inbox item added to
    /// one has to leave the inbox to be seen there.
    @Test func addingAnInboxPageToABoardShowsItThere() throws {
        let context = try makeContext()
        let item = insertArticle(in: context)
        item.status = .inbox
        let board = Board(title: "Why?")
        context.insert(board)

        let result = offlineCapture(context).captureItemDetailed(input: page.absoluteString, board: board)

        #expect(result.isDuplicate)
        #expect(item.status == .active)
        #expect(Questions.pieces(of: board).map(\.id) == [item.id])
    }

    @Test func aFeedSuggestionIsKeptOnceSomethingIsWrittenOnIt() throws {
        let context = try makeContext()
        let item = insertArticle(in: context)
        // Already has its text, so keeping it does not fetch the page.
        item.content = "Body"
        item.isFeedSuggestion = true

        ReadingCapture.addPassage(
            "A line", words: "", fromPage: page, using: offlineCapture(context), in: context
        )

        #expect(!item.isFeedSuggestion)
        #expect(item.status == .active)
    }

    @Test func nothingIsAddedWhenThereIsNothingToAdd() throws {
        let context = try makeContext()
        let item = insertArticle(in: context)
        #expect(ReadingCapture.addBlock(highlight: " ", words: "\n", to: item, in: context) == nil)
        #expect(item.reflections.isEmpty)
    }

    // MARK: - Share extension

    @Test func aShareOfAKnownPageGivesItsPassageAndBoardToTheOneInTheLibrary() throws {
        let context = try makeContext()
        let existing = insertArticle(in: context)
        ReadingCapture.addBlock(highlight: "Earlier", words: "", to: existing, in: context)
        let board = Board(title: "Research")
        context.insert(board)

        for quote in ["Shared one", "Shared two"] {
            let shared = Item(title: "Shared", type: .article)
            shared.sourceURL = page.absoluteString
            shared.isPendingFromExtension = true
            shared.isFetchingMetadata = true
            context.insert(shared)
            ReadingCapture.addBlock(highlight: quote, words: "Note on \(quote)", to: shared, in: context)
            shared.boards.append(board)
        }
        try context.save()

        ExtensionItemProcessor.processIfNeeded(
            context: context,
            metadataFetcher: MockURLMetadataFetcher(),
            imageDownloader: MockImageDownloadService()
        )

        let items = try context.fetch(FetchDescriptor<Item>())
        #expect(items.map(\.id) == [existing.id])
        #expect(Set(existing.reflections.compactMap(\.highlight)) == ["Earlier", "Shared one", "Shared two"])
        #expect(Set(existing.reflections.map(\.content)) == ["", "Note on Shared one", "Note on Shared two"])
        #expect(Set(existing.reflections.map(\.position)) == [0, 1, 2])
        #expect(existing.boards.map(\.id) == [board.id])
        #expect(try context.fetchCount(FetchDescriptor<ReflectionBlock>()) == 3)
    }

    @Test func sharingAnIssueFromFollowingPutsItInTheInbox() throws {
        let context = try makeContext()
        let issue = insertArticle(in: context)
        issue.content = "Body"
        issue.isFeedSuggestion = true
        insertShare(in: context)

        drain(context)

        #expect(try context.fetch(FetchDescriptor<Item>()).map(\.id) == [issue.id])
        #expect(!issue.isFeedSuggestion)
        #expect(issue.status == .inbox)
    }

    @Test func aSharedPageStillInTheInboxLeavesItForTheChosenBoard() throws {
        let context = try makeContext()
        let existing = insertArticle(in: context)
        existing.status = .inbox
        let board = Board(title: "Why?")
        context.insert(board)
        insertShare(in: context).boards.append(board)

        drain(context)

        #expect(existing.status == .active)
        #expect(Questions.pieces(of: board).map(\.id) == [existing.id])
    }

    // MARK: - Saving again

    @Test func savingTheAddressOfAnIssueFromFollowingKeepsIt() throws {
        let context = try makeContext()
        let issue = insertArticle(in: context)
        issue.content = "Body"
        issue.status = .inbox
        issue.isFeedSuggestion = true

        let result = offlineCapture(context).captureItemDetailed(input: page.absoluteString)

        #expect(result.item.id == issue.id)
        #expect(!result.isDuplicate)
        #expect(!issue.isFeedSuggestion)
        #expect(issue.status == .inbox)
        #expect(offlineCapture(context).captureItemDetailed(input: page.absoluteString).isDuplicate)
    }

    @Test func aFetchThatNeverEndedStopsShowingAsLoading() {
        let item = Item(title: page.absoluteString, type: .article)
        #expect(!item.isAwaitingMetadata())
        item.isFetchingMetadata = true
        #expect(item.isAwaitingMetadata(at: item.createdAt.addingTimeInterval(10)))
        #expect(!item.isAwaitingMetadata(at: item.createdAt.addingTimeInterval(600)))
    }

    // MARK: - Helpers

    private func insertArticle(in context: ModelContext) -> Item {
        let item = Item(title: "An Article", type: .article)
        item.status = .active
        item.sourceURL = page.absoluteString
        context.insert(item)
        return item
    }

    @discardableResult
    private func insertShare(in context: ModelContext) -> Item {
        let shared = Item(title: "Shared", type: .article)
        shared.status = .inbox
        shared.sourceURL = page.absoluteString
        shared.isPendingFromExtension = true
        shared.isFetchingMetadata = true
        context.insert(shared)
        return shared
    }

    private func drain(_ context: ModelContext) {
        ExtensionItemProcessor.processIfNeeded(
            context: context,
            metadataFetcher: MockURLMetadataFetcher(),
            imageDownloader: MockImageDownloadService()
        )
    }

    private func offlineCapture(_ context: ModelContext) -> CaptureService {
        CaptureService(
            modelContext: context,
            metadataFetcher: MockURLMetadataFetcher(),
            imageDownloader: MockImageDownloadService()
        )
    }

    private func makeContext() throws -> ModelContext {
        let config = ModelConfiguration(
            "Tests",
            schema: SharedModelContainer.schema,
            isStoredInMemoryOnly: true,
            cloudKitDatabase: .none
        )
        return ModelContext(try ModelContainer(for: SharedModelContainer.schema, configurations: [config]))
    }
}
