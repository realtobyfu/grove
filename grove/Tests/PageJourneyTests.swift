import Foundation
import SwiftData
import SwiftUI
import Testing
@testable import grove

/// Small things that went wrong when walking through the app page by page.
@Suite(.serialized)
@MainActor
struct PageJourneyTests {
    private func makeContext() throws -> ModelContext {
        let schema = Schema([Item.self, Board.self, Tag.self, Connection.self, ReflectionBlock.self, FeedSource.self])
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        return ModelContext(try ModelContainer(for: schema, configurations: [configuration]))
    }

    @Test func choosingThePageAlreadySelectedLeavesTheOpenPiece() {
        let viewModel = ContentViewModel()
        let item = Item(title: "A piece", type: .article)
        viewModel.selection = .home
        viewModel.selectedItem = item
        viewModel.openedItem = item
        viewModel.showSearch = true

        viewModel.show(.home)

        #expect(viewModel.selection == .home)
        #expect(viewModel.openedItem == nil)
        #expect(viewModel.selectedItem == nil)
        #expect(!viewModel.showSearch)
    }

    @Test func boardsWithTheSameNumberKeepOneOrder() throws {
        let context = try makeContext()
        for day in [3, 1, 2] {
            let board = Board(title: "Board \(day)")
            board.createdAt = Date(timeIntervalSince1970: Double(day) * 86_400)
            context.insert(board)
        }
        try context.save()

        let boards = try context.fetch(FetchDescriptor<Board>(sortBy: Board.inOrder))

        #expect(boards.map(\.title) == ["Board 1", "Board 2", "Board 3"])
    }

    @Test func searchNamesTheSiteAndNotTheWholeAddress() async throws {
        let context = try makeContext()
        let item = Item(title: "Spaced practice", type: .article)
        item.sourceURL = "https://www.journal.example/2026/spaced-practice?ref=feed"
        item.status = .active
        context.insert(item)
        try context.save()
        let viewModel = SearchViewModel(modelContext: context, debounceNanoseconds: 1_000_000)

        viewModel.updateQuery("spaced")
        viewModel.flushPendingSearch()

        #expect(viewModel.results[.item]?.first?.subtitle == "journal.example")
    }

    @Test func searchFindsAHighlightThatHasNoNote() throws {
        let context = try makeContext()
        let item = Item(title: "A piece", type: .article)
        context.insert(item)
        let block = ReflectionBlock(item: item, blockType: .keyInsight, highlight: "Forgetting is part of learning")
        context.insert(block)
        try context.save()
        let viewModel = SearchViewModel(modelContext: context, debounceNanoseconds: 1_000_000)

        viewModel.updateQuery("forgetting")
        viewModel.flushPendingSearch()

        #expect(viewModel.results[.reflection]?.first?.title == "Forgetting is part of learning")
    }

    @Test func reloadingASearchSeesWhatWasAddedSince() throws {
        let context = try makeContext()
        let viewModel = SearchViewModel(modelContext: context, debounceNanoseconds: 1_000_000)
        viewModel.updateQuery("lichen")
        viewModel.flushPendingSearch()
        #expect(viewModel.totalResultCount == 0)

        context.insert(Item(title: "Lichen on stone", type: .article))
        try context.save()
        viewModel.reload()

        #expect(viewModel.results[.item]?.first?.title == "Lichen on stone")
    }

    @Test func aReplacedLoadOrADownloadIsNotAPageThatFailed() {
        func tells(_ domain: String, _ code: Int) -> Bool {
            ArticleLoadFailure.isWorthTelling(NSError(domain: domain, code: code))
        }
        #expect(tells(NSURLErrorDomain, NSURLErrorNotConnectedToInternet))
        #expect(tells(NSURLErrorDomain, NSURLErrorCannotFindHost))
        #expect(!tells(NSURLErrorDomain, NSURLErrorCancelled))
        #expect(!tells("WebKitErrorDomain", 102))
    }

    @Test func aQuoteIsOnlyAsTallAsItsWords() {
        let quote = HighlightQuoteChip(quote: "When two places hold the same state, one of them is wrong.", kicker: "From article")
        let offered = CGSize(width: 320, height: 800)

        let size = NSHostingController(rootView: quote).sizeThatFits(in: offered)

        #expect(size.height > 20)
        #expect(size.height < 120)
    }

    /// The system stretches a page's scroll view up behind the title bar. It
    /// must not lie over the icons there, or they show and do nothing. Only
    /// the app's own window does this, not one made by hand, so the test looks
    /// at the window of the app that hosts the tests. Its library is empty.
    @Test func theTopRowGetsItsClicksAndNotThePageUnderIt() async throws {
        var found: NSWindow?
        for _ in 0..<50 where found == nil {
            found = NSApp.windows.first { $0.isVisible && $0.styleMask.contains([.titled, .fullSizeContentView]) }
            if found == nil { try await Task.sleep(for: .milliseconds(100)) }
        }
        let window = try #require(found, "The app opened no window")
        window.layoutIfNeeded()
        let frameView = try #require(window.contentView?.superview)
        func isInsideScrollView(x: CGFloat, fromTop y: CGFloat) -> Bool {
            var view = frameView.hitTest(NSPoint(x: x, y: window.frame.height - y))
            while let current = view {
                if current is NSScrollView { return true }
                view = current.superview
            }
            return false
        }

        // Lower down the sidebar is a scroll view, so the test can tell.
        #expect(isInsideScrollView(x: 89, fromTop: 400))
        #expect(!isInsideScrollView(x: 89, fromTop: 17), "Hide Sidebar")
        #expect(!isInsideScrollView(x: window.frame.width - 22, fromTop: 17), "Show Chat")
    }
}
