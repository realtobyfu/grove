import Foundation
import SwiftData

/// Fetches new issues from the feeds the user explicitly follows into the
/// Following inbox. Only enabled, explicitly subscribed sources are fetched;
/// Grove never subscribes to or fetches a feed on the user's behalf.
@MainActor
@Observable
final class FeedFetchService {
    static let shared = FeedFetchService()

    private static let refreshIntervalSeconds: TimeInterval = 4 * 60 * 60 // 4 hours
    private nonisolated static let maxNewItemsPerFeed = 20
    private static let maxErrorCount = 5

    private(set) var isRefreshing = false
    @ObservationIgnored private var lastRefreshAt: Date?

    /// Loads under way. A second request for a feed waits for the first, so
    /// its pieces are never added twice.
    @ObservationIgnored private var running: [UUID: Task<Outcome, Never>] = [:]
    /// Addresses in the library, kept for the length of one refresh.
    @ObservationIgnored private var knownURLs: Set<String>?
    /// Feeds that kept failing and have had this launch's one more try.
    @ObservationIgnored private var retried: Set<UUID> = []

    private enum Outcome {
        case fetched
        /// The site answered, but not with the feed.
        case refused
        /// No answer. Often it is this device that is offline.
        case unreachable
        /// The user removed the feed meanwhile.
        case removed
    }

    func refreshIfNeeded(in context: ModelContext) async {
        guard !isRefreshing else { return }
        if let last = lastRefreshAt,
           Date.now.timeIntervalSince(last) < Self.refreshIntervalSeconds {
            return
        }

        isRefreshing = true
        defer { isRefreshing = false }

        // A refresh that reached nothing does not count, so the next time the
        // app comes forward it tries again.
        if await fetchAllFeeds(in: context) {
            lastRefreshAt = .now
        }
    }

    /// Fetches a single source immediately, bypassing the refresh-interval
    /// throttle. Used right after the user subscribes so the feed's first
    /// posts appear without waiting for the next background cycle.
    func fetchNow(_ source: FeedSource, in context: ModelContext) async {
        await fetchNow(sourceID: source.id, in: context)
    }

    func fetchNow(sourceID: UUID, in context: ModelContext) async {
        guard let source = Self.source(sourceID, in: context),
              source.isEnabled, source.isExplicitSubscription else { return }
        _ = await fetch(sourceID, justFollowed: true, in: context)
    }

    // MARK: - Fetch All Feeds

    /// False when there were feeds to fetch and none could be reached.
    private func fetchAllFeeds(in context: ModelContext) async -> Bool {
        var descriptor = FetchDescriptor<FeedSource>()
        descriptor.predicate = #Predicate<FeedSource> { source in
            source.isEnabled == true
        }
        guard let enabledSources = try? context.fetch(descriptor) else { return false }
        // Enabled alone is not enough: early builds created auto-discovered
        // sources enabled by default. Those were never subscribed to and must
        // not be fetched.
        let sourceIDs = enabledSources.filter(\.isExplicitSubscription).map(\.id)

        knownURLs = existingItemURLs(in: context)
        defer { knownURLs = nil }

        var outcomes: [Outcome] = []
        for id in sourceIDs {
            // Looked up again: the user may remove a feed during the refresh.
            guard let source = Self.source(id, in: context) else { continue }
            // One that kept failing gets one try per launch.
            guard source.errorCount < Self.maxErrorCount || !retried.contains(id) else { continue }
            // lastFetchedAt syncs via CloudKit, so this also skips sources
            // another device fetched recently — fewer duplicate-item races.
            if let lastFetched = source.lastFetchedAt,
               Date.now.timeIntervalSince(lastFetched) < Self.refreshIntervalSeconds {
                continue
            }

            let keptFailing = source.errorCount >= Self.maxErrorCount
            let outcome = await fetch(id, justFollowed: false, in: context)
            if keptFailing, outcome != .unreachable { retried.insert(id) }
            outcomes.append(outcome)
        }

        return outcomes.isEmpty || outcomes.contains { $0 != .unreachable }
    }

    private func fetch(_ id: UUID, justFollowed: Bool, in context: ModelContext) async -> Outcome {
        if let task = running[id] { return await task.value }
        let task = Task { await load(id, justFollowed: justFollowed, in: context) }
        running[id] = task
        let outcome = await task.value
        running[id] = nil
        return outcome
    }

    private func load(_ id: UUID, justFollowed: Bool, in context: ModelContext) async -> Outcome {
        guard let stored = Self.source(id, in: context) else { return .removed }
        guard let url = FeedSubscriptionService.feedAddress(stored.feedURL) else {
            stored.errorCount += 1
            try? context.save()
            return .refused
        }

        var request = URLRequest(url: url)
        request.setValue("Grove/1.0", forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 15

        // Being offline is not the feed's failure, so it is not counted.
        guard let (data, response) = try? await URLSession.shared.data(for: request) else {
            return .unreachable
        }

        guard let source = Self.source(id, in: context) else { return .removed }
        guard let httpResponse = response as? HTTPURLResponse,
              (200..<300).contains(httpResponse.statusCode) else {
            source.errorCount += 1
            try? context.save()
            return .refused
        }

        // Update feed title if we don't have one yet
        if source.title == nil {
            source.title = FeedParserService.feedTitle(in: data)
        }

        let articles = FeedParserService.parse(data: data).compactMap { article in
            Self.pieceAddress(article.url, feedURL: httpResponse.url ?? url).map { (article, $0) }
        }
        if justFollowed {
            Self.takeBackPieces(at: articles.map(\.1), for: source, in: context)
        }
        let fresh = Self.newest(articles, publishedAt: { $0.0.publishedAt }, lastFetchedAt: source.lastFetchedAt)
        addPieces(fresh, from: source, in: context)

        // Reset error count on success
        source.errorCount = 0
        source.lastFetchedAt = .now
        try? context.save()
        return .fetched
    }

    private func addPieces(_ articles: [(FeedArticle, String)], from source: FeedSource, in context: ModelContext) {
        // Read after the download: another feed may have added pieces since.
        var existingURLs = knownURLs ?? existingItemURLs(in: context)

        for (article, address) in articles {
            // Match CaptureService's normalized dedupe so feed variants of an
            // already-saved article (e.g. ?utm_source=rss) don't slip through.
            guard existingURLs.insert(CaptureService.normalizedURLString(address)).inserted else { continue }

            let item = Item(title: article.title, type: .article)
            item.sourceURL = address
            item.status = .inbox
            // The feed description is an excerpt (often the issue's own
            // intro), not the article body: store it as list-preview summary
            // only. The reader loads the real page; promotion generates a
            // proper overview.
            if let description = article.description, !description.isEmpty {
                item.summary = String(description.prefix(200))
            }
            // Unkept issues live in Following, not inbox triage: every inbox
            // surface filters on this flag (`Item.isFeedSuggestion`), and
            // Keep clears it.
            item.isFeedSuggestion = true
            item.feedSourceID = source.id.uuidString
            item.publishedAt = article.publishedAt
            // Only the address. `FeedPictures` loads it if the piece is kept.
            item.thumbnailURL = FeedPictures.address(article.imageURL, of: address)

            context.insert(item)
        }

        if knownURLs != nil { knownURLs = existingURLs }
    }

    // MARK: - Which Pieces

    /// A piece's web address. Some feeds write it relative to their own.
    nonisolated static func pieceAddress(_ raw: String, feedURL: URL) -> String? {
        CaptureLink.webAddress(raw)
            ?? CaptureLink.webAddress(URL(string: raw, relativeTo: feedURL)?.absoluteString)
    }

    /// The pieces a refresh may add: at most the newest twenty and, after the
    /// first time, nothing dated well before the last fetch. Without this a
    /// long feed would hand over older and older posts as new, and a piece the
    /// user deleted would come back. The margin is for posts dated early.
    nonisolated static func newest<Piece>(
        _ pieces: [Piece],
        publishedAt: (Piece) -> Date?,
        lastFetchedAt: Date?
    ) -> [Piece] {
        let dated = pieces.map { (piece: $0, date: publishedAt($0)) }
        let ordered = dated.contains { $0.date == nil }
            ? dated
            : dated.sorted { ($0.date ?? .distantPast) > ($1.date ?? .distantPast) }
        let oldest = lastFetchedAt?.addingTimeInterval(-3 * 86_400)
        return ordered.prefix(maxNewItemsPerFeed)
            .filter { entry in
                guard let date = entry.date, let oldest else { return true }
                return date >= oldest
            }
            .map(\.piece)
    }

    /// Following a feed again: the pieces it left behind when it was removed
    /// come back under it, as they were. Otherwise its page would stay empty,
    /// because those addresses are already in the library.
    static func takeBackPieces(at addresses: [String], for source: FeedSource, in context: ModelContext) {
        let liveSourceIDs = Set(((try? context.fetch(FetchDescriptor<FeedSource>())) ?? []).map(\.id.uuidString))
        let wanted = Set(addresses.map(CaptureService.normalizedURLString))
        let items: [Item] = context.fetchAll()
        for item in items where item.status != .dismissed {
            guard let oldSource = item.feedSourceID, !liveSourceIDs.contains(oldSource),
                  let url = item.sourceURL,
                  wanted.contains(CaptureService.normalizedURLString(url)) else { continue }
            item.feedSourceID = source.id.uuidString
            // Set together by `FeedSubscriptionService.delete` on unread ones.
            if item.isSuggestionDismissed {
                item.isSuggestionDismissed = false
                item.isFeedIssueRead = false
            }
        }
    }

    private static func source(_ id: UUID, in context: ModelContext) -> FeedSource? {
        try? context.fetch(FetchDescriptor<FeedSource>(predicate: #Predicate { $0.id == id })).first
    }

    // MARK: - Deduplication

    /// All source URLs already in the library. Built once per refresh cycle;
    /// `addPieces` appends the URLs created during it.
    private func existingItemURLs(in context: ModelContext) -> Set<String> {
        let descriptor = FetchDescriptor<Item>()
        guard let items = try? context.fetch(descriptor) else { return [] }
        return Set(items.compactMap(\.sourceURL).map(CaptureService.normalizedURLString))
    }
}
