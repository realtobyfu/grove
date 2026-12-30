import SwiftUI
import SwiftData

// MARK: - Content View Event Handlers

struct ContentViewEventHandlers: ViewModifier {
    @Bindable var viewModel: ContentViewModel
    let searchScopeBoard: Board?
    let boards: [Board]
    let modelContext: ModelContext

    func body(content: Content) -> some View {
        content
            .onChange(of: viewModel.selection) {
                viewModel.selectedItem = nil
                viewModel.openedItem = nil
                viewModel.inspectorUserOverride = nil
            }
            .modifier(ContentViewNotificationHandlers(
                viewModel: viewModel,
                searchScopeBoard: searchScopeBoard,
                boards: boards,
                modelContext: modelContext
            ))
    }
}

struct ContentViewNotificationHandlers: ViewModifier {
    @Bindable var viewModel: ContentViewModel
    let searchScopeBoard: Board?
    let boards: [Board]
    let modelContext: ModelContext

    func body(content: Content) -> some View {
        let step1 = content
            .onReceive(NotificationCenter.default.publisher(for: .groveNewNote)) { _ in
                viewModel.openWritePanel()
            }
            .onReceive(NotificationCenter.default.publisher(for: .groveNewNoteWithPrompt)) { notification in
                viewModel.openWritePanel(prompt: notification.object as? String)
            }
            .onReceive(NotificationCenter.default.publisher(for: .groveToggleSearch)) { notification in
                guard !viewModel.captureHasDraft else { return }
                // ⌘F looks in the open article. The sidebar's row always
                // means the library.
                let isFromSidebar = notification.object as? String == SidebarView.searchSender
                if viewModel.isArticleWebViewActive, !isFromSidebar {
                    NotificationCenter.default.post(name: .groveFindInArticle, object: nil)
                } else {
                    withAnimation(.easeOut(duration: 0.2)) {
                        if !viewModel.showSearch { viewModel.showCaptureOverlay = false }
                        viewModel.showSearch.toggle()
                    }
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: .groveToggleSidebar)) { _ in
                viewModel.toggleSidebar()
            }
            .onReceive(NotificationCenter.default.publisher(for: .groveToggleInspector)) { _ in
                viewModel.toggleInspector()
            }
            .onReceive(NotificationCenter.default.publisher(for: .groveCaptureBar)) { _ in
                guard !viewModel.captureHasDraft else { return }
                withAnimation(.easeOut(duration: 0.2)) {
                    if !viewModel.showCaptureOverlay { viewModel.showSearch = false }
                    viewModel.showCaptureOverlay.toggle()
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: .groveGoToHome)) { _ in
                viewModel.show(.home)
            }
            .onReceive(NotificationCenter.default.publisher(for: .groveGoToBoard)) { notification in
                // The sidebar's numbering: questions have their own page.
                let listed = boards.filter { !$0.isQuestion }
                if let index = notification.object as? Int, index >= 1, index <= listed.count {
                    viewModel.show(.board(listed[index - 1].id))
                }
            }
        let step2 = step1
            .onOpenURL { url in openLink(url) }
            // Links go to the window that is already open, not to a new one.
            .handlesExternalEvents(preferring: ["*"], allowing: ["*"])
            .onChange(of: viewModel.showCaptureOverlay) { _, isShown in
                if !isShown {
                    viewModel.captureLink = nil
                    viewModel.captureHasDraft = false
                }
            }
            .onChange(of: viewModel.showSearch) { _, isShown in
                if !isShown { viewModel.searchPrefill = nil }
            }
            .alert("Not in this library", isPresented: $viewModel.linkNotFound) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("The link points to something that was deleted, or that has not synced to this Mac yet.")
            }
        return step2
            .onReceive(NotificationCenter.default.publisher(for: .groveExportItem)) { _ in
                let item = viewModel.selectedItem ?? viewModel.openedItem
                // Deferred a turn: NSSavePanel.runModal() spins a nested run
                // loop, which must not be entered from inside notification
                // delivery mid-SwiftUI-update.
                Task { @MainActor in
                    if let item {
                        ItemExportAction.exportAsMarkdown(item)
                    } else {
                        ItemExportAction.presentNothingSelected()
                    }
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: .groveItemWillDelete)) { notification in
                guard let id = NotificationCenter.itemWillDeleteID(from: notification) else { return }
                clearPresentationState(forDeletedItemID: id)
            }
            .onReceive(NotificationCenter.default.publisher(for: .groveOpenItem)) { notification in
                guard let id = notification.object as? UUID else { return }
                openItem(id: id)
            }
            .onReceive(NotificationCenter.default.publisher(for: .groveToggleChat)) { _ in
                viewModel.toggleChatPanel()
            }
            .onReceive(NotificationCenter.default.publisher(for: .groveStartConversationWithPrompt)) { notification in
                let payload = NotificationCenter.conversationPromptPayload(from: notification)
                startConversation(
                    withPrompt: payload.prompt,
                    seedItemIDs: payload.seedItemIDs,
                    injectionMode: payload.injectionMode
                )
            }
            .onReceive(NotificationCenter.default.publisher(for: .groveDiscussItem)) { notification in
                guard let payload = NotificationCenter.discussItemPayload(from: notification) else { return }
                startDiscussion(item: payload.item)
            }
            .onReceive(NotificationCenter.default.publisher(for: .groveEnterFocusMode)) { _ in
                viewModel.enterFocusMode()
            }
            .onReceive(NotificationCenter.default.publisher(for: .groveExitFocusMode)) { _ in
                // Writing is done, reading is not: the window comes back the
                // way it was when the piece closes.
                guard viewModel.openedItem == nil else { return }
                viewModel.exitFocusMode()
            }
            .onAppear {
                guard viewModel.readLaterScheduler == nil else { return }
                let scheduler = ReadLaterRestoreScheduler(modelContext: modelContext)
                scheduler.start()
                viewModel.readLaterScheduler = scheduler
            }
            .onDisappear {
                viewModel.readLaterScheduler?.stop()
                viewModel.readLaterScheduler = nil
            }
    }

    /// Drop every reference to an item that is about to be deleted.
    ///
    /// `writePanelEditItem` is the load-bearing one: opening a note nils
    /// `openedItem` right after handing the item to the write panel, so an
    /// id-match against `openedItem` alone never fires and the panel would keep
    /// rendering — and on dismiss, keep saving into — a deleted model.
    private func clearPresentationState(forDeletedItemID id: UUID) {
        if viewModel.writePanelEditItem?.id == id {
            viewModel.writePanelEditItem = nil
            viewModel.showWritePanel = false
        }
        if viewModel.selectedItem?.id == id {
            viewModel.selectedItem = nil
        }
        if viewModel.openedItem?.id == id {
            viewModel.openedItem = nil
        }
    }

    /// Follow a grove:// link. It only opens things: a capture link fills in
    /// the card and leaves saving to the user.
    private func openLink(_ url: URL) {
        // Any of these would close the card, and the words on it would be lost.
        guard !viewModel.captureHasDraft else { return }
        let router = DeepLinkRouter()
        guard router.handle(url), let intent = router.consumeRouteIntent() else { return }

        switch intent {
        case .item(let id):
            let all: [Item] = modelContext.fetchAll()
            guard all.contains(where: { $0.id == id }) else { viewModel.linkNotFound = true; return }
            viewModel.showSearch = false
            openItem(id: id)

        case .board(let id):
            guard boards.contains(where: { $0.id == id }) else { viewModel.linkNotFound = true; return }
            viewModel.showSearch = false
            viewModel.showCaptureOverlay = false
            // The selection may already be this board, with a piece open on it.
            viewModel.openedItem = nil
            viewModel.selection = .board(id)

        case .chat(let id):
            let all: [Conversation] = modelContext.fetchAll()
            guard let conversation = all.first(where: { $0.id == id }) else { viewModel.linkNotFound = true; return }
            viewModel.showSearch = false
            viewModel.showCaptureOverlay = false
            viewModel.selectedConversation = conversation
            withAnimation(RightRailMetrics.widthChange) { viewModel.showChatPanel = true }

        case .capture(let link):
            viewModel.showSearch = false
            viewModel.captureLink = link
            viewModel.showCaptureOverlay = true

        case .search(let query):
            viewModel.showCaptureOverlay = false
            viewModel.searchPrefill = query
            viewModel.showSearch = true
        }
    }

    /// Open an item by id — the app-wide answer to "show me that one".
    /// Used by the capture bar when a paste turns out to be a duplicate.
    private func openItem(id: UUID) {
        let allItems: [Item] = modelContext.fetchAll()
        guard let item = allItems.first(where: { $0.id == id }) else { return }
        viewModel.showCaptureOverlay = false
        viewModel.selectedItem = item
        viewModel.openedItem = item
    }

    private func startConversation(
        withPrompt prompt: String,
        seedItemIDs: [UUID] = [],
        injectionMode: ConversationPromptInjectionMode = .asUserMessage
    ) {
        var seedItems: [Item] = []
        if !seedItemIDs.isEmpty {
            let all: [Item] = modelContext.fetchAll()
            seedItems = all.filter { seedItemIDs.contains($0.id) }
        }
        let service = DialecticsService()
        let conversation = service.startConversation(
            trigger: .userInitiated,
            seedItems: seedItems,
            board: nil,
            context: modelContext
        )

        let trimmedPrompt = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedPrompt.isEmpty {
            switch injectionMode {
            case .asUserMessage:
                Task { @MainActor in
                    _ = await service.sendMessage(
                        userText: trimmedPrompt,
                        conversation: conversation,
                        context: modelContext
                    )
                }
            case .asSystemPrompt:
                let systemPromptMsg = ChatMessage(
                    role: .system,
                    content: trimmedPrompt,
                    position: conversation.nextPosition
                )
                systemPromptMsg.conversation = conversation
                conversation.messages.append(systemPromptMsg)
                modelContext.insert(systemPromptMsg)
                conversation.updatedAt = .now
                try? modelContext.save()
            case .asAssistantGreeting:
                let greetingMsg = ChatMessage(
                    role: .assistant,
                    content: trimmedPrompt,
                    position: conversation.nextPosition
                )
                greetingMsg.conversation = conversation
                conversation.messages.append(greetingMsg)
                modelContext.insert(greetingMsg)
                conversation.updatedAt = .now
                try? modelContext.save()
            }
        }

        viewModel.selectedConversation = conversation
        withAnimation(RightRailMetrics.widthChange) { viewModel.showChatPanel = true }
    }

    private func startDiscussion(item: Item) {
        let service = DialecticsService()
        withAnimation(RightRailMetrics.widthChange) { viewModel.showChatPanel = true }
        Task { @MainActor in
            // Shown at once; the opening words follow.
            _ = await service.startDiscussion(item: item, context: modelContext) { conversation in
                viewModel.selectedConversation = conversation
            }
        }
    }

}
