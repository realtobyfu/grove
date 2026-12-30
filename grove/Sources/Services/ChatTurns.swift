import Foundation
import Observation

/// Which conversations are waiting for a reply, and why the last one failed.
/// Shared, because a turn often runs on a different service from the one the
/// chat's view holds: Discuss starts it, and the chat opens on it.
@MainActor
@Observable
final class ChatTurns {
    static let shared = ChatTurns()

    private var running: Set<UUID> = []
    private var errors: [UUID: String] = [:]
    /// The conversation whose turn failed last.
    private var lastFailed: UUID?

    init() {}

    var isAnyRunning: Bool { !running.isEmpty }
    var latestError: String? { lastFailed.flatMap { errors[$0] } }

    func isRunning(_ conversationID: UUID) -> Bool { running.contains(conversationID) }
    func error(for conversationID: UUID) -> String? { errors[conversationID] }

    /// False when this conversation is already waiting for a reply.
    func begin(_ conversationID: UUID) -> Bool {
        guard running.insert(conversationID).inserted else { return false }
        errors[conversationID] = nil
        lastFailed = nil
        return true
    }

    func finish(_ conversationID: UUID, error: String? = nil) {
        // Forgotten meanwhile: the conversation was deleted.
        guard running.remove(conversationID) != nil, let error else { return }
        errors[conversationID] = error
        lastFailed = conversationID
    }

    func forget(_ conversationID: UUID) {
        running.remove(conversationID)
        errors[conversationID] = nil
        if lastFailed == conversationID { lastFailed = nil }
    }
}
