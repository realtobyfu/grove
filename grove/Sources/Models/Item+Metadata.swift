import Foundation

/// The strings stored in `Item.metadata`. These are persisted and synced, so a
/// value here must never change: existing items are keyed by these exact bytes.
private enum Key {
    // AI provenance
    static let overview = "overview"
    static let hasLLMOverview = "hasLLMOverview"
    static let originalDescription = "originalDescription"
    static let overviewEditKept = "overviewEditKept"
    static let overviewGenerated = "overviewGenerated"
    static let overviewFromLegacyContent = "overviewFromLegacyContent"
    static let chatTextIDs = "chatTextIDs"
    static let summaryGeneratedByAI = "summaryGeneratedByAI"
    static let summaryReviewPending = "summaryReviewPending"
    static let overviewReviewPending = "overviewReviewPending"

    // Reading
    static let summary = "summary"
    static let readingProgress = "readingProgress"
    static let readTimeMinutes = "readTimeMinutes"
    static let lastReadAt = "lastReadAt"
    static let deskedAt = "deskedAt"
    static let offDeskAt = "offDeskAt"
    static let finishedAt = "finishedAt"
    static let sentenceBlockID = "sentenceBlockID"

    // Boards
    static let boardThinkingFor = "boardThinkingFor"

    // Feed
    static let feedSourceID = "feedSourceID"
    static let publishedAt = "publishedAt"
    static let isSuggested = "isSuggested"
    static let feedRead = "feedRead"

    // Video
    static let videoSource = "videoSource"
    static let videoID = "videoID"
    static let videoDuration = "videoDuration"
    static let videoLocalFile = "videoLocalFile"
    static let originalPath = "originalPath"

    // PDF / arXiv
    static let format = "format"
    static let pdfCached = "pdfCached"
    static let arxivID = "arxivID"
    static let authors = "authors"

    // Capture state
    static let fetchingMetadata = "fetchingMetadata"
    static let pendingFromExtension = "pendingFromExtension"
    static let thumbnailURL = "thumbnailURL"

    // Suggestions
    static let suggestionDismissed = "suggestionDismissed"
    // "excludeFromDiscussionSuggestions" was used by conversation starters,
    // now removed. Old items may still carry it; do not reuse the name.
    static let suggestedBoard = "suggestedBoard"
    static let pendingBoardSuggestion = "pendingBoardSuggestion"
    static let suggestedBoardMode = "suggestedBoardMode"
    static let suggestedBoardID = "suggestedBoardID"
    static let suggestedBoardConfidence = "suggestedBoardConfidence"
    static let suggestedBoardReason = "suggestedBoardReason"
    static let suggestedBoardAlternatives = "suggestedBoardAlternatives"
}

// Typed access to `Item.metadata`. These are computed over the stored dictionary
// (no schema involvement), and each one keeps the exact stored format so old and
// synced items read back unchanged.
extension Item {
    /// A stored flag: the string "true" when set, the key absent when not.
    /// Anything else reads as false.
    private func flag(_ key: String) -> Bool {
        metadata[key] == "true"
    }

    private func setFlag(_ key: String, _ isOn: Bool) {
        metadata[key] = isOn ? "true" : nil
    }

    /// A stored date: ISO 8601 to the second, the key absent when nil.
    private func date(_ key: String) -> Date? {
        metadata[key].flatMap { try? Date.ISO8601FormatStyle().parse($0) }
    }

    private func setDate(_ key: String, _ date: Date?) {
        metadata[key] = date.map { $0.formatted(.iso8601) }
    }

    // MARK: - AI provenance

    /// The AI overview of this item. It sits beside `content` and never
    /// replaces it; regenerating replaces only the previous overview.
    var overview: String? {
        get { metadata[Key.overview] }
        set { metadata[Key.overview] = newValue }
    }

    /// True while `content` itself holds AI text: an item overviewed before
    /// `overview` existed that `migrateLegacyOverviewIfNeeded` left in place.
    /// Nothing sets this any more.
    var hasLLMOverview: Bool {
        get { flag(Key.hasLLMOverview) }
        set { setFlag(Key.hasLLMOverview, newValue) }
    }

    /// The text a pre-`overview` AI overview replaced. Survives migration only
    /// on an item whose edited `content` had to stay where it was.
    var originalDescription: String? {
        get { metadata[Key.originalDescription] }
        set { metadata[Key.originalDescription] = newValue }
    }

    /// Migration looked at this item and left its edited `content` alone. The
    /// decision is final, so later edits can't re-open it.
    private var isOverviewEditKept: Bool {
        get { flag(Key.overviewEditKept) }
        set { setFlag(Key.overviewEditKept, newValue) }
    }

    /// `overview` holds text an AI wrote through `recordOverview`. Absent on
    /// overviews written before this marker existed, which therefore count as
    /// possibly user-written.
    private(set) var isOverviewGenerated: Bool {
        get { flag(Key.overviewGenerated) }
        set { setFlag(Key.overviewGenerated, newValue) }
    }

    /// `overview` holds text migration moved out of a legacy `content`. A
    /// plain-prose edit there can't be told apart from the AI original, so
    /// this text is treated as the user's.
    private(set) var isOverviewFromLegacyContent: Bool {
        get { flag(Key.overviewFromLegacyContent) }
        set { setFlag(Key.overviewFromLegacyContent, newValue) }
    }

    /// Text saved here from a chat, which AI wrote: the ids of the reflections
    /// that hold it, and the item's own id when it is the note itself. Kept
    /// here because a reflection forgets its chat when the chat is deleted.
    var chatTextIDs: Set<UUID> {
        get { Set((metadata[Key.chatTextIDs] ?? "").split(separator: ",").compactMap { UUID(uuidString: String($0)) }) }
        set {
            metadata[Key.chatTextIDs] = newValue.isEmpty ? nil : newValue.map(\.uuidString).sorted().joined(separator: ",")
        }
    }

    var isSummaryGeneratedByAI: Bool {
        get { flag(Key.summaryGeneratedByAI) }
        set { setFlag(Key.summaryGeneratedByAI, newValue) }
    }

    var isSummaryReviewPending: Bool {
        get { flag(Key.summaryReviewPending) }
        set { setFlag(Key.summaryReviewPending, newValue) }
    }

    var isOverviewReviewPending: Bool {
        get { flag(Key.overviewReviewPending) }
        set { setFlag(Key.overviewReviewPending, newValue) }
    }

    // MARK: - Reading

    /// `content` and `overview` together, for anything that searches or reasons
    /// over an item. Empty when the item has neither.
    var retrievalText: String {
        [content, overview]
            .compactMap { $0 }
            .filter { !$0.isEmpty }
            .joined(separator: "\n\n")
    }

    /// What a card shows when there is no summary: `content`, or the overview
    /// for an item that has nothing else.
    var previewText: String? {
        [content, overview].compactMap { $0 }.first { !$0.isEmpty }
    }

    /// The piece's own text, or nothing where AI text still stands in its place.
    var ownText: String? {
        guard !hasLLMOverview, let content, !content.isEmpty else { return nil }
        return content
    }

    /// One-line preview text. Callers trim to their own length before writing.
    var summary: String? {
        get { metadata[Key.summary] }
        set { metadata[Key.summary] = newValue }
    }

    /// Reading position from 0 to 1, stored to three decimals; 0 when unset.
    /// Callers clamp before writing.
    var readingProgress: Double {
        get { Double(metadata[Key.readingProgress] ?? "") ?? 0 }
        set { metadata[Key.readingProgress] = String(format: "%.3f", newValue) }
    }

    var readTimeMinutes: Int? {
        get { metadata[Key.readTimeMinutes].flatMap { Int($0) } }
        set { metadata[Key.readTimeMinutes] = newValue.map { String($0) } }
    }

    /// When the reading position last moved. Nil on items read before this
    /// was recorded; `updatedAt` does not change on reading.
    var lastReadAt: Date? {
        get { date(Key.lastReadAt) }
        set { setDate(Key.lastReadAt, newValue) }
    }

    /// When this was put on the desk or last opened from it; nil when it is
    /// not there. See `ReadingDesk`.
    var deskedAt: Date? {
        get { date(Key.deskedAt) }
        set { setDate(Key.deskedAt, newValue) }
    }

    /// When the user took this off the desk, so that a part-read piece is not
    /// offered again straight away. Cleared when it is put back on.
    var offDeskAt: Date? {
        get { date(Key.offDeskAt) }
        set { setDate(Key.offDeskAt, newValue) }
    }

    /// When the user finished reading this. Independent of `status`: a
    /// finished piece stays in its boards.
    var finishedAt: Date? {
        get { date(Key.finishedAt) }
        set { setDate(Key.finishedAt, newValue) }
    }

    /// The reflection holding the sentence written on finishing.
    var sentenceBlockID: UUID? {
        get { metadata[Key.sentenceBlockID].flatMap(UUID.init(uuidString:)) }
        set { metadata[Key.sentenceBlockID] = newValue?.uuidString }
    }

    // MARK: - Boards

    /// Set on the one note that keeps the user's positions on a board: the
    /// board's id. See `BoardThinking`.
    var boardThinkingFor: UUID? {
        get { metadata[Key.boardThinkingFor].flatMap(UUID.init(uuidString:)) }
        set { metadata[Key.boardThinkingFor] = newValue?.uuidString }
    }

    // MARK: - Feed / Newsletter

    /// The originating `FeedSource.id` as its `uuidString`.
    var feedSourceID: String? {
        get { metadata[Key.feedSourceID] }
        set { metadata[Key.feedSourceID] = newValue }
    }

    /// Stored as ISO 8601 in UTC. Reads use the format style because the
    /// Following screen parses this for every issue on each render, and a
    /// formatter can't be shared across isolation domains.
    var publishedAt: Date? {
        get { metadata[Key.publishedAt].flatMap { try? Date.ISO8601FormatStyle().parse($0) } }
        set { metadata[Key.publishedAt] = newValue.map { ISO8601DateFormatter().string(from: $0) } }
    }

    /// True for any item that originated from a subscribed feed, regardless
    /// of whether it was later kept into the library.
    var isNewsletterIssue: Bool {
        feedSourceID != nil
    }

    /// True for feed-pipeline items the user has not explicitly kept.
    /// These stay out of inbox triage counts and lists.
    var isFeedSuggestion: Bool {
        get { flag(Key.isSuggested) }
        set { setFlag(Key.isSuggested, newValue) }
    }

    /// Read state for newsletter issues. Opening an issue marks it read.
    var isFeedIssueRead: Bool {
        get { flag(Key.feedRead) }
        set { setFlag(Key.feedRead, newValue) }
    }

    // MARK: - Video

    var videoSource: String? {
        get { metadata[Key.videoSource] }
        set { metadata[Key.videoSource] = newValue }
    }

    var videoID: String? {
        get { metadata[Key.videoID] }
        set { metadata[Key.videoID] = newValue }
    }

    /// Runtime in seconds. Written to one decimal; reads accept any number, so
    /// a whole-number value parses too.
    var videoDurationSeconds: Double? {
        get { metadata[Key.videoDuration].flatMap { Double($0) } }
        set { metadata[Key.videoDuration] = newValue.map { String(format: "%.1f", $0) } }
    }

    /// Runtime of a video item as `m:ss` (or `h:mm:ss`), when its length is
    /// known. Written in seconds — fractional for local files, whole numbers
    /// from a host's oEmbed data — so both forms are parsed as a Double.
    var videoDurationLabel: String? {
        guard type == .video,
              let seconds = videoDurationSeconds,
              seconds.isFinite, seconds >= 1 else { return nil }
        return seconds.formattedTimestamp
    }

    /// True for videos imported from disk by older versions. Nothing creates
    /// these any more, but those items still read this and `originalPath`.
    var isVideoLocalFile: Bool {
        get { flag(Key.videoLocalFile) }
        set { setFlag(Key.videoLocalFile, newValue) }
    }

    var originalPath: String? {
        get { metadata[Key.originalPath] }
        set { metadata[Key.originalPath] = newValue }
    }

    // MARK: - PDF / arXiv

    /// Whether capture or enrichment recorded this item's format as PDF.
    /// `isPDFDocument` is the wider question and also checks the URL.
    var isPDFFormat: Bool {
        get { metadata[Key.format] == "pdf" }
        set { metadata[Key.format] = newValue ? "pdf" : nil }
    }

    /// True when what this item points at is a PDF rather than a web page.
    ///
    /// The capture path and the metadata enricher both record the format
    /// explicitly; the URL check is the fallback for items saved before they
    /// did, so a legacy `.pdf` link still opens in the document reader.
    var isPDFDocument: Bool {
        if isPDFFormat { return true }
        guard let url = resolvedSourceURL(from: sourceURL) else { return false }
        return url.pathExtension.lowercased() == "pdf"
    }

    var isPDFCached: Bool {
        get { flag(Key.pdfCached) }
        set { setFlag(Key.pdfCached, newValue) }
    }

    var arxivID: String? {
        get { metadata[Key.arxivID] }
        set { metadata[Key.arxivID] = newValue }
    }

    /// Display-ready author line, comma-separated when there are several.
    var authors: String? {
        get { metadata[Key.authors] }
        set { metadata[Key.authors] = newValue }
    }

    // MARK: - Capture state

    /// True while enrichment is in flight; drives the loading state.
    var isFetchingMetadata: Bool {
        get { flag(Key.fetchingMetadata) }
        set { setFlag(Key.fetchingMetadata, newValue) }
    }

    /// Whether to show a loading state. A fetch gives up well within two
    /// minutes. If the app was closed during one, the flag stays set, and
    /// without this the piece would seem to load for ever.
    func isAwaitingMetadata(at now: Date = .now) -> Bool {
        isFetchingMetadata && now.timeIntervalSince(createdAt) < 120
    }

    /// True for items the Share Extension saved that the app has not drained.
    var isPendingFromExtension: Bool {
        get { flag(Key.pendingFromExtension) }
        set { setFlag(Key.pendingFromExtension, newValue) }
    }

    var thumbnailURL: String? {
        get { metadata[Key.thumbnailURL] }
        set { metadata[Key.thumbnailURL] = newValue }
    }

    // MARK: - Suggestions

    var isSuggestionDismissed: Bool {
        get { flag(Key.suggestionDismissed) }
        set { setFlag(Key.suggestionDismissed, newValue) }
    }

    /// The last suggested board name. Outlives `pendingBoardSuggestion`, which
    /// is cleared once the suggestion is resolved.
    var suggestedBoard: String? {
        get { metadata[Key.suggestedBoard] }
        set { metadata[Key.suggestedBoard] = newValue }
    }

    var pendingBoardSuggestion: String? {
        get { metadata[Key.pendingBoardSuggestion] }
        set { metadata[Key.pendingBoardSuggestion] = newValue }
    }

    var suggestedBoardMode: BoardSuggestionMode? {
        get { metadata[Key.suggestedBoardMode].flatMap { BoardSuggestionMode(rawValue: $0) } }
        set { metadata[Key.suggestedBoardMode] = newValue?.rawValue }
    }

    var suggestedBoardID: UUID? {
        get { metadata[Key.suggestedBoardID].flatMap { UUID(uuidString: $0) } }
        set { metadata[Key.suggestedBoardID] = newValue?.uuidString }
    }

    var suggestedBoardConfidence: Double? {
        // Older builds wrote this in the user's locale, so a stored value may use a decimal comma.
        get {
            metadata[Key.suggestedBoardConfidence].flatMap {
                Double($0.replacingOccurrences(of: ",", with: "."))
            }
        }
        set {
            metadata[Key.suggestedBoardConfidence] = newValue.map { String(format: "%.2f", $0) }
        }
    }

    var suggestedBoardReason: String? {
        get { metadata[Key.suggestedBoardReason] }
        set { metadata[Key.suggestedBoardReason] = newValue }
    }

    /// Stored comma-separated. An empty list removes the key.
    var suggestedBoardAlternativeIDs: [UUID] {
        get { BoardSuggestionMetadata.parseAlternativeIDs(metadata[Key.suggestedBoardAlternatives]) }
        set {
            metadata[Key.suggestedBoardAlternatives] = newValue.isEmpty
                ? nil
                : newValue.map(\.uuidString).joined(separator: ",")
        }
    }
}

// MARK: - Overview storage

extension Item {
    /// Stores a freshly generated overview. `content` is not touched, though an
    /// old-shape item is first brought up to date so its text isn't stranded.
    /// Callers that regenerate check `canReplaceOverview` first.
    func recordOverview(_ text: String) {
        migrateLegacyOverviewIfNeeded()
        overview = text
        isOverviewGenerated = true
        isOverviewFromLegacyContent = false
    }

    /// Whether a regenerated overview may take the place of the current one:
    /// true when there is none, or when the current one is marked as written
    /// by `recordOverview` and did not come out of a legacy `content`. An
    /// overview without the marker may hold the user's words, so it stays.
    var canReplaceOverview: Bool {
        guard !Self.trimmed(overview).isEmpty else { return true }
        return isOverviewGenerated && !isOverviewFromLegacyContent
    }

    /// Overviews used to replace `content`, with the replaced text kept in
    /// `originalDescription`. This moves such an item to the current shape:
    /// the overview into `overview`, the original back into `content`.
    ///
    /// Also repairs an already-migrated item that an older build on another
    /// device re-overviewed in the old shape (`overview` set, yet `content` is
    /// AI text again with the original in `originalDescription`). The old-shape
    /// text replaces `overview` only when `canReplaceOverview`; otherwise the
    /// existing overview stays and the regenerable AI text is dropped.
    ///
    /// Idempotent, and leaves `updatedAt` alone because nothing the user did
    /// changed. Returns true when it changed the item, so a caller knows to save.
    ///
    /// An item with no `originalDescription` had nothing replaced, so it stays
    /// as it is, with `hasLLMOverview` still labelling `content` as AI text.
    @discardableResult
    func migrateLegacyOverviewIfNeeded() -> Bool {
        guard hasLLMOverview, !isOverviewEditKept,
              let original = originalDescription, !original.isEmpty else { return false }

        if Self.trimmed(content) == Self.trimmed(original) {
            hasLLMOverview = false
            originalDescription = nil
            return true
        }
        guard !legacyOverviewShowsEdits else {
            isOverviewEditKept = true
            return true
        }
        if canReplaceOverview {
            overview = content
            isOverviewGenerated = false
            isOverviewFromLegacyContent = true
        }
        content = original
        hasLLMOverview = false
        originalDescription = nil
        return true
    }

    /// Whether `content` carries evidence that someone edited the overview.
    ///
    /// The generated text was never stored, so an edit can only be inferred.
    /// An emptied `content`, a wiki link, or the headings, lists and quotes the
    /// overview prompt forbids all count; a plain-prose edit is
    /// indistinguishable from the original overview and migrates as one.
    private var legacyOverviewShowsEdits: Bool {
        let text = Self.trimmed(content)
        if text.isEmpty || text.contains("[[") { return true }
        return text.split(whereSeparator: \.isNewline).contains { line in
            let start = line.drop { $0.isWhitespace }
            return ["#", "- ", "* ", "+ ", "> "].contains { start.hasPrefix($0) }
                || start.prefixMatch(of: #/\d+[.)] /#) != nil
        }
    }

    private static func trimmed(_ text: String?) -> String {
        (text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
