import Foundation
import Testing
@testable import grove

struct FuzzySearchScorerTests {
    private let longText = "the question is whether a murmuration of starlings can plan, "
        + "and what quiet reading at a desk makes of the things we thought we knew about attention"

    private func score(_ query: String, in text: String) -> Double {
        FuzzySearchScorer.score(normalizedQuery: query, in: text)
    }

    @Test func wordsAndPartsOfWordsAreFound() {
        #expect(score("starlings", in: longText) > 0)
        #expect(score("atten", in: longText) > 0)
        #expect(score("desk starlings", in: longText) > 0)
        #expect(score("注意", in: "読書と注意について") > 0)
    }

    @Test(arguments: ["atention", "attenton", "attnetion", "attemtion", "starlngs", "raeding desk"])
    func aSlipInTypingIsForgiven(_ query: String) {
        let found = score(query, in: longText)
        #expect(found > 0)
        #expect(found < score("attention", in: longText))
    }

    /// These letters all occur in the text, in this order. The word does not.
    @Test(arguments: ["quantum", "theorem", "hermit", "zzzz", "tea", "bask"])
    func aWordThatIsNotThereFindsNothing(_ query: String) {
        #expect(score(query, in: longText) == 0)
    }
}
