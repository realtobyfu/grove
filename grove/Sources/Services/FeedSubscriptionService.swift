import Foundation
import SwiftData

extension FeedSource {
    /// Whether the user chose to follow this feed: subscribed through the
    /// Follow bar, the directory, or a pasted URL. Legacy manual sources
    /// predate `isUserSubscribed` and count too. Auto-discovered sources the
    /// user never subscribed to do not, even if an early build left them
    /// enabled, so they are never fetched.
    var isExplicitSubscription: Bool {
        isUserSubscribed || !isAutoDiscovered
    }
}

/// Centralizes newsletter/RSS subscription mutations so the two entry points
/// (SubscriptionsSettingsView and NewsletterDirectoryView) share one dedupe and
/// subscribe rule instead of hand-rolling it each. Feed URLs are matched with
/// the same normalization CaptureService uses for item URLs.
@MainActor
enum FeedSubscriptionService {
    enum AddFeedError: LocalizedError {
        case invalidURL
        case unreachable
        case notAFeed

        var errorDescription: String? {
            switch self {
            case .invalidURL: "Enter a valid http(s) URL."
            case .unreachable: "Couldn't reach that URL."
            case .notAFeed: "Couldn't find a feed at that site. Try pasting its RSS or Atom URL directly."
            }
        }
    }

    /// Subscribes to an existing known source: enables it, marks it
    /// user-subscribed, and clears any prior error count.
    static func subscribe(_ source: FeedSource, in context: ModelContext) {
        source.isEnabled = true
        source.isUserSubscribed = true
        source.errorCount = 0
        try? context.save()
        fetchFirstPieces(of: source, in: context)
    }

    /// Following a feed shows its pieces at once, from every place that
    /// offers it, instead of at the next refresh.
    private static func fetchFirstPieces(of source: FeedSource, in context: ModelContext) {
        guard !TestHost.isActive else { return }
        let id = source.id
        Task { await FeedFetchService.shared.fetchNow(sourceID: id, in: context) }
    }

    /// Subscribes by feed URL, reusing an existing source (matched on a
    /// normalized URL) or inserting a new one. Returns the resulting source.
    @discardableResult
    static func subscribe(
        feedURL: String,
        domain: String? = nil,
        title: String? = nil,
        in context: ModelContext
    ) -> FeedSource {
        let key = feedKey(feedURL)
        let existing = (try? context.fetch(FetchDescriptor<FeedSource>()))?
            .first { feedKey($0.feedURL) == key }

        if let existing {
            if let title, existing.title == nil { existing.title = title }
            subscribe(existing, in: context)
            return existing
        }

        let source = FeedSource(
            feedURL: feedURL,
            domain: domain ?? domainFrom(feedURL),
            title: title,
            isAutoDiscovered: false,
            isEnabled: true,
            isUserSubscribed: true
        )
        context.insert(source)
        try? context.save()
        fetchFirstPieces(of: source, in: context)
        return source
    }

    // MARK: - Addresses

    /// The web address to load for what the user typed, or what a page or an
    /// older version stored. The app cannot load plain http, so those are asked
    /// for over https. Nil when it is no web address.
    nonisolated static func feedAddress(_ raw: String) -> URL? {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        // "feed://site/rss" and "feed:https://site/rss" are links to a feed.
        if text.lowercased().hasPrefix("feed:") {
            text = String(text.dropFirst(5))
            if text.hasPrefix("//") { text = "https:" + text }
        }
        if !text.contains("://") { text = "https://" + text }
        guard var parts = URLComponents(string: text),
              let scheme = parts.scheme?.lowercased(), ["http", "https"].contains(scheme),
              let host = parts.host, !host.isEmpty else { return nil }
        if scheme == "http", parts.port == nil { parts.scheme = "https" }
        return parts.url
    }

    /// The same for every spelling of one feed's address.
    nonisolated static func feedKey(_ address: String) -> String {
        var key = CaptureService.normalizedURLString(address)
        for prefix in ["https://", "http://", "www."] where key.hasPrefix(prefix) {
            key = String(key.dropFirst(prefix.count))
        }
        return key.hasSuffix("/") ? String(key.dropLast()) : key
    }

    /// Validates a user-entered feed URL (fetch + parse) and subscribes on
    /// success. Network + parsing live here rather than in the view.
    static func validateAndAdd(urlString: String, in context: ModelContext) async -> Result<FeedSource, AddFeedError> {
        guard let url = feedAddress(urlString) else { return .failure(.invalidURL) }

        var request = URLRequest(url: url)
        request.setValue("Grove/1.0", forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 15

        guard let (data, response) = try? await URLSession.shared.data(for: request),
              let httpResponse = response as? HTTPURLResponse,
              (200..<300).contains(httpResponse.statusCode) else {
            return .failure(.unreachable)
        }

        guard !FeedParserService.parse(data: data).isEmpty else {
            // Not a feed — likely a blog or site homepage. Following someone's
            // blog by pasting its plain URL is the common case, so discover the
            // site's feed instead of rejecting.
            return await addByDiscoveringFeed(fromPage: data, pageURL: httpResponse.url ?? url, in: context)
        }

        let source = subscribe(
            feedURL: url.absoluteString,
            domain: domainFrom(url.absoluteString),
            title: FeedParserService.feedTitle(in: data),
            in: context
        )
        return .success(source)
    }

    // MARK: - Deleting a Subscription

    /// Deletes a source and dismisses its unkept, unread issues: they are
    /// marked read and dismissed, the state the old suggestion expiry left
    /// them in, so nothing keeps counting them. Kept (promoted) issues and
    /// issues already read are left as they are.
    static func delete(_ source: FeedSource, in context: ModelContext) {
        let sourceID = source.id.uuidString
        let items: [Item] = context.fetchAll()
        for item in items
        where item.feedSourceID == sourceID && item.isFeedSuggestion && !item.isFeedIssueRead {
            item.isFeedIssueRead = true
            item.isSuggestionDismissed = true
        }
        context.delete(source)
        try? context.save()
    }

    // MARK: - Unread Issues

    /// Whether an issue counts as unread on Following: not dismissed, not
    /// read, and from a source that still exists. The Following list groups
    /// by live source, so an issue whose source was deleted is never shown
    /// and must not be counted either.
    static func isUnreadIssue(_ item: Item, liveSourceIDs: Set<String>) -> Bool {
        guard item.isNewsletterIssue,
              item.status != .dismissed,
              !item.isFeedIssueRead,
              let sourceID = item.feedSourceID else { return false }
        return liveSourceIDs.contains(sourceID)
    }

    /// The Following unread count every badge shows.
    static func unreadIssueCount(items: [Item], sources: [FeedSource]) -> Int {
        let liveSourceIDs = Set(sources.map(\.id.uuidString))
        return items.filter { isUnreadIssue($0, liveSourceIDs: liveSourceIDs) }.count
    }

    // MARK: - Feed Discovery From a Site URL

    /// Tries the page's advertised `<link rel="alternate">` feeds first, then
    /// well-known feed paths on the site root. Subscribes to the first URL that
    /// actually parses as a feed.
    private static func addByDiscoveringFeed(
        fromPage data: Data,
        pageURL: URL,
        in context: ModelContext
    ) async -> Result<FeedSource, AddFeedError> {
        var candidates: [String] = []

        if let html = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) {
            candidates += advertisedFeedURLs(in: html, baseURL: pageURL)
        }

        if let scheme = pageURL.scheme, let host = pageURL.host {
            let root = "\(scheme)://\(host)"
            for path in ["/feed", "/feed.xml", "/rss", "/rss.xml", "/atom.xml", "/index.xml"] {
                candidates.append(root + path)
            }
        }

        var seen = Set<String>()
        for candidate in candidates where seen.insert(candidate).inserted {
            guard let url = feedAddress(candidate) else { continue }

            var request = URLRequest(url: url)
            request.setValue("Grove/1.0", forHTTPHeaderField: "User-Agent")
            request.timeoutInterval = 10

            guard let (feedData, response) = try? await URLSession.shared.data(for: request),
                  let httpResponse = response as? HTTPURLResponse,
                  (200..<300).contains(httpResponse.statusCode),
                  !FeedParserService.parse(data: feedData).isEmpty else {
                continue
            }

            let source = subscribe(
                feedURL: url.absoluteString,
                domain: domainFrom(pageURL.absoluteString),
                title: FeedParserService.feedTitle(in: feedData),
                in: context
            )
            return .success(source)
        }

        return .failure(.notAFeed)
    }

    /// RSS/Atom `<link>` hrefs advertised in a page's HTML, resolved against
    /// the page URL, in document order.
    nonisolated static func advertisedFeedURLs(in html: String, baseURL: URL) -> [String] {
        let pattern = #"<link[^>]*type\s*=\s*["'](?:application/rss\+xml|application/atom\+xml)["'][^>]*>"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else {
            return []
        }

        let range = NSRange(html.startIndex..., in: html)
        return regex.matches(in: html, range: range).compactMap { match in
            guard let matchRange = Range(match.range, in: html) else { return nil }
            let tag = String(html[matchRange])

            let hrefPattern = #"href\s*=\s*["']([^"']+)["']"#
            guard let hrefRegex = try? NSRegularExpression(pattern: hrefPattern, options: .caseInsensitive),
                  let hrefMatch = hrefRegex.firstMatch(in: tag, range: NSRange(tag.startIndex..., in: tag)),
                  let hrefRange = Range(hrefMatch.range(at: 1), in: tag) else {
                return nil
            }

            let href = FeedParserService.decodeEntities(String(tag[hrefRange]))
            return URL(string: href, relativeTo: baseURL)?.absoluteString
        }
    }
}
