import Foundation
import SwiftData
import Testing
@testable import grove

/// The user's own notes beside an article: which are chosen, whose words they
/// are, and what the page does with them.
@MainActor
struct MarginNotesTests {
    private func note(_ text: String, on piece: UUID = UUID(), title: String = "Piece") -> MarginNotes.Note {
        MarginNotes.Note(itemID: piece, title: title, text: text)
    }

    private func match(_ paragraph: Int, _ note: Int, _ score: Double) -> MarginNotes.Match {
        MarginNotes.Match(paragraph: paragraph, note: note, score: score)
    }

    // MARK: - Choosing

    @Test func bestMatchesWinOncePerParagraphAndPiece() {
        let shared = UUID()
        let notes = [note("a1", on: shared), note("a2", on: shared), note("b"), note("c"), note("d")]
        let placed = MarginNotes.place(
            [match(5, 0, 0.9), match(1, 1, 0.95), match(5, 2, 0.8), match(1, 2, 0.85), match(7, 3, 0.75), match(8, 4, 0.72)],
            notes: notes, limit: 3, minScore: 0.7
        )
        #expect(placed.map(\.paragraph) == [1, 5, 7])
        #expect(placed.map(\.note.text) == ["a2", "b", "c"])
    }

    @Test func unclearMatchesAreNotShown() {
        #expect(MarginNotes.place([match(0, 0, 0.69)], notes: [note("a")], minScore: 0.7).isEmpty)
    }

    @Test func passagesKeepTheUsersWordsAndDropQuotes() {
        let text = """
        # A heading that is long enough to count

        My own **strong** words about [[Loops]].

        > Somebody else said this rather long thing.

        ```
        let code = longEnoughToCountAsLetters
        ```

        Short.
        """
        #expect(MarginNotes.passages(in: text) == ["My own strong words about Loops."])
    }

    @Test func aNoteNamedAfterItsOwnWordsShowsNoTitle() {
        #expect(MarginNotes.shownTitle("Try the small tool", for: "Try the small tool first.") == "")
        #expect(MarginNotes.shownTitle("Untitled Note", for: "Words") == "")
        #expect(MarginNotes.shownTitle("Ask Early", for: "Words") == "Ask Early")
    }

    // MARK: - Whose words

    private func makeContext() throws -> ModelContext {
        let configuration = ModelConfiguration(
            "MarginNotesTests",
            schema: SharedModelContainer.schema,
            isStoredInMemoryOnly: true,
            cloudKitDatabase: .none
        )
        return ModelContext(try ModelContainer(for: SharedModelContainer.schema, configurations: [configuration]))
    }

    private func write(_ words: String, on item: Item, in context: ModelContext) {
        ReadingCapture.addBlock(highlight: nil, words: words, to: item, in: context)
    }

    @Test func onlyTheUsersWordsOnOtherPiecesCount() throws {
        let context = try makeContext()
        let reading = Item(title: "Being read", type: .article)
        let other = Item(title: "Other", type: .article)
        other.content = "The article's own text is never one of the notes."
        let thought = Item(title: "Thought", type: .note)
        thought.content = "Small checks are cheaper than long rules."
        for item in [reading, other, thought] { context.insert(item) }
        write("What I wrote on the piece I am reading.", on: reading, in: context)
        write("What I wrote on another piece entirely.", on: other, in: context)
        ReadingCapture.addBlock(highlight: "A passage the author wrote, not me.", words: "", to: other, in: context)

        let found = MarginNotesFinder.ownNotes(in: context, leavingOut: [reading.id])
        #expect(Set(found.map(\.text)) == [
            "What I wrote on another piece entirely.", "Small checks are cheaper than long rules.",
        ])
        #expect(found.first { $0.itemID == other.id }?.title == "Other")
    }

    @Test func textSavedFromAChatIsLeftOutEvenAfterTheChatIsDeleted() throws {
        let context = try makeContext()
        let item = Item(title: "Piece", type: .article)
        let olderNote = Item(title: "Saved before", type: .note)
        olderNote.content = "An answer that was saved as a note long ago."
        let conversation = Conversation()
        let answer = ChatMessage(role: .assistant, content: "An answer that was saved as a note long ago.", position: 0)
        context.insert(item)
        context.insert(olderNote)
        context.insert(conversation)
        context.insert(answer)

        let service = DialecticsService()
        let block = try #require(service.saveAsReflection(
            content: "An answer saved on the piece itself.", itemTitle: "Piece",
            blockType: .keyInsight, conversation: conversation, context: context
        ))
        #expect(item.chatTextIDs == [block.id])
        #expect(MarginNotesFinder.ownNotes(in: context, leavingOut: []).isEmpty)

        block.conversation = nil
        #expect(MarginNotesFinder.ownNotes(in: context, leavingOut: []).isEmpty)
    }

    // MARK: - In the page

    private func pageHarness() throws -> ReaderJSHarness {
        let harness = try ReaderJSHarness(
            body: "<div class=\"grove-content\"><p>First words.</p><table><p>Cell.</p></table><p>Last words.</p></div>"
        )
        try harness.run(ReaderTemplate.highlightMarksJS)
        try harness.run(ReaderTemplate.marginNotesJS)
        return harness
    }

    @Test func paragraphsKeepTheirPositions() throws {
        let texts = try pageHarness().run(ReaderTemplate.paragraphsJS).toArray() as? [String]
        #expect(texts == ["First words.", "", "Last words."])
    }

    @Test func notesStayOutOfTheArticlesText() throws {
        let harness = try pageHarness()
        let before = try harness.bodyText
        let words = "</script><b>It's \"mine\"</b> and\\so\nis this"
        try harness.run(ReaderTemplate.placeNotesJS([.init(paragraph: 0, note: note(words))]))

        #expect(try harness.bodyText == before)
        #expect(try harness.call("__groveApplyHighlights", [["mine"], [String]()]).toInt32() == 0)
        let host = "document.querySelector('.below').shadowRoot"
        #expect(try harness.run("\(host).querySelector('.words').textContent").toString() == words)
        #expect(try harness.run("\(host).querySelectorAll('b').length").toInt32() == 0)

        try harness.run(ReaderTemplate.placeNotesJS([]))
        #expect(try harness.run("document.querySelectorAll('.below, .mark, .grove-notes').length").toInt32() == 0)
    }

    @Test func clickingANoteNamesItsPiece() throws {
        let harness = try pageHarness()
        try harness.installMessageHandler("openNote")
        let piece = UUID()
        try harness.run(ReaderTemplate.placeNotesJS([.init(paragraph: 2, note: note("Mine", on: piece))]))
        try harness.run("__dispatch(document.querySelector('.below').shadowRoot.querySelector('button'), 'click');")
        #expect(try harness.messages(for: "openNote") as? [String] == [piece.uuidString])
    }
}
