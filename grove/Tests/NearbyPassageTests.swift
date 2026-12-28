import Foundation
import Testing
@testable import grove

struct NearbyPassageTests {
    @Test func paragraphsStayApartEvenWithoutSpaceBetweenThem() {
        let html = """
        <div><h2>A heading that ends with a full stop and is long enough.</h2><p>The first paragraph says one
        plain thing &amp; no more.</p><p>The second <a href="/x">paragraph</a> says <em>another</em> thing in full.</p>\
        <figure><img src="a.jpg"><figcaption>A caption that is long enough to be mistaken for text.</figcaption></figure>\
        <pre>let code = "This is not prose, whatever it may look like."</pre><p>By Someone</p></div>
        """
        #expect(NearbyPassage.passages(inHTML: html) == [
            "The first paragraph says one plain thing & no more.",
            "The second paragraph says another thing in full.",
        ])
    }

    @Test func entitiesAreDecodedOnce() {
        let html = "<p>To write a smaller-than sign in a page, type &amp;lt; and nothing else.</p>"
        #expect(NearbyPassage.passages(inHTML: html) == ["To write a smaller-than sign in a page, type &lt; and nothing else."])
    }

    @Test func markdownLosesItsMarksAndKeepsItsWords() {
        let text = """
        # A heading that is long enough to count, but is not a passage.

        > A **quoted** line with [a link](https://a.example/b) inside it, kept whole.
        | a table | is not prose. It is left out of this. |
        """
        #expect(NearbyPassage.passages(inText: text) == ["A quoted line with a link inside it, kept whole."])
    }

    @Test func aLongParagraphIsCutOnlyBetweenSentences() {
        let sentence = "Dr. Hill measured 3.5 metres of wall, e.g. the north side, before J. Smith came back."
        let paragraph = Array(repeating: sentence, count: 8).enumerated().map { "\($0.offset): \($0.element)" }.joined(separator: " ")
        let pieces = NearbyPassage.passages(inText: paragraph)
        #expect(pieces.count == 3)
        #expect(pieces.allSatisfy { $0.count <= NearbyPassage.maxLength && $0.hasSuffix("came back.") && paragraph.contains($0) })
        #expect(pieces.joined(separator: " ") == paragraph)
    }

    @Test func sentencesEndWhereTheyEnd() {
        #expect(NearbyPassage.sentences(in: "“Is it so?” she asked. It was (mostly.) Version 2.0 is out") == [
            "“Is it so?” she asked.", "It was (mostly.)", "Version 2.0 is out",
        ])
        #expect(NearbyPassage.sentences(in: "這是第一句。這是第二句！") == ["這是第一句。", "這是第二句！"])
        #expect(NearbyPassage.sentences(in: "...").count == 1)
        #expect(NearbyPassage.sentences(in: "").isEmpty)
    }

    @Test func aLongPieceIsSampledFromStartToEnd() {
        let numbers = (0..<100).map(String.init)
        let sample = NearbyPassage.spread(numbers, limit: 10)
        #expect(sample.count == 10)
        #expect(sample.first == "0")
        #expect(sample.last == "90")
        #expect(NearbyPassage.spread(["a"], limit: 10) == ["a"])
    }

    @Test func theClosestPassageWinsAndNoScoreMeansNone() {
        let scores = ["a": 0.2, "b": 0.7, "c": 0.7]
        #expect(NearbyPassage.closest(in: ["x", "a", "b", "c"]) { scores[$0] } == "b")
        #expect(NearbyPassage.closest(in: ["x"]) { scores[$0] } == nil)
    }

    @Test @MainActor func aPieceWithoutItsTextFallsBackToItsOwnDescription() {
        let item = Item(title: "A", type: .article)
        #expect(NearbyReading.about(item) == nil)
        item.content = "What the page says about itself."
        #expect(NearbyReading.storedText(of: item) == nil)
        item.summary = "One line."
        #expect(NearbyReading.about(item) == "One line.")
        item.isSummaryGeneratedByAI = true
        #expect(NearbyReading.about(item) == "What the page says about itself.")
        item.content = String(repeating: "A long text. ", count: 60)
        #expect(NearbyReading.storedText(of: item) != nil)
    }

    @Test @MainActor func theUsersWordsArePartOfWhatIsCompared() {
        let item = Item(title: "Title", type: .article)
        item.summary = "Summary."
        item.reflections.append(ReflectionBlock(item: item, blockType: .keyInsight, content: "My words.", highlight: "A mark."))
        #expect(NearbyReading.passageQuery(for: item) == "Title\nMy words.\nA mark.\nSummary.")
    }
}
