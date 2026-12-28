import Foundation
import SwiftData
import Testing
@testable import grove

@MainActor
struct QuestionsTests {
    private func makeContext() throws -> ModelContext {
        let configuration = ModelConfiguration(
            "QuestionsTests",
            schema: SharedModelContainer.schema,
            isStoredInMemoryOnly: true,
            cloudKitDatabase: .none
        )
        return ModelContext(try ModelContainer(for: SharedModelContainer.schema, configurations: [configuration]))
    }

    private func makeItem(_ title: String, progress: Double = 0, in context: ModelContext) -> Item {
        let item = Item(title: title, type: .article)
        item.status = .active
        item.readingProgress = progress
        context.insert(item)
        return item
    }

    @Test(arguments: [("Why?", true), ("Why? ", true), ("為什麼？", true), ("Swift", false), ("Why? Notes", false), ("", false)])
    func theNameSaysWhetherABoardIsAQuestion(title: String, expected: Bool) {
        #expect(Board(title: title).isQuestion == expected)
    }

    @Test func addingAQuestionKeepsItsPiecesAndReusesItsBoard() throws {
        let context = try makeContext()
        let first = makeItem("First", in: context)
        let second = makeItem("Second", in: context)

        let board = try #require(Questions.add("  What lasts ", with: [first], in: context))
        #expect(board.title == "What lasts?")
        let again = try #require(Questions.add("what lasts?", with: [first, second], in: context))
        #expect(again.id == board.id)
        #expect(Set(board.items.map(\.title)) == ["First", "Second"])
        #expect(board.items.count == 2)
        #expect(Questions.add("  ", in: context) == nil)
    }

    @Test func whatWasReadComesFirstAndPositionsStayOut() throws {
        let context = try makeContext()
        let board = Board(title: "Why?")
        context.insert(board)
        let unread = makeItem("Unread", in: context)
        let half = makeItem("Half", progress: 0.5, in: context)
        let elsewhere = makeItem("Read on paper", in: context)
        for item in [unread, half, elsewhere] { item.boards.append(board) }
        ReadingDesk.finish(elsewhere, sentence: "", in: context)
        BoardThinking.record("So far.", as: .position, for: board, in: context)

        #expect(Questions.pieces(of: board).map(\.title) == ["Read on paper", "Half", "Unread"])
    }

    @Test func onlyUnreadPiecesWithoutAQuestionAreGrouped() throws {
        let context = try makeContext()
        let question = Board(title: "Why?")
        let ordinary = Board(title: "Swift")
        context.insert(question)
        context.insert(ordinary)
        let free = makeItem("Free", in: context)
        let onBoard = makeItem("On a board", in: context)
        onBoard.boards.append(ordinary)
        let held = makeItem("Held", in: context)
        held.boards.append(question)
        let read = makeItem("Read", progress: 0.9, in: context)
        let note = Item(title: "Note", type: .note)
        note.status = .active
        context.insert(note)

        let opened = makeItem("Opened issue", in: context)
        opened.isFeedSuggestion = true
        opened.isFeedIssueRead = true

        let result = Questions.withoutQuestion([free, onBoard, held, read, note, opened])
        #expect(Set(result.map(\.title)) == ["Free", "On a board"])
    }

    @Test func aBusyNewsletterLeavesRoomForTheRest() throws {
        let context = try makeContext()
        let issues = (0..<5).map { number in
            let issue = makeItem("Issue \(number)", in: context)
            issue.feedSourceID = "one"
            issue.createdAt = Date(timeIntervalSince1970: Double(1000 + number))
            return issue
        }
        let saved = makeItem("Saved", in: context)
        saved.createdAt = Date(timeIntervalSince1970: 1)

        let result = Questions.withoutQuestion(issues + [saved], limitPerNewsletter: 2)
        #expect(result.map(\.title) == ["Issue 4", "Issue 3", "Saved"])
    }

    @Test func aGroupTakesOneIssueOfANewsletter() {
        let ids = (0..<5).map { _ in UUID() }
        let same: (UUID, UUID) -> Double = { _, _ in 0.9 }
        let one = Dictionary(uniqueKeysWithValues: ids.map { ($0, "one") })
        #expect(NearbyGroup.pick(from: ids, minScore: 0.7, sources: one, score: same).isEmpty)

        let mixed = [ids[0]: "one", ids[1]: "one", ids[2]: "two"]
        let group = NearbyGroup.pick(from: ids, minScore: 0.7, sources: mixed, score: same)
        #expect(group.count == 4)
        #expect(group.filter { mixed[$0] == "one" }.count == 1)
    }

    @Test func aGroupIsCloseThroughoutAndStaysAwayOnceTurnedDown() {
        let ids = (0..<6).map { _ in UUID() }
        // 0, 1, 2 are close to each other. 3 is close to 2 only. 4 and 5 are a pair.
        let close: [Set<Int>: Double] = [[0, 1]: 0.9, [0, 2]: 0.8, [1, 2]: 0.85, [2, 3]: 0.95, [4, 5]: 0.99]
        let score: (UUID, UUID) -> Double = { a, b in
            close[[ids.firstIndex(of: a)!, ids.firstIndex(of: b)!]] ?? 0.1
        }
        let group = NearbyGroup.pick(from: ids, minScore: 0.7, score: score)
        #expect(Set(group) == Set(ids[0...2]))
        #expect(NearbyGroup.pick(from: ids, minScore: 0.7, dismissed: [Set(group)], score: score).isEmpty)
        #expect(NearbyGroup.pick(from: Array(ids.prefix(2)), minScore: 0.7, score: score).isEmpty)
    }

    @Test func turnedDownGroupsAreRemembered() throws {
        let name = "QuestionsTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let group = [UUID(), UUID(), UUID()]
        Questions.dismiss(group, in: defaults)
        #expect(Questions.dismissedGroups(in: defaults) == [Set(group)])
    }
}
