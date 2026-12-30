import Foundation

/// What a `grove://capture` link asks to keep: a page, a passage selected on
/// it, or both.
///
/// Any web page can open such a link, so nothing in it is trusted. An address
/// that is not http or https is dropped, a passage is cut to a fixed length,
/// and the link only fills in the capture card. Saving is left to the person.
struct CaptureLink: Hashable, Identifiable, Sendable {
    /// Longer addresses are dropped whole: a cut address is a different page.
    static let maxURLLength = 8_192
    /// Counted in Unicode scalars, as the browser bookmark counts them.
    static let maxPassageLength = 5_000

    let pageURL: String?
    let text: String?

    var id: Self { self }

    init(url: String? = nil, text: String? = nil) {
        pageURL = Self.webAddress(url)
        self.text = Self.cleanedPassage(text)
    }

    /// Reads the `url` and `text` parameters.
    init(link: URL) {
        let items = URLComponents(url: link, resolvingAgainstBaseURL: false)?.queryItems ?? []
        self.init(
            url: items.first { $0.name == "url" }?.value,
            text: items.first { $0.name == "text" }?.value
        )
    }

    /// The passage and its page, when the link has both.
    var passage: (text: String, page: URL)? {
        guard let text, let pageURL, let page = URL(string: pageURL) else { return nil }
        return (text, page)
    }

    /// What the plain capture field starts with when there is no passage with
    /// a page to show: the address, or text that came without one.
    var prefill: String? { pageURL ?? text }

    // MARK: - Cleaning

    static func webAddress(_ raw: String?) -> String? {
        guard let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines),
              trimmed.utf8.count <= maxURLLength,
              let url = URL(string: trimmed),
              let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https",
              let host = url.host, !host.isEmpty else { return nil }
        // A space in an address is written %20, or capture would read what
        // follows it as words. See `CaptureService.isWebLink`.
        return trimmed.contains(where: \.isWhitespace) ? url.absoluteString : trimmed
    }

    /// Plain text with ordinary line breaks and no control characters, cut to
    /// `maxPassageLength`. Nil when nothing is left.
    static func cleanedPassage(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let unified = raw
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        var kept = String.UnicodeScalarView()
        for scalar in unified.unicodeScalars
        where scalar == "\n" || scalar == "\t" || scalar.properties.generalCategory != .control {
            kept.append(scalar)
        }
        let trimmed = String(kept).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        return String(String.UnicodeScalarView(trimmed.unicodeScalars.prefix(maxPassageLength)))
    }

    static func isCut(_ passage: String) -> Bool {
        passage.unicodeScalars.count >= maxPassageLength
    }

    /// The site and path, to show where a passage comes from. The site is the
    /// one the address really leads to, whatever comes before an `@` in it.
    static func displayAddress(_ page: URL) -> String {
        let host = page.host ?? ""
        let site = host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
        return page.path == "/" ? site : site + page.path
    }
}
