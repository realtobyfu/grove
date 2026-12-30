import Foundation
import Testing
@testable import grove

struct PDFFindTests {
    private func found(_ query: String, in text: String) -> [String] {
        PDFFind.ranges(of: query, in: PDFFind.Page(text)).map { (text as NSString).substring(with: $0) }
    }

    @Test func findsEveryMatchInAnyCase() {
        #expect(found("the", in: "The mind and the page") == ["The", "the"])
        #expect(found("absent", in: "The mind").isEmpty)
        #expect(found("  ", in: "The mind").isEmpty)
    }

    @Test func findsWordsAcrossLines() {
        #expect(found("the page", in: "read the\npage") == ["the\npage"])
        #expect(found("attention", in: "pay atten-\ntion here") == ["atten-\ntion"])
        #expect(found("well-known", in: "a well-known case") == ["well-known"])
        #expect(found("well-known", in: "a well-\nknown case") == ["well-\nknown"])
        #expect(found("well-known", in: "a well\u{2010}known case") == ["well\u{2010}known"])
        #expect(found("re-form", in: "to reform").isEmpty)
    }

    @Test func keepsWordsApart() {
        #expect(found("notable", in: "no table").isEmpty)
    }

    @Test func readsJoinedLettersAccentsAndQuotes() {
        #expect(found("first", in: "the \u{FB01}rst one") == ["\u{FB01}rst"])
        #expect(found("resume", in: "her Résumé") == ["Résumé"])
        #expect(found("it's", in: "so it\u{2019}s 😀 it's") == ["it\u{2019}s", "it's"])
    }

    @Test func goesRoundAtBothEnds() {
        #expect(PDFFind.index(2, movedBy: 1, of: 3) == 0)
        #expect(PDFFind.index(0, movedBy: -1, of: 3) == 2)
        #expect(PDFFind.index(0, movedBy: 1, of: 0) == 0)
    }
}
