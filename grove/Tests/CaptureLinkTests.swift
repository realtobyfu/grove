import Foundation
import Testing
@testable import grove

/// What a grove://capture link may carry, and what is dropped from it.
struct CaptureLinkTests {
    /// Encodes the way the browser bookmark does.
    private func link(url: String? = nil, text: String? = nil) throws -> CaptureLink {
        var unreserved = CharacterSet(charactersIn: "a"..."z")
        unreserved.insert(charactersIn: "A"..."Z")
        unreserved.insert(charactersIn: "0"..."9")
        unreserved.insert(charactersIn: "-_.!~*'()")
        let parts = [("url", url), ("text", text)].compactMap { name, value in
            value?.addingPercentEncoding(withAllowedCharacters: unreserved).map { "\(name)=\($0)" }
        }
        return CaptureLink(link: try #require(URL(string: "grove://capture?" + parts.joined(separator: "&"))))
    }

    @Test func pageAndPassageSurviveQuotesLineBreaksAndOtherScripts() throws {
        let page = "https://example.com/a?b=1&c=%C3%A9#part"
        let text = "She said \"it's 100% + more & done\".\n\n日本語の文章 — مرحبا 👩‍👩‍👧"
        let parsed = try link(url: page, text: text)

        #expect(parsed.pageURL == page)
        #expect(parsed.text == text)
        #expect(parsed.passage?.text == text)
        #expect(parsed.passage?.page.host == "example.com")
    }

    @Test func aPlusSignIsNotASpace() throws {
        #expect(try link(url: "https://example.com", text: "1 + 1").text == "1 + 1")
    }

    @Test(arguments: [
        "javascript:alert(1)", "file:///etc/passwd", "grove://item/1", "data:text/html,hi",
        "https://", "example.com", "",
    ])
    func onlyWebAddressesAreAccepted(_ address: String) throws {
        let parsed = try link(url: address, text: "words")
        #expect(parsed.pageURL == nil)
        #expect(parsed.passage == nil)
        // The words are still worth keeping, as a plain note.
        #expect(parsed.prefill == "words")
    }

    @Test func aSpaceInAnAddressStaysPartOfIt() throws {
        #expect(try link(url: "https://example.com/my page").pageURL == "https://example.com/my%20page")
    }

    @Test func aPageWithoutTextIsAPlainCapture() throws {
        let parsed = try link(url: "https://example.com/article", text: "  \n ")
        #expect(parsed.passage == nil)
        #expect(parsed.prefill == "https://example.com/article")
    }

    @Test func anEmptyLinkHasNothingToFillIn() throws {
        #expect(CaptureLink(link: try #require(URL(string: "grove://capture"))) == CaptureLink())
        #expect(CaptureLink().prefill == nil)
    }

    @Test func longPassagesAreCutAndLongAddressesDropped() throws {
        let long = String(repeating: "é", count: CaptureLink.maxPassageLength + 50)
        let text = try #require(try link(text: long).text)
        #expect(text.unicodeScalars.count == CaptureLink.maxPassageLength)
        #expect(CaptureLink.isCut(text))
        #expect(!CaptureLink.isCut("short"))

        let address = "https://example.com/" + String(repeating: "a", count: CaptureLink.maxURLLength)
        #expect(try link(url: address).pageURL == nil)
    }

    @Test func controlCharactersGoAndLineBreaksAreMadeOrdinary() {
        #expect(CaptureLink.cleanedPassage(" one\r\ntwo\rthree\u{0}\u{7}\tfour ") == "one\ntwo\nthree\tfour")
    }

    @Test func theAddressShownIsTheSiteItLeadsTo() throws {
        func shown(_ address: String) throws -> String {
            CaptureLink.displayAddress(try #require(URL(string: address)))
        }
        #expect(try shown("https://www.example.com/") == "example.com")
        #expect(try shown("https://example.com/essays/one?x=1") == "example.com/essays/one")
        #expect(try shown("https://bank.com@evil.test/login") == "evil.test/login")
    }

    @MainActor
    @Test func theRouterPassesBothParametersOnce() throws {
        let router = DeepLinkRouter()
        let url = try #require(URL(string: "grove://capture?url=https%3A%2F%2Fexample.com&text=Two%0Alines"))

        #expect(router.handle(url))
        #expect(router.consumeRouteIntent() == .capture(CaptureLink(url: "https://example.com", text: "Two\nlines")))
        #expect(router.consumeRouteIntent() == nil)
    }

    @MainActor
    @Test func aSearchLinkGivesOneShortLine() throws {
        func query(_ link: String) throws -> RouteIntent? {
            let router = DeepLinkRouter()
            #expect(router.handle(try #require(URL(string: link))))
            return router.consumeRouteIntent()
        }
        #expect(try query("GROVE://Search?q=two%0Awords") == .search(query: "two words"))
        #expect(try query("grove://search?q=%20") == .search(query: nil))
        let long = String(repeating: "a", count: 5_000)
        #expect(try query("grove://search?q=\(long)") == .search(query: String(long.prefix(200))))
    }

    // MARK: - Bookmark

    @Test func theBookmarkAddressIsAURLAndDecodesToTheScript() throws {
        #expect(URL(string: BrowserBookmark.address)?.scheme == "javascript")
        let encoded = BrowserBookmark.address.dropFirst("javascript:".count)
        #expect(encoded.removingPercentEncoding == BrowserBookmark.script)
        #expect(encoded.rangeOfCharacter(from: .whitespacesAndNewlines) == nil)
    }
}

/// Which part of a share is the page, its title and a passage.
struct SharedContentTests {
    private let page = "https://example.com/article"

    @Test func aPageShareHasATitleAndNoPassage() {
        let shared = SharedContent(url: page, text: nil, contentText: "An Article")
        #expect(shared.pageURL == page)
        #expect(shared.title == "An Article")
        #expect(shared.text == nil)
    }

    @Test func selectedTextIsKeptBesideThePageAndItsTitle() {
        let shared = SharedContent(url: page, text: "the chosen words", contentText: "An Article")
        #expect(shared.pageURL == page)
        #expect(shared.title == "An Article")
        #expect(shared.text == "the chosen words")
        #expect(shared.textIsLikelyPassage)
    }

    @Test func aShortLineMayBeATitleSoItIsOfferedNotAssumed() {
        let title = SharedContent(url: page, text: "An Article", contentText: nil)
        #expect(title.text == "An Article")
        #expect(!title.textIsLikelyPassage)

        let sentence = SharedContent(url: page, text: "It ends like a sentence.", contentText: nil)
        #expect(sentence.textIsLikelyPassage)
    }

    @Test func aLongContentTextIsAPassageNotATitle() {
        let selection = "One paragraph.\nAnd another."
        let shared = SharedContent(url: page, text: selection, contentText: selection)
        #expect(shared.text == selection)
        #expect(shared.title == nil)
        #expect(shared.textIsLikelyPassage)
    }

    @Test func theAddressRepeatedInTheTextIsLeftOut() {
        #expect(SharedContent(url: page, text: page, contentText: nil).text == nil)
        #expect(SharedContent(url: page, text: "Words \(page)", contentText: nil).text == "Words")
    }

    @Test func aFilesPathIsNotANote() {
        let shared = SharedContent(url: "file:///private/var/a.pdf", text: nil, contentText: nil)
        #expect(shared.pageURL == nil)
        #expect(shared.text == nil)
    }

    @Test func withoutAPageAllTheTextIsKept() {
        let text = SharedContent(url: nil, text: "Just words", contentText: nil)
        #expect(text.pageURL == nil)
        #expect(text.text == "Just words")

        #expect(SharedContent(url: nil, text: page, contentText: nil).pageURL == page)
        #expect(SharedContent(url: nil, text: "\(page) is good", contentText: nil).pageURL == nil)
    }
}
