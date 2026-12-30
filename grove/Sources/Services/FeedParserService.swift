import Foundation

struct FeedArticle {
    let title: String
    let url: String
    let description: String?
    let publishedAt: Date?
    let author: String?
    let imageURL: String?
}

final class FeedParserService: NSObject, XMLParserDelegate {

    static func parse(data: Data) -> [FeedArticle] {
        let parser = FeedParserService()
        return parser.parseData(data)
    }

    /// The feed's own name. Nil for a page that is not a feed.
    static func feedTitle(in data: Data) -> String? {
        let parser = FeedParserService()
        _ = parser.parseData(data)
        return parser.feedTitle.isEmpty ? nil : parser.feedTitle
    }

    // MARK: - State

    private var articles: [FeedArticle] = []
    private var feedTitle = ""
    /// Elements that are open, outermost first.
    private var openElements: [String] = []
    private var currentElement = ""
    private var currentText = ""

    // Current article fields
    private var articleTitle = ""
    private var articleURL = ""
    private var articleDescription = ""
    private var articlePubDate = ""
    private var articleAuthor = ""
    private var articleImageURL = ""

    // Feed type detection
    private var isInItem = false   // RSS <item> or Atom <entry>
    private var isAtomFeed = false

    // MARK: - Parsing

    private func parseData(_ data: Data) -> [FeedArticle] {
        let xmlParser = XMLParser(data: data)
        xmlParser.delegate = self
        xmlParser.shouldProcessNamespaces = false
        xmlParser.shouldReportNamespacePrefixes = false
        xmlParser.parse()
        return articles
    }

    // MARK: - XMLParserDelegate

    func parser(
        _ parser: XMLParser,
        didStartElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?,
        attributes attributeDict: [String: String] = [:]
    ) {
        currentElement = elementName.lowercased()
        currentText = ""
        let isInsidePiece = Self.isPiece(openElements.last)
        openElements.append(currentElement)

        switch currentElement {
        case "item":
            isInItem = true
            resetArticleFields()
        case "entry":
            isInItem = true
            isAtomFeed = true
            resetArticleFields()
        case "link":
            if isInItem && isAtomFeed && isInsidePiece {
                // Atom <link href="..." />
                if let href = attributeDict["href"] {
                    let rel = attributeDict["rel"] ?? "alternate"
                    if rel == "alternate" || articleURL.isEmpty {
                        articleURL = href
                    }
                }
            }
        case "enclosure", "media:content":
            // A podcast's sound file or a video is not a picture.
            if isInItem, let url = attributeDict["url"], !Self.isOtherMedia(attributeDict) {
                let type = attributeDict["type"] ?? ""
                if type.hasPrefix("image/") || articleImageURL.isEmpty {
                    articleImageURL = url
                }
            }
        case "media:thumbnail":
            if isInItem, let url = attributeDict["url"], articleImageURL.isEmpty {
                articleImageURL = url
            }
        default:
            break
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        currentText += string
    }

    func parser(_ parser: XMLParser, foundCDATA CDATABlock: Data) {
        if let text = String(data: CDATABlock, encoding: .utf8) {
            currentText += text
        }
    }

    func parser(
        _ parser: XMLParser,
        didEndElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?
    ) {
        let trimmed = currentText.trimmingCharacters(in: .whitespacesAndNewlines)
        let element = elementName.lowercased()
        if !openElements.isEmpty { openElements.removeLast() }
        let parent = openElements.last

        if element == "title", feedTitle.isEmpty, parent == "channel" || parent == "feed" {
            feedTitle = Self.decodeEntities(trimmed)
        }

        if isInItem {
            switch element {
            case "title":
                // Not the title of the feed an Atom entry was taken from.
                if Self.isPiece(parent) { articleTitle = Self.decodeEntities(trimmed) }
            case "link":
                if !isAtomFeed && !trimmed.isEmpty {
                    articleURL = trimmed
                }
            case "guid":
                // Some feeds give a piece's address only here.
                if articleURL.isEmpty && trimmed.lowercased().hasPrefix("http") {
                    articleURL = trimmed
                }
            case "description", "summary", "content":
                let text = Self.stripHTML(trimmed)
                if articleDescription.isEmpty || (element == "content" && !text.isEmpty) {
                    articleDescription = text
                }
            case "pubdate", "published", "updated", "dc:date":
                if articlePubDate.isEmpty {
                    articlePubDate = trimmed
                }
            case "author", "dc:creator":
                if articleAuthor.isEmpty {
                    articleAuthor = trimmed
                }
            case "item", "entry":
                // Short posts often have no title; they go by how they start.
                if articleTitle.isEmpty { articleTitle = Self.openingWords(of: articleDescription) }
                if !articleTitle.isEmpty && !articleURL.isEmpty {
                    let article = FeedArticle(
                        title: articleTitle,
                        url: articleURL,
                        description: articleDescription.isEmpty ? nil : String(articleDescription.prefix(500)),
                        publishedAt: Self.parseDate(articlePubDate),
                        author: articleAuthor.isEmpty ? nil : articleAuthor,
                        imageURL: articleImageURL.isEmpty ? nil : articleImageURL
                    )
                    articles.append(article)
                }
                isInItem = false
            default:
                break
            }
        }

        currentText = ""
    }

    func parser(_ parser: XMLParser, parseErrorOccurred parseError: Error) {
        // Silently fail — return whatever was parsed so far
    }

    // MARK: - Helpers

    private static func isOtherMedia(_ attributes: [String: String]) -> Bool {
        if let type = attributes["type"]?.lowercased(), !type.isEmpty { return !type.hasPrefix("image") }
        if let medium = attributes["medium"]?.lowercased(), !medium.isEmpty { return medium != "image" }
        let ending = URL(string: attributes["url"] ?? "")?.pathExtension.lowercased() ?? ""
        return ["mp3", "m4a", "aac", "ogg", "wav", "mp4", "m4v", "mov", "webm", "pdf"].contains(ending)
    }

    private func resetArticleFields() {
        articleTitle = ""
        articleURL = ""
        articleDescription = ""
        articlePubDate = ""
        articleAuthor = ""
        articleImageURL = ""
    }

    private static func stripHTML(_ string: String) -> String {
        let stripped = string.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
        let decoded = decodeEntities(stripped)
        // Tag-heavy markup leaves runs of blank lines and indentation behind;
        // collapse them so descriptions read as prose, not layout debris.
        return decoded
            .replacingOccurrences(of: "[ \\t]+", with: " ", options: .regularExpression)
            .replacingOccurrences(of: " ?\\n ?", with: "\n", options: .regularExpression)
            .replacingOccurrences(of: "\\n{3,}", with: "\n\n", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func isPiece(_ element: String?) -> Bool {
        element == "item" || element == "entry"
    }

    private static let namedEntities = [
        "lt": "<", "gt": ">", "quot": "\"", "apos": "'", "nbsp": " ", "hellip": "…",
        "lsquo": "‘", "rsquo": "’", "ldquo": "“", "rdquo": "”", "ndash": "–", "mdash": "—",
    ]

    /// Entities that are still there after the XML was read, because the feed
    /// wrote its text as HTML. `&amp;` goes last, so nothing is decoded twice.
    static func decodeEntities(_ string: String) -> String {
        guard string.contains("&") else { return string }
        var decoded = string
        for (name, character) in namedEntities {
            decoded = decoded.replacingOccurrences(of: "&\(name);", with: character)
        }
        for match in decoded.matches(of: /&#([xX]?)([0-9A-Fa-f]{1,6});/).reversed() {
            guard let code = UInt32(match.2, radix: match.1.isEmpty ? 10 : 16),
                  code >= 32, let scalar = Unicode.Scalar(code) else { continue }
            decoded.replaceSubrange(match.range, with: String(Character(scalar)))
        }
        return decoded.replacingOccurrences(of: "&amp;", with: "&")
    }

    private static func openingWords(of text: String) -> String {
        let line = text.split(whereSeparator: \.isNewline).first.map(String.init) ?? ""
        guard line.count > 80 else { return line }
        let cut = line.prefix(80)
        let end = cut.lastIndex(of: " ") ?? cut.endIndex
        return String(cut[..<end]) + "…"
    }

    private static let dateFormatters: [DateFormatter] = {
        let formats = [
            "EEE, dd MMM yyyy HH:mm:ss Z",     // RFC 822
            "EEE, dd MMM yyyy HH:mm:ss zzz",   // RFC 822 variant
            "yyyy-MM-dd'T'HH:mm:ssZ",           // ISO 8601
            "yyyy-MM-dd'T'HH:mm:ss.SSSZ",       // ISO 8601 with ms
            "yyyy-MM-dd'T'HH:mm:ssxxxxx",       // ISO 8601 with colon offset
            "yyyy-MM-dd HH:mm:ss",
            "yyyy-MM-dd",
        ]
        return formats.map { format in
            let formatter = DateFormatter()
            formatter.dateFormat = format
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.timeZone = TimeZone(secondsFromGMT: 0)
            return formatter
        }
    }()

    private static func parseDate(_ string: String) -> Date? {
        guard !string.isEmpty else { return nil }
        for formatter in dateFormatters {
            if let date = formatter.date(from: string) {
                return date
            }
        }
        // Try ISO8601DateFormatter as last resort
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return iso.date(from: string)
    }
}
