import Foundation
import SwiftData
import Testing
@testable import grove

/// Answers with the given text, or fails, after running a step of the test.
private actor SteppedProvider: LLMProvider {
    let reply: String?
    let lastError: LLMError?
    let step: @MainActor @Sendable () -> Void

    init(reply: String?, error: LLMError? = nil, step: @escaping @MainActor @Sendable () -> Void = {}) {
        self.reply = reply
        self.lastError = error
        self.step = step
    }

    func complete(system: String, user: String) async -> LLMCompletionResult? { await answer() }
    func completeChat(messages: [ChatTurn], service: String) async -> LLMCompletionResult? { await answer() }

    private func answer() async -> LLMCompletionResult? {
        await step()
        return reply.map { LLMCompletionResult(content: $0, inputTokens: 0, outputTokens: 0) }
    }
}

@MainActor
struct ChatTurnTests {
    private func makeContext() throws -> ModelContext {
        let schema = SharedModelContainer.schema
        let config = ModelConfiguration(
            "ChatTurnTests", schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none
        )
        return ModelContext(try ModelContainer(for: schema, configurations: [config]))
    }

    @Test func aTurnBelongsToItsConversation() {
        let turns = ChatTurns()
        let first = UUID(), second = UUID()
        #expect(turns.begin(first))
        #expect(!turns.begin(first))
        #expect(turns.isAnyRunning && !turns.isRunning(second))

        turns.finish(first, error: "No network")
        #expect(turns.error(for: first) == "No network")
        #expect(turns.error(for: second) == nil)
        #expect(turns.latestError == "No network")

        #expect(turns.begin(first))
        #expect(turns.error(for: first) == nil)
        turns.forget(first)
        turns.finish(first, error: "Too late")
        #expect(!turns.isAnyRunning && turns.latestError == nil)
    }

    @Test func aFailedReplyKeepsTheWordsAndIsSeenByTheOpenChat() async throws {
        let context = try makeContext()
        let turns = ChatTurns()
        // Discuss runs the turn; the chat view holds another service.
        let sending = DialecticsService(provider: SteppedProvider(reply: nil, error: .budgetExceeded), turns: turns)
        let viewing = DialecticsService(provider: SteppedProvider(reply: nil), turns: turns)
        let conversation = sending.startConversation(
            trigger: .userInitiated, seedItems: [], board: nil, context: context
        )

        let reply = await sending.sendMessage(userText: "My thought", conversation: conversation, context: context)

        #expect(reply == nil)
        #expect(conversation.visibleMessages.map(\.content) == ["My thought"])
        #expect(viewing.error(in: conversation) == LLMError.budgetExceeded.userMessage)
        #expect(!viewing.isGenerating(in: conversation))
    }

    @Test func deletingAChatDuringItsReplyLeavesNothing() async throws {
        let context = try makeContext()
        let turns = ChatTurns()
        let provider = SteppedProvider(reply: "Too late") {
            let all: [Conversation] = context.fetchAll()
            for conversation in all { context.delete(conversation) }
            try? context.save()
        }
        let service = DialecticsService(provider: provider, turns: turns)
        let conversation = service.startConversation(
            trigger: .userInitiated, seedItems: [], board: nil, context: context
        )

        let reply = await service.sendMessage(userText: "Hi", conversation: conversation, context: context)

        #expect(reply == nil)
        #expect(!turns.isAnyRunning)
        let messages: [ChatMessage] = context.fetchAll()
        #expect(messages.isEmpty)
    }

    @Test func rawToolCallsAreNeverShown() async throws {
        let context = try makeContext()
        let json = #"{"tool_call": {"name": "search_items", "args": {"query": "x"}}}"#
        let service = DialecticsService(provider: SteppedProvider(reply: "Look: \(json) }"), turns: ChatTurns())
        let conversation = service.startConversation(
            trigger: .userInitiated, seedItems: [], board: nil, context: context
        )
        let reply = await service.sendMessage(userText: "Hi", conversation: conversation, context: context)
        #expect(reply == nil)
        #expect(service.error(in: conversation) != nil)
    }

    @Test func savingFromChatKeepsAPieceFromAFeed() throws {
        let context = try makeContext()
        let item = Item(title: "Issue", type: .article)
        item.content = "Text"
        item.status = .inbox
        item.isFeedSuggestion = true
        context.insert(item)
        let service = DialecticsService(provider: SteppedProvider(reply: nil), turns: ChatTurns())
        let conversation = service.startConversation(
            trigger: .userInitiated, seedItems: [item], board: nil, context: context
        )
        _ = service.saveAsReflection(
            content: "A point", itemTitle: item.id.uuidString, blockType: .keyInsight,
            conversation: conversation, context: context
        )
        #expect(!item.isFeedSuggestion)
        #expect(item.status == .active)
    }

    @Test func onDeviceFirstAlsoHoldsForChat() async {
        let provider = FallbackLLMProvider(primary: SteppedProvider(reply: "Here"), fallback: GroqProvider())
        let usesNativeTools = await provider.supportsNativeTools
        #expect(!usesNativeTools)
    }
}
