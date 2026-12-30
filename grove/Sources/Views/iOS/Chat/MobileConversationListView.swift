import SwiftUI
import SwiftData

/// List of past Dialectics conversations with search, sorted by most recent.
/// Tap navigates to MobileChatView. New conversation button in toolbar.
struct MobileConversationListView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Conversation.updatedAt, order: .reverse) private var conversations: [Conversation]

    @State private var dialecticsService = DialecticsService()
    @State private var searchText = ""
    @State private var routedConversation: Conversation?

    /// A conversation to open once. Cleared when it has been, or every way back
    /// to this list would open it again.
    @Binding var initialConversationID: UUID?

    private var activeConversations: [Conversation] {
        conversations.filter { !$0.isArchived && $0.isSavedToHistory }
    }

    private var trimmedSearchText: String {
        searchText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var filteredConversations: [Conversation] {
        let query = trimmedSearchText
        guard !query.isEmpty else { return activeConversations }
        return activeConversations.filter {
            conversationMatchesSearch($0, query: query)
        }
    }

    var body: some View {
        Group {
            if activeConversations.isEmpty {
                emptyState
            } else {
                conversationList
            }
        }
        .background(Color.bgPrimary)
        .navigationTitle("Chat")
        .searchable(
            text: $searchText,
            prompt: "Search by title or message..."
        )
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    startNewConversation()
                } label: {
                    Image(systemName: "square.and.pencil")
                }
                .accessibilityLabel("New conversation")
            }
        }
        .onAppear {
            openInitialConversationIfNeeded()
        }
        .onChange(of: initialConversationID) { _, _ in
            openInitialConversationIfNeeded()
        }
        .onChange(of: conversations.count) { _, _ in
            openInitialConversationIfNeeded()
        }
        .navigationDestination(item: $routedConversation) { conversation in
            MobileChatView(conversation: conversation)
        }
    }

    // MARK: - Empty

    private var emptyState: some View {
        ScrollView {
            GroveEmptyState(
                title: "No conversations yet.",
                detail: "Think something through with Chat. It can search your library, highlights and reflections.",
                actionTitle: "New conversation",
                action: startNewConversation
            )
            .padding(.horizontal, LayoutDimensions.contentPaddingH)
        }
    }

    // MARK: - List

    private var conversationList: some View {
        List {
            if filteredConversations.isEmpty {
                noSearchResultsRow
            }

            ForEach(filteredConversations) { conversation in
                NavigationLink(value: conversation) {
                    conversationRow(conversation)
                }
                .swipeActions(edge: .trailing) {
                    Button(role: .destructive) {
                        deleteConversation(conversation)
                    } label: {
                        Label("Delete", systemImage: "trash")
                    }
                    .tint(Color.textTertiary)
                }
            }
            .listRowBackground(Color.bgPrimary)
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(Color.bgPrimary)
        .navigationDestination(for: Conversation.self) { conversation in
            MobileChatView(conversation: conversation)
        }
    }

    private var noSearchResultsRow: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text("No search results")
                .font(.groveBody)
                .foregroundStyle(Color.textSecondary)
            Text("No matches for \"\(trimmedSearchText)\".")
                .font(.groveBodySmall)
                .foregroundStyle(Color.textTertiary)
        }
        .padding(.vertical, Spacing.sm)
        .listRowBackground(Color.bgPrimary)
    }

    private func conversationRow(_ conversation: Conversation) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(conversation.displayTitle)
                .font(.groveListTitle)
                .foregroundStyle(Color.textPrimary)
                .lineLimit(1)

            Text(rowMeta(for: conversation))
                .font(.groveMeta)
                .foregroundStyle(Color.textMuted)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, minHeight: LayoutDimensions.minTouchTarget, alignment: .leading)
        .padding(.vertical, Spacing.xs)
    }

    /// "2h · 6 messages · Gardens": when, how long, and where, in one mono line.
    private func rowMeta(for conversation: Conversation) -> String {
        let count = conversation.visibleMessages.count
        var parts = [
            compactRelativeTime(from: conversation.updatedAt),
            count == 1 ? "1 message" : "\(count) messages",
        ]
        if let boardTitle = conversation.board?.title, !boardTitle.isEmpty {
            parts.append(boardTitle)
        }
        return parts.joined(separator: " · ")
    }

    // MARK: - Actions

    private func startNewConversation() {
        let conversation = dialecticsService.startConversation(
            trigger: .userInitiated,
            seedItems: [],
            board: nil,
            context: modelContext
        )
        routedConversation = conversation
    }

    private func deleteConversation(_ conversation: Conversation) {
        if routedConversation?.id == conversation.id {
            routedConversation = nil
        }
        DialecticsService.discardBoardProposal(forConversationID: conversation.id)
        modelContext.delete(conversation)
        try? modelContext.save()
    }

    private func conversationMatchesSearch(_ conversation: Conversation, query: String) -> Bool {
        if conversation.displayTitle.localizedStandardContains(query) {
            return true
        }
        return conversation.visibleMessages.contains { message in
            message.content.localizedStandardContains(query)
        }
    }

    private func compactRelativeTime(from date: Date) -> String {
        let elapsed = max(0, Int(Date.now.timeIntervalSince(date)))

        if elapsed < 3600 {
            let minutes = max(1, elapsed / 60)
            return "\(minutes)m"
        }

        if elapsed < 86_400 {
            let hours = elapsed / 3600
            return "\(hours)h"
        }

        if elapsed < 604_800 {
            let days = elapsed / 86_400
            return "\(days)d"
        }

        if elapsed < 2_592_000 {
            let weeks = elapsed / 604_800
            return "\(weeks)w"
        }

        if elapsed < 31_536_000 {
            let months = elapsed / 2_592_000
            return "\(months)mo"
        }

        let years = elapsed / 31_536_000
        return "\(years)y"
    }

    private func openInitialConversationIfNeeded() {
        guard let initialConversationID else { return }
        guard let conversation = conversations.first(where: { $0.id == initialConversationID }) else { return }
        self.initialConversationID = nil
        routedConversation = conversation
    }
}
