import Foundation

/// What another app handed to the share sheet, sorted into a page, a title and
/// a passage.
///
/// Apps do not say which text is which: with a link, one sends the words the
/// person selected and the next sends the page's title. Neither is dropped.
/// The share form shows the text and lets the person decide.
struct SharedContent: Equatable, Sendable {
    /// The http(s) address, when there is one.
    let pageURL: String?
    /// A title for the page, when the sharing app gave one.
    let title: String?
    /// Text that came with the page. Without a page, all of the shared text.
    let text: String?
    /// Whether `text` looks like a selection rather than a title.
    let textIsLikelyPassage: Bool

    init(url: String?, text: String?, contentText: String?) {
        // Some apps share a link as plain text.
        let page = CaptureLink.webAddress(url) ?? Self.loneAddress(text)
        let attached = Self.words(text, without: page)
        let described = Self.words(contentText, without: page)

        guard let page else {
            pageURL = nil
            title = nil
            // Another scheme is kept as text, but not a file's path: it means
            // nothing outside the app that shared it.
            let address = url.flatMap { $0.lowercased().hasPrefix("file:") ? nil : $0 }
            self.text = attached ?? described ?? Self.words(address, without: nil)
            textIsLikelyPassage = false
            return
        }

        pageURL = page
        if let attached, attached != described {
            self.text = attached
            title = described
            textIsLikelyPassage = described != nil || Self.isLongerThanATitle(attached) || Self.endsASentence(attached)
        } else if let described, Self.isLongerThanATitle(described) {
            self.text = described
            title = nil
            textIsLikelyPassage = true
        } else {
            self.text = nil
            title = described
            textIsLikelyPassage = false
        }
    }

    /// The text without the page's own address, which some apps add at the end.
    private static func words(_ raw: String?, without page: String?) -> String? {
        guard var text = raw?.trimmingCharacters(in: .whitespacesAndNewlines) else { return nil }
        if let page, text.hasSuffix(page) {
            text = String(text.dropLast(page.count)).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return text.isEmpty ? nil : text
    }

    private static func loneAddress(_ text: String?) -> String? {
        guard let trimmed = text?.trimmingCharacters(in: .whitespacesAndNewlines),
              !trimmed.contains(where: \.isWhitespace) else { return nil }
        return CaptureLink.webAddress(trimmed)
    }

    private static func isLongerThanATitle(_ text: String) -> Bool {
        text.count > 160 || text.contains("\n")
    }

    private static func endsASentence(_ text: String) -> Bool {
        text.hasSuffix(".") || text.hasSuffix("。")
    }
}
