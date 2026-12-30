import SwiftUI
import Foundation

enum RouteIntent: Equatable {
    case item(UUID)
    case board(UUID)
    case chat(UUID)
    case capture(CaptureLink)
    case search(query: String?)
}

/// Parses grove:// deep links and provides navigation state for iOS views.
/// The Mac window uses only the parsing (`ContentViewNotificationHandlers`).
///
/// Supported schemes:
///   - grove://item/{uuid}       → navigate to item reader
///   - grove://board/{uuid}      → navigate to board in Library
///   - grove://chat/{uuid}       → navigate to conversation in Chat
///   - grove://capture?url={enc}&text={enc} → open the capture card, filled in
///     with the page and a passage selected on it. Both are optional, and
///     nothing is saved until the person confirms. See `CaptureLink`.
///   - grove://search?q={query}  → open search with query
@Observable
final class DeepLinkRouter {

    // MARK: - Navigation state

    /// The tab to select after routing.
    var selectedTab: TabRootView.Tab?

    /// Monotonic value to drive onChange observers whenever a new route arrives.
    var routeVersion: Int = 0

    /// Consumable deep-link intent, cleared after `consumeRouteIntent()`.
    private(set) var routeIntent: RouteIntent?

    /// UUID of an item to navigate to after selecting its tab.
    var pendingItemID: UUID?

    /// UUID of a board to navigate to.
    var pendingBoardID: UUID?

    /// UUID of a conversation to navigate to.
    var pendingConversationID: UUID?

    /// Page and passage to fill in on the capture card.
    var pendingCapture: CaptureLink?

    /// Query to pre-fill in search.
    var pendingSearchQuery: String?

    // MARK: - Routing

    /// Parse a grove:// URL and update navigation state accordingly.
    /// Returns true if the URL was handled.
    @discardableResult
    func handle(_ url: URL) -> Bool {
        guard url.scheme?.lowercased() == "grove" else { return false }
        let host = url.host(percentEncoded: false)?.lowercased() ?? ""
        let pathComponents = url.pathComponents.filter { $0 != "/" }

        switch host {
        case "item":
            guard let uuidString = pathComponents.first,
                  let uuid = UUID(uuidString: uuidString) else { return false }
            pendingItemID = uuid
            selectedTab = .home
            routeIntent = .item(uuid)
            routeVersion += 1
            return true

        case "board":
            guard let uuidString = pathComponents.first,
                  let uuid = UUID(uuidString: uuidString) else { return false }
            pendingBoardID = uuid
            selectedTab = .library
            routeIntent = .board(uuid)
            routeVersion += 1
            return true

        case "chat":
            guard let uuidString = pathComponents.first,
                  let uuid = UUID(uuidString: uuidString) else { return false }
            pendingConversationID = uuid
            selectedTab = .chat
            routeIntent = .chat(uuid)
            routeVersion += 1
            return true

        case "capture":
            let link = CaptureLink(link: url)
            pendingCapture = link
            selectedTab = .home
            routeIntent = .capture(link)
            routeVersion += 1
            return true

        case "search":
            let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
            pendingSearchQuery = Self.searchQuery(components?.queryItems?.first { $0.name == "q" }?.value)
            selectedTab = .library
            routeIntent = .search(query: pendingSearchQuery)
            routeVersion += 1
            return true

        default:
            return false
        }
    }

    /// One short line. Any web page can open such a link, and a search runs
    /// over the whole library.
    private static func searchQuery(_ raw: String?) -> String? {
        CaptureLink.cleanedPassage(raw).map {
            String($0.replacingOccurrences(of: "\n", with: " ").prefix(200))
        }
    }

    /// Returns and clears the pending route in a single operation.
    func consumeRouteIntent() -> RouteIntent? {
        defer {
            routeIntent = nil
            clearPendingItem()
            clearPendingBoard()
            clearPendingConversation()
            clearPendingCapture()
            clearPendingSearch()
        }
        return routeIntent
    }

    /// Clear pending navigation after it has been consumed by a view.
    func clearPendingItem() { pendingItemID = nil }
    func clearPendingBoard() { pendingBoardID = nil }
    func clearPendingConversation() { pendingConversationID = nil }
    func clearPendingCapture() { pendingCapture = nil }
    func clearPendingSearch() { pendingSearchQuery = nil }
}
