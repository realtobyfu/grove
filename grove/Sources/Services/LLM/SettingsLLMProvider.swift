import Foundation

/// Follows Settings at every call: refuses while AI features are off, and asks
/// the provider that is selected now. Chat keeps its provider for as long as
/// its page is open, so the choice cannot be made once when that opens.
actor SettingsLLMProvider: LLMProvider {
    private let isEnabled: @Sendable () -> Bool
    private let current: @Sendable () -> LLMProvider
    private(set) var lastError: LLMError?

    init(isEnabled: @escaping @Sendable () -> Bool, current: @escaping @Sendable () -> LLMProvider) {
        self.isEnabled = isEnabled
        self.current = current
    }

    func complete(system: String, user: String) async -> LLMCompletionResult? {
        await ask { await $0.complete(system: system, user: user) }
    }

    func complete(system: String, user: String, service: String) async -> LLMCompletionResult? {
        await ask { await $0.complete(system: system, user: user, service: service) }
    }

    func completeChat(messages: [ChatTurn], service: String) async -> LLMCompletionResult? {
        await ask { await $0.completeChat(messages: messages, service: service) }
    }

    var supportsNativeTools: Bool {
        get async {
            guard isEnabled() else { return false }
            return await current().supportsNativeTools
        }
    }

    func completeChat(messages: [ChatTurn], tools: [LLMToolSpec], service: String) async -> LLMChatResponse? {
        await ask { await $0.completeChat(messages: messages, tools: tools, service: service) }
    }

    private func ask<Answer: Sendable>(_ call: @Sendable (LLMProvider) async -> Answer?) async -> Answer? {
        guard isEnabled() else {
            lastError = .turnedOff
            return nil
        }
        let provider = current()
        let answer = await call(provider)
        lastError = answer == nil ? await provider.lastError : nil
        return answer
    }
}
