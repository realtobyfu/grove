import Foundation
import SwiftData
import Testing
@testable import grove

/// Following a feed: which address is loaded, what the feed is called, and
/// which of its pieces a refresh adds.
@MainActor
struct FeedFetchTests {
    // MARK: - Addresses

    @Test func typedAddressesBecomeOnesTheAppCanLoad() {
        func loaded(_ typed: String) -> String? { FeedSubscriptionService.feedAddress(typed)?.absoluteString }
        #expect(loaded(" example.com/feed \n") == "https://example.com/feed")
        #expect(loaded("http://example.com/feed") == "https://example.com/feed")
        #expect(loaded("feed://example.com/rss") == "https://example.com/rss")
        #expect(loaded("feed:https://example.com/rss") == "https://example.com/rss")
        #expect(loaded("https://example.com/?feed=rss2") == "https://example.com/?feed=rss2")
        #expect(loaded("ftp://example.com/feed") == nil)
        #expect(loaded("") == nil)
    }

    @Test func spellingsOfOneAddressAreOneFeed() {
        let key = FeedSubscriptionService.feedKey("https://example.com/feed")
        #expect(FeedSubscriptionService.feedKey("http://www.example.com/feed/") == key)
        #expect(FeedSubscriptionService.feedKey("https://Example.com/feed") == key)
        #expect(FeedSubscriptionService.feedKey("https://example.com/comments/feed") != key)
    }

    @Test func advertisedFeedsAreCompletedAndDecoded() throws {
        let page = try #require(URL(string: "https://example.com/blog/"))
        let html = #"""
        <link rel="alternate" type="application/rss+xml" href="/?feed=rss2&amp;lang=en">
        <link rel="alternate" type="application/atom+xml" href="atom.xml">
        """#
        #expect(FeedSubscriptionService.advertisedFeedURLs(in: html, baseURL: page) == [
            "https://example.com/?feed=rss2&lang=en",
            "https://example.com/blog/atom.xml",
        ])
    }

    @Test func pieceAddressesAreWebAddresses() throws {
        let feed = try #require(URL(string: "https://example.com/blog/feed.xml"))
        #expect(FeedFetchService.pieceAddress("https://other.com/a", feedURL: feed) == "https://other.com/a")
        #expect(FeedFetchService.pieceAddress("/posts/1", feedURL: feed) == "https://example.com/posts/1")
        #expect(FeedFetchService.pieceAddress("file:///etc/hosts", feedURL: feed) == nil)
    }

    // MARK: - Reading a feed

    @Test func feedNameIsTheFeedsAndNotAPieces() {
        let feed = Data("""
        <rss><channel><title><![CDATA[Ink &amp; Paper]]></title>
        <item><title>First piece</title><link>https://a.com/1</link></item></channel></rss>
        """.utf8)
        #expect(FeedParserService.feedTitle(in: feed) == "Ink & Paper")
        #expect(FeedParserService.feedTitle(in: Data("<html><head><title>Home</title></head></html>".utf8)) == nil)
    }

    @Test func piecesWithoutTitleOrLinkAreKept() {
        let feed = Data("""
        <rss><channel><title>Notes</title>
        <item><guid>https://a.com/1</guid><description>&lt;p&gt;A short post.&lt;/p&gt;</description></item>
        </channel></rss>
        """.utf8)
        let pieces = FeedParserService.parse(data: feed)
        #expect(pieces.map(\.title) == ["A short post."])
        #expect(pieces.map(\.url) == ["https://a.com/1"])
    }

    @Test func entryKeepsItsOwnTitle() {
        let feed = Data("""
        <feed><title>Planet</title><entry><title>It&amp;#8217;s here</title>
        <link href="https://a.com/1"/><source><title>Elsewhere</title><link href="https://b.com"/></source>
        </entry></feed>
        """.utf8)
        let pieces = FeedParserService.parse(data: feed)
        #expect(pieces.map(\.title) == ["It’s here"])
        #expect(pieces.map(\.url) == ["https://a.com/1"])
        #expect(FeedParserService.feedTitle(in: feed) == "Planet")
    }

    // MARK: - Which pieces

    @Test func refreshDoesNotHandOverOlderPosts() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let day: TimeInterval = 86_400
        // One post a day, oldest first.
        let posts = (0..<60).reversed().map { now.addingTimeInterval(-Double($0) * day) }

        let first = FeedFetchService.newest(posts, publishedAt: { $0 }, lastFetchedAt: nil)
        #expect(first.count == 20)
        #expect(first.first == now)

        let later = FeedFetchService.newest(posts, publishedAt: { $0 }, lastFetchedAt: now)
        #expect(later == (0...3).map { now.addingTimeInterval(-Double($0) * day) })

        let undated = FeedFetchService.newest(Array(0..<30), publishedAt: { _ in nil }, lastFetchedAt: now)
        #expect(undated == Array(0..<20))
    }

    @Test func followingAgainBringsBackWhatWasLeft() throws {
        let schema = SharedModelContainer.schema
        let config = ModelConfiguration(
            "FeedFetchTests", schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none
        )
        let context = ModelContext(try ModelContainer(for: schema, configurations: [config]))

        let old = FeedSource(feedURL: "https://a.com/feed", domain: "a.com", isUserSubscribed: true)
        context.insert(old)
        func piece(_ path: String) -> Item {
            let item = Item(title: path, type: .article)
            item.sourceURL = "https://a.com/\(path)"
            item.feedSourceID = old.id.uuidString
            item.isFeedSuggestion = true
            item.status = .inbox
            context.insert(item)
            return item
        }
        let unread = piece("unread")
        let read = piece("read")
        read.isFeedIssueRead = true
        let hidden = piece("hidden")
        hidden.status = .dismissed
        let gone = piece("no-longer-in-the-feed")
        try context.save()
        FeedSubscriptionService.delete(old, in: context)

        let again = FeedSubscriptionService.subscribe(feedURL: "https://a.com/feed", in: context)
        FeedFetchService.takeBackPieces(
            at: ["https://a.com/unread", "https://a.com/read", "https://a.com/hidden"],
            for: again, in: context
        )

        #expect(unread.feedSourceID == again.id.uuidString)
        #expect(!unread.isFeedIssueRead)
        #expect(!unread.isSuggestionDismissed)
        #expect(read.feedSourceID == again.id.uuidString)
        #expect(read.isFeedIssueRead)
        #expect(hidden.feedSourceID != again.id.uuidString)
        #expect(gone.feedSourceID != again.id.uuidString)
    }
}
