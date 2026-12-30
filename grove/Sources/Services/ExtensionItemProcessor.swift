import SwiftData
import Foundation

/// Processes items saved by the Share Extension when the main app opens.
///
/// The Share Extension writes Items directly to the shared ModelContainer
/// but defers heavy processing (metadata fetch, auto-tagging) to the main
/// app to stay within the extension's 120 MB memory limit. This processor
/// runs on launch and whenever the app comes back to the front, because a
/// share from Safari usually finds it still running in the background.
@MainActor
enum ExtensionItemProcessor {

    /// Finds items marked with `pendingFromExtension` and runs the deferred
    /// processing pipeline: metadata fetch (for URLs) and auto-tagging.
    ///
    /// Safe to call at any time — returns immediately if no pending items.
    static func processIfNeeded(
        context: ModelContext,
        metadataFetcher: URLMetadataFetcherProtocol = URLMetadataFetcher.shared,
        imageDownloader: ImageDownloadServiceProtocol = ImageDownloadService.shared,
        autoTagService: AutoTagServiceProtocol = AutoTagService()
    ) {
        let descriptor = FetchDescriptor<Item>()
        guard let items = try? context.fetch(descriptor) else { return }

        let pending = items.filter { $0.isPendingFromExtension }
        guard !pending.isEmpty else { return }

        let enricher = ItemMetadataEnricher(
            metadataFetcher: metadataFetcher,
            imageDownloader: imageDownloader
        )

        var dropped: Set<UUID> = []

        for item in pending {
            // Clear the extension flag immediately to avoid reprocessing
            item.isPendingFromExtension = false

            // Dedupe: the Share Extension can't run the main app's URL dedupe, so
            // reconcile here — if this URL already exists as a reachable item,
            // drop the duplicate the extension created. What the person wrote,
            // marked and filed goes to the item that stays.
            if let urlString = item.sourceURL,
               let existing = existingItem(for: urlString, excluding: dropped.union([item.id]), in: items) {
                moveUserWork(from: item, to: existing, context: context)
                dropped.insert(item.id)
                context.delete(item)
                continue
            }

            // The extension saves every URL as a plain `.article` with no routing
            // metadata. Classify it here, before enrichment, so the drain produces
            // exactly what in-app capture would have.
            if let urlString = item.sourceURL, isWebURL(urlString) {
                CaptureService.applyURLClassification(item: item, urlString: urlString)
            }

            let itemID = item.id
            let sourceURL = item.sourceURL
            let needsMetadata = item.isFetchingMetadata

            Task {
                // Step 1: Enrich URL items through the same router in-app capture
                // uses — arXiv, video oEmbed, PDF, or the generic scrape.
                if needsMetadata, let urlString = sourceURL {
                    _ = await enricher.enrichURLItem(
                        itemID: itemID,
                        urlString: urlString,
                        context: context
                    )
                }

                // Step 2: Auto-tag with LLM (runs after metadata so LLM has full context)
                await autoTag(itemID: itemID, context: context, autoTagService: autoTagService)
            }
        }

        try? context.save()
    }

    /// The reachable (non-pending, non-dismissed/archived) item that already
    /// has the same normalized source URL.
    private static func existingItem(for urlString: String, excluding ids: Set<UUID>, in items: [Item]) -> Item? {
        let normalized = CaptureService.normalizedURLString(urlString)
        return items.first { other in
            guard !ids.contains(other.id),
                  !other.isPendingFromExtension,
                  !other.isSuggestionDismissed,
                  other.status != .dismissed, other.status != .archived,
                  let source = other.sourceURL else { return false }
            return CaptureService.normalizedURLString(source) == normalized
        }
    }

    /// Passages, notes and boards from a duplicate. The blocks are copied, not
    /// moved: deleting the duplicate deletes every block still tied to it.
    private static func moveUserWork(from duplicate: Item, to existing: Item, context: ModelContext) {
        let blocks = duplicate.reflections.sorted { $0.position < $1.position }
        let newBoards = duplicate.boards.filter { board in
            !existing.boards.contains { $0.id == board.id }
        }
        // Choosing a board sorts the item, as it does in the app: boards show
        // only sorted items.
        if !duplicate.boards.isEmpty { existing.status = .active }

        // An issue in Following is not in the library until it is kept, and
        // this share asked for that. Without a board it waits in the inbox.
        let wasFeedSuggestion = existing.isFeedSuggestion
        defer {
            if wasFeedSuggestion, duplicate.boards.isEmpty { existing.status = .inbox }
        }
        guard !blocks.isEmpty || !newBoards.isEmpty || wasFeedSuggestion else { return }

        for block in blocks {
            let copy = ReadingCapture.addBlock(
                highlight: block.highlight,
                words: block.content,
                to: existing,
                in: context
            )
            copy?.createdAt = block.createdAt
        }
        existing.boards.append(contentsOf: newBoards)
        ReadingCapture.promoteAfterWriting(existing, in: context)
    }

    /// Only http(s) URLs get classified — a local-file or custom-scheme source
    /// isn't a web page and has no type to derive.
    private static func isWebURL(_ urlString: String) -> Bool {
        guard let scheme = URL(string: urlString)?.scheme?.lowercased() else { return false }
        return scheme == "http" || scheme == "https"
    }

    // MARK: - Auto-Tagging

    /// Runs LLM auto-tagging on the item if AI is configured.
    private static func autoTag(itemID: UUID, context: ModelContext, autoTagService: AutoTagServiceProtocol) async {
        guard LLMServiceConfig.isConfigured else { return }

        let descriptor = FetchDescriptor<Item>(predicate: #Predicate { $0.id == itemID })
        guard let item = try? context.fetch(descriptor).first else { return }

        await autoTagService.tagItem(item, in: context)
    }
}
