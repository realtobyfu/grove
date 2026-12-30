import Foundation
import SwiftData
import Testing
@testable import grove

/// A question or a board as a Markdown file to go on writing in.
struct BoardDraftTests {
    private func draft(_ title: String = "What lasts?") -> BoardDraft {
        BoardDraft(title: title, date: Date(timeIntervalSince1970: 1_800_000_000))
    }

    private func text(_ draft: BoardDraft) throws -> String {
        draft.markdown(timeZone: try #require(TimeZone(identifier: "UTC")))
    }

    private func body(_ draft: BoardDraft) throws -> String {
        try #require(try text(draft).components(separatedBy: "draft: true\n---\n").last)
    }

    @Test func theWholeFile() throws {
        var draft = draft()
        draft.opening = "Things that can be **repaired**."
        draft.pieces = [
            .init(title: "On Repair", address: "https://example.com/repair", marks: [
                .init(words: "Repair is care.", passage: "First part.\n\n\nSecond part."),
                .init(words: "Worth reading twice."),
            ]),
            .init(title: "Never marked", address: "https://example.com/none"),
            .init(title: nil, marks: [.init(words: "My own note.")]),
        ]
        draft.uses = ["Fixed the lamp."]

        #expect(try text(draft) == """
        ---
        title: "What lasts?"
        date: 2027-01-15
        draft: true
        ---

        Things that can be **repaired**.

        Repair is care.

        > First part.
        >
        > Second part.
        >
        > — [On Repair](https://example.com/repair)

        Worth reading twice.

        ([On Repair](https://example.com/repair))

        My own note.

        ## Put to use

        Fixed the lamp.

        ## Sources

        1. [On Repair](https://example.com/repair)

        """)
    }

    @Test func anEmptyBoardIsOnlyFrontMatter() throws {
        #expect(try text(draft()).hasSuffix("draft: true\n---\n"))
    }

    @Test func theTitleIsOneQuotedLine() throws {
        #expect(try text(draft("A \"b\" \\ c:\n---\u{2028}#d")).contains("\ntitle: \"A \\\"b\\\" \\\\ c: --- #d\"\n"))
    }

    @Test func titlesAndPassagesStayPlainText() throws {
        var draft = draft()
        draft.pieces = [.init(title: "A [b] *c*\nd_e _f_", address: "https://example.com/a_(b)?x=1&copy;=2", marks: [
            .init(passage: "# Not a heading\n- not a list\n1986. A year\n    <b>not bold</b>\n---\n&amp; `code`"),
        ])]
        let body = try body(draft)
        #expect(body.contains("[A \\[b\\] \\*c\\* d_e \\_f\\_](https://example.com/a_%28b%29?x=1&amp;copy;=2)"))
        #expect(body.contains("""
        > \\# Not a heading
        > \\- not a list
        > 1986\\. A year
        > \\<b>not bold\\</b>
        > \\---
        > \\&amp; \\`code\\`
        """))
    }

    @Test(arguments: [
        ("file:///private/tmp/a.pdf", nil),
        ("javascript:alert(1)", nil),
        ("", nil),
        ("https://name:secret@example.com/a", "https://example.com/a"),
    ] as [(String, String?)])
    func onlyWebPagesAreLinked(address: String, expected: String?) {
        #expect(BoardDraft.webAddress(address) == expected)
    }

    @Test(arguments: [
        ("See [[On [Repair]] and [[A *b*]]", "See [[On [Repair]] and A \\*b\\*"),
        ("[this](grove://item/ABC) and [that](file:///a%20(1).pdf)", "this and that"),
        ("[kept](https://example.com)", "[kept](https://example.com)"),
        ("at file:///private/tmp/a.pdf now", "at  now"),
        ("a <div> and `<div>` <https://example.com>", "a \\<div> and `<div>` <https://example.com>"),
        ("a <!-- b", "a \\<!-- b"),
        ("```swift\nlet a: [[Int]] = [[1]]", "```swift\nlet a: [[Int]] = [[1]]\n```"),
        ("~~~\n[[x]]\n~~~\n[[y]]", "~~~\n[[x]]\n~~~\ny"),
        ("- one\n- two\n", "- one\n- two"),
    ])
    func theUsersMarkdownIsKept(raw: String, expected: String) {
        #expect(BoardDraft.ownWords(raw) == expected)
    }

    @Test(arguments: [
        ("What lasts?", "what-lasts"),
        ("  Don\u{2019}t / stop: \"Café\" & Zoë  ", "dont-stop-cafe-zoe"),
        ("為什麼？", "為什麼"),
        ("Почему й?", "почему-й"),
        ("ガラスとは？", "ガラスとは"),
        ("हिन्दी क्यों?", "हिन्दी-क्यों"),
        ("../../etc", "etc"),
        ("???", "draft"),
        ("\u{1F331}", "draft"),
    ])
    func theFileIsNamedAfterTheTitle(title: String, expected: String) {
        #expect(draft(title).fileName == expected)
    }

    @Test func aLongNameIsCutBetweenWords() {
        let name = draft(String(repeating: "lasting ", count: 20)).fileName
        #expect(name == Array(repeating: "lasting", count: 7).joined(separator: "-"))
        #expect(draft(String(repeating: "為", count: 200)).fileName.utf8.count <= 180)
    }
}

/// What of a board goes into its draft.
@MainActor
struct BoardDraftContentTests {
    @Test func onlyTheUsersWordsAndQuotesOfThePiecesGoIn() throws {
        let configuration = ModelConfiguration(
            "BoardDraftTests",
            schema: SharedModelContainer.schema,
            isStoredInMemoryOnly: true,
            cloudKitDatabase: .none
        )
        let context = ModelContext(
            try ModelContainer(for: SharedModelContainer.schema, configurations: [configuration])
        )
        let board = Board(title: "What lasts?")
        context.insert(board)

        let item = Item(title: "On Repair", type: .article)
        item.status = .active
        item.sourceURL = "https://example.com/repair"
        item.content = "The whole article."
        item.overview = "A generated overview."
        context.insert(item)
        item.boards.append(board)
        ReadingCapture.addBlock(highlight: "Quoted.", words: "Mine.", to: item, in: context)

        let conversation = Conversation(title: "Chat")
        context.insert(conversation)
        let fromChat = ReflectionBlock(item: item, blockType: .keyInsight, content: "A saved reply.", position: 5)
        context.insert(fromChat)
        item.reflections.append(fromChat)
        fromChat.conversation = conversation

        let fromDeletedChat = ReflectionBlock(item: item, blockType: .keyInsight, content: "An orphaned reply.", position: 6)
        context.insert(fromDeletedChat)
        item.reflections.append(fromDeletedChat)
        item.chatTextIDs.insert(fromDeletedChat.id)

        BoardThinking.record("Earlier.", as: .position, for: board, in: context)
        let earlier = try #require(BoardThinking.entries(.position, for: board).first)
        earlier.createdAt = .now.addingTimeInterval(-60)
        BoardThinking.record("Now.", as: .position, for: board, in: context)
        BoardThinking.record("Used it.", as: .use, for: board, in: context)

        let draft = BoardExportService.draft(for: board)
        #expect(draft.opening == "Now.")
        #expect(draft.uses == ["Used it."])
        #expect(draft.pieces.count == 1)

        let text = draft.markdown()
        #expect(text.contains("Mine.\n\n> Quoted.\n>\n> \u{2014} [On Repair](https://example.com/repair)"))
        for left in ["Earlier.", "A saved reply.", "An orphaned reply.", "generated", "whole article", "What I think", board.id.uuidString] {
            #expect(!text.contains(left))
        }
    }

    @Test func aBoardLinkOpensThatBoard() {
        let board = Board(title: "Why?")
        #expect(board.groveURL.absoluteString == "grove://board/\(board.id.uuidString)")
    }

    // MARK: - The other exports

    @MainActor @Test func everyLineOfAPassageIsQuoted() {
        #expect(ExportService.quoted("One.\n\nTwo.") == "> One.\n>\n> Two.")
        #expect(ExportService.quoted("One.") == "> One.")
    }

    @MainActor @Test func anExportedFileHasANameTheDiskTakes() {
        #expect(ExportService.sanitizeFilename("A/B: why?") == "A_B_ why_")
        #expect(ExportService.sanitizeFilename("One\n two") == "One two")
        #expect(ExportService.sanitizeFilename("...") == "Untitled")
        #expect(ExportService.sanitizeFilename(".hidden") == "hidden")
        let long = ExportService.sanitizeFilename(String(repeating: "\u{8AAD}", count: 300))
        #expect(!long.isEmpty)
        #expect(long.utf8.count <= 200)
    }
}
