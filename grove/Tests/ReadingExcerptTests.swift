import Foundation
import Testing
@testable import grove

struct ReadingExcerptTests {
    private let html = """
    <div><h2>One</h2><p>First sentence here. Second sentence here.</p>\
    <pre>let code = 1</pre><p>Third &amp; last sentence&#8217;s place.</p></div>
    """

    @Test func paragraphsStayApartAndDropCode() {
        #expect(ReadingExcerpt.paragraphs(inHTML: html) == [
            "One", "First sentence here. Second sentence here.", "Third & last sentence’s place.",
        ])
        #expect(ReadingExcerpt.paragraphs(inHTML: "<p>call</p><p>Second</p>") == ["call", "Second"])
        #expect(ReadingExcerpt.paragraphs(inHTML: "<p>a &amp;lt; b</p>") == ["a &lt; b"])
    }

    @Test func aFreshArticleStartsAtItsBeginning() {
        let excerpt = ReadingExcerpt.make(html: html, progress: 0)
        #expect(excerpt?.before == "")
        #expect(excerpt?.next.hasPrefix("One") == true)
    }

    @Test func aStoppedArticleResumesAtASentence() {
        let excerpt = ReadingExcerpt.make(html: html, progress: 0.35)
        #expect(excerpt?.before == "First sentence here.")
        #expect(excerpt?.next.hasPrefix("Second sentence here.") == true)
    }

    @Test func outOfRangeProgressAndEmptyTextAreSafe() {
        #expect(ReadingExcerpt.make(html: html, progress: 9)?.next == "Third & last sentence’s place.")
        #expect(ReadingExcerpt.make(html: "<div></div>", progress: 0.5) == nil)
    }

    // MARK: - PDF highlights

    @Test func aHighlightIsFoundAcrossLineBreaksAndHyphens() {
        let text = "Trust is the wrong unit. The use-\nful question is\nwhat it costs."
        let page = PDFTextMatch.Page(text)
        let range = PDFTextMatch.range(of: "The useful question is what", in: page)
        #expect(range.map { (text as NSString).substring(with: $0) } == "The use-\nful question is\nwhat")
        #expect(PDFTextMatch.range(of: "not on this page", in: page) == nil)
        #expect(PDFTextMatch.range(of: " ", in: page) == nil)
    }

    @Test func aSelectionBecomesOneLineOfProse() {
        #expect(PDFTextMatch.cleaned("The use-\nful question\nis  what") == "The useful question is what")
        #expect(PDFTextMatch.cleaned("a well-known case") == "a well-known case")
    }
}
