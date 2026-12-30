import SwiftUI
import SwiftData

/// Four native tabs for compact-width navigation. Boards live inside Library.
struct TabRootView: View {
    private struct WriteSheetSession: Identifiable {
        let id = UUID()
        let boardID: UUID?
        let prompt: String?
        let editingItem: Item?
    }

    @Environment(DeepLinkRouter.self) private var deepLinkRouter
    @Environment(\.modelContext) private var modelContext
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Query private var allItems: [Item]
    @Query(sort: Board.inOrder) private var boards: [Board]
    private struct LibraryBoardRoute: Hashable { let id: UUID }
    private struct QuestionsRoute: Hashable {}
    @State private var selectedTab: Tab = .home
    @Environment(MobileNavigationState.self) private var navigation: MobileNavigationState?
    @State private var hasRestored = false
    @State private var homePath = NavigationPath()
    @State private var followingPath = NavigationPath()
    @State private var showsQuestions = false
    @State private var libraryPath = NavigationPath()
    @State private var libraryBoardID: UUID?
    @State private var libraryFilterBoardID: UUID?
    @State private var captureLink: CaptureLink?
    /// A link that came while another was being saved. It waits its turn, so
    /// nothing typed is lost.
    @State private var nextCaptureLink: CaptureLink?
    @State private var showSearchSheet = false
    @State private var searchInitialQuery: String?
    @State private var deepLinkedConversationID: UUID?
    @State private var deepLinkedItemRoute: MobileItemRoute?
    @State private var writeSheetSession: WriteSheetSession?

    // Board suggestion state
    @State private var pendingSuggestionItemID: UUID?
    @State private var pendingSuggestion: BoardSuggestionDecision?
    @State private var showBoardSuggestion = false
    @State private var showBoardPicker = false
    @State private var suggestionDismissTask: Task<Void, Never>?

    private var currentBoardID: UUID? {
        guard selectedTab == .library else { return nil }
        return libraryBoardID ?? libraryFilterBoardID
    }

    enum Tab: Hashable {
        case home, library, newsletters, chat
    }

    /// The page on screen, in the iPad sidebar's terms.
    private var section: iPadRootView.SidebarSelection {
        switch selectedTab {
        case .home: return .home
        case .newsletters: return .newsletters
        case .chat: return .chat
        case .library:
            if let libraryBoardID { return .board(libraryBoardID) }
            return showsQuestions ? .questions : .library
        }
    }

    private var tabs: some View {
        TabView(selection: $selectedTab) {
            // MARK: - Main tabs

            SwiftUI.Tab("Today", systemImage: "sun.max", value: Tab.home) {
                NavigationStack(path: $homePath) {
                    MobileHomeView()
                        .mobileSettingsToolbar()
                }
            }

            SwiftUI.Tab("Library", systemImage: "books.vertical", value: Tab.library) {
                NavigationStack(path: $libraryPath) {
                    MobileLibraryView(
                        selectedBoard: $libraryFilterBoardID,
                        onOpenBoard: { boardID in
                            openBoard(boardID)
                        },
                        onOpenQuestions: { openQuestions() }
                    )
                    .mobileSettingsToolbar()
                        .navigationDestination(for: QuestionsRoute.self) { _ in
                            QuestionsView(
                                onOpenQuestion: { board in
                                    openBoard(board.id)
                                },
                                onOpenItem: { libraryPath.append(MobileItemRoute(id: $0.id)) }
                            )
                            // Back from a question, new notes are for no board.
                            .onAppear { libraryBoardID = nil }
                        }
                        .navigationDestination(for: LibraryBoardRoute.self) { route in
                            if let board = boards.first(where: { $0.id == route.id }) {
                                MobileBoardDetailView(board: board)
                            } else {
                                GroveEmptyState(
                                    title: "This board is gone.",
                                    detail: "It may have been deleted on another device."
                                )
                                .padding(.horizontal, LayoutDimensions.contentPaddingH)
                                .frame(maxHeight: .infinity, alignment: .top)
                                .background(Color.bgPrimary)
                            }
                        }
                }
            }

            SwiftUI.Tab("Following", systemImage: "newspaper", value: Tab.newsletters) {
                NavigationStack(path: $followingPath) {
                    // The view lives outside Views/iOS; the paper is laid
                    // down where it is mounted.
                    NewsletterInboxView()
                        .scrollContentBackground(.hidden)
                        .background(Color.bgPrimary)
                        .mobileSettingsToolbar()
                        .navigationDestination(for: MobileItemRoute.self) { route in
                            MobileItemRouteDestinationView(route: route)
                                .remembersOpenPiece(route.id, in: .newsletters)
                        }
                }
            }

            SwiftUI.Tab("Chat", systemImage: "bubble.left.and.bubble.right", value: Tab.chat) {
                NavigationStack {
                    MobileConversationListView(initialConversationID: $deepLinkedConversationID)
                        .mobileSettingsToolbar()
                }
            }

        }
    }

    var body: some View {
        tabs
        // No ⌘-number shortcuts here: ⌘1–9 mean boards (macOS, regular-width
        // iPad), and this compact layout keeps boards inside Library.
        // Board suggestion banner — slides in from top after auto-tagging
        .overlay(alignment: .top) {
            if showBoardSuggestion, let decision = pendingSuggestion {
                MobileBoardSuggestionBanner(
                    decision: decision,
                    onAccept: { acceptBoardSuggestion() },
                    onChoose: { showBoardPicker = true },
                    onDismiss: { dismissBoardSuggestion() }
                )
                .padding(.top, Spacing.md)
            }
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: showBoardSuggestion)
        .onReceive(NotificationCenter.default.publisher(for: .groveNewBoardSuggestion)) { notification in
            guard let result = BoardSuggestionMetadata.decision(from: notification) else { return }

            pendingSuggestionItemID = result.itemID
            pendingSuggestion = result.decision

            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) {
                showBoardSuggestion = true
            }

            #if os(iOS)
            let generator = UINotificationFeedbackGenerator()
            generator.notificationOccurred(.success)
            #endif

            scheduleAutoDismiss()
        }
        // Today's toolbar search posts this; the one search sheet lives here.
        .onReceive(NotificationCenter.default.publisher(for: .groveToggleSearch)) { _ in
            searchInitialQuery = nil
            showSearchSheet = true
        }
        .onReceive(NotificationCenter.default.publisher(for: .groveNewNote)) { _ in
            presentWriteSheet()
        }
        .onReceive(NotificationCenter.default.publisher(for: .groveNewNoteWithPrompt)) { notification in
            presentWriteSheet(prompt: notification.object as? String)
        }
        .onReceive(NotificationCenter.default.publisher(for: .groveStartConversationWithPrompt)) { notification in
            let payload = NotificationCenter.conversationPromptPayload(from: notification)
            startConversation(
                withPrompt: payload.prompt,
                seedItemIDs: payload.seedItemIDs,
                injectionMode: payload.injectionMode
            )
        }
        .sheet(isPresented: $showBoardPicker) {
            if let suggestion = pendingSuggestion {
                BoardPickerView(
                    boards: boards,
                    mode: .add,
                    suggestedName: suggestion.suggestedName,
                    recommendedBoardID: suggestion.recommendedBoardID,
                    alternativeBoardIDs: suggestion.alternativeBoardIDs,
                    onSelect: { board in
                        assignPendingItem(to: board)
                        dismissBoardSuggestion()
                    },
                    onCreate: { boardName in
                        createBoardFromPicker(named: boardName)
                        dismissBoardSuggestion()
                    }
                )
            }
        }
        .onChange(of: showBoardPicker) { _, isPresented in
            if !isPresented, showBoardSuggestion {
                scheduleAutoDismiss()
            }
        }
        .onChange(of: libraryPath.count) { old, count in
            if count == 0 {
                libraryBoardID = nil
                showsQuestions = false
            }
            if count < old { navigation?.openPieces[.library] = nil }
        }
        .onChange(of: homePath.count) { old, count in
            if count < old { navigation?.openPieces[.home] = nil }
        }
        .onChange(of: followingPath.count) { old, count in
            if count < old { navigation?.openPieces[.newsletters] = nil }
        }
        .onChange(of: section) { _, section in
            navigation?.section = section
        }
        .onChange(of: deepLinkRouter.selectedTab) { _, newTab in
            if let newTab {
                selectedTab = newTab
            }
        }
        .onAppear {
            restorePlace()
            consumeDeepLinkIntentIfNeeded()
        }
        .onChange(of: deepLinkRouter.routeVersion) { _, _ in
            consumeDeepLinkIntentIfNeeded()
        }
        .sheet(item: $captureLink, onDismiss: {
            captureLink = nextCaptureLink
            nextCaptureLink = nil
        }) { link in
            CaptureSheetView(link: link)
        }
        .sheet(isPresented: $showSearchSheet) {
            MobileSearchView(initialQuery: searchInitialQuery)
        }
        .sheet(item: $writeSheetSession) { session in
            NoteWriterPanelView(
                isPresented: Binding(
                    get: { writeSheetSession != nil },
                    set: { isPresented in
                        if !isPresented {
                            writeSheetSession = nil
                        }
                    }
                ),
                currentBoardID: session.boardID,
                prompt: session.prompt,
                editingItem: session.editingItem
            ) { _ in
                writeSheetSession = nil
            }
        }
        .sheet(item: $deepLinkedItemRoute) { route in
            NavigationStack {
                MobileItemRouteDestinationView(route: route)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Done") { deepLinkedItemRoute = nil }
                        }
                    }
            }
        }
    }

    // MARK: - Board Suggestion Actions

    private func acceptBoardSuggestion() {
        guard let suggestion = pendingSuggestion else {
            dismissBoardSuggestion()
            return
        }

        let suggestedName = BoardSuggestionEngine.cleanedBoardName(suggestion.suggestedName)

        let board: Board
        if suggestion.mode == .existing,
           let recommendedBoardID = suggestion.recommendedBoardID,
           let recommended = boards.first(where: { $0.id == recommendedBoardID }) {
            board = recommended
        } else if let existing = boards.first(where: {
            $0.title.localizedCaseInsensitiveCompare(suggestedName) == .orderedSame
        }) {
            board = existing
        } else {
            let newBoard = Board(title: suggestedName.isEmpty ? "General" : suggestedName)
            newBoard.sortOrder = (boards.map(\.sortOrder).max() ?? -1) + 1
            modelContext.insert(newBoard)
            board = newBoard
        }

        assignPendingItem(to: board)
        dismissBoardSuggestion()
    }

    private func createBoardFromPicker(named boardName: String) {
        let normalizedName = BoardSuggestionEngine.cleanedBoardName(boardName)
        guard !normalizedName.isEmpty else { return }

        if let existing = boards.first(where: {
            $0.title.localizedCaseInsensitiveCompare(normalizedName) == .orderedSame
        }) {
            assignPendingItem(to: existing)
        } else {
            let newBoard = Board(title: normalizedName)
            newBoard.sortOrder = (boards.map(\.sortOrder).max() ?? -1) + 1
            modelContext.insert(newBoard)
            assignPendingItem(to: newBoard)
        }
    }

    private func assignPendingItem(to board: Board) {
        guard let itemID = pendingSuggestionItemID else { return }

        let descriptor = FetchDescriptor<Item>(predicate: #Predicate { $0.id == itemID })
        guard let item = try? modelContext.fetch(descriptor).first else { return }

        BoardSuggestionMetadata.clearPendingSuggestion(on: item)
        let viewModel = ItemViewModel(modelContext: modelContext)
        viewModel.assignToBoard(item, board: board)
    }

    private func dismissBoardSuggestion() {
        suggestionDismissTask?.cancel()
        suggestionDismissTask = nil
        showBoardPicker = false

        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) {
            showBoardSuggestion = false
        }

        pendingSuggestionItemID = nil
        pendingSuggestion = nil
    }

    private func scheduleAutoDismiss() {
        suggestionDismissTask?.cancel()
        suggestionDismissTask = MainActorTaskScheduler.schedule(
            after: .seconds(AppConstants.Capture.boardSuggestionAutoDismissSeconds)
        ) {
            dismissBoardSuggestion()
        }
    }

    // MARK: - Place

    /// Opens what the iPad's wide layout had open before the window got narrow.
    private func restorePlace() {
        guard !hasRestored else { return }
        hasRestored = true
        guard let navigation else { return }

        let section = navigation.section
        let piece = navigation.takeOpenPiece().map { MobileItemRoute(id: $0) }
        selectedTab = section.tab

        switch section {
        case .home:
            if let piece { homePath.append(piece) }
        case .newsletters:
            if let piece { followingPath.append(piece) }
        case .library, .questions, .board:
            if section == .questions { openQuestions() }
            if case .board(let boardID) = section { openBoard(boardID) }
            if let piece { libraryPath.append(piece) }
        case .chat:
            deepLinkedConversationID = navigation.openChatID
        }
    }

    private func openQuestions() {
        showsQuestions = true
        libraryPath.append(QuestionsRoute())
    }

    private func openBoard(_ boardID: UUID) {
        libraryBoardID = boardID
        libraryPath.append(LibraryBoardRoute(id: boardID))
    }

    // MARK: - Deep Links

    /// A sheet left open would hide the page the link opens.
    private func closeOpenedSheets() {
        deepLinkedItemRoute = nil
        showSearchSheet = false
    }

    private func consumeDeepLinkIntentIfNeeded() {
        guard let intent = deepLinkRouter.consumeRouteIntent() else { return }

        switch intent {
        case .item(let itemID):
            selectedTab = .home
            showSearchSheet = false
            deepLinkedItemRoute = MobileItemRoute(id: itemID)

        case .board(let boardID):
            selectedTab = .library
            closeOpenedSheets()
            libraryPath = NavigationPath()
            // An unknown board gets the page that says it is gone.
            openBoard(boardID)

        case .chat(let conversationID):
            selectedTab = .chat
            closeOpenedSheets()
            deepLinkedConversationID = conversationID

        case .capture(let link):
            if captureLink == nil {
                selectedTab = .home
                captureLink = link
            } else {
                nextCaptureLink = link
            }

        case .search(let query):
            selectedTab = .library
            deepLinkedItemRoute = nil
            searchInitialQuery = query
            showSearchSheet = true
        }
    }

    private func presentWriteSheet(prompt: String? = nil, editingItem: Item? = nil) {
        let trimmedPrompt = prompt?.trimmingCharacters(in: .whitespacesAndNewlines)
        writeSheetSession = WriteSheetSession(
            boardID: currentBoardID,
            prompt: trimmedPrompt?.isEmpty == false ? trimmedPrompt : nil,
            editingItem: editingItem
        )
    }

    private func startConversation(
        withPrompt prompt: String,
        seedItemIDs: [UUID] = [],
        injectionMode: ConversationPromptInjectionMode = .asAssistantGreeting
    ) {
        let service = DialecticsService()
        let seedItems = allItems.filter { seedItemIDs.contains($0.id) }
        let conversation = service.startConversation(
            trigger: .userInitiated,
            seedItems: seedItems,
            board: currentBoardID.flatMap { boardID in
                boards.first(where: { $0.id == boardID })
            },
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
                let systemMessage = ChatMessage(
                    role: .system,
                    content: trimmedPrompt,
                    position: conversation.nextPosition
                )
                systemMessage.conversation = conversation
                conversation.messages.append(systemMessage)
                modelContext.insert(systemMessage)
                conversation.updatedAt = .now
                try? modelContext.save()
            case .asAssistantGreeting:
                let assistantMessage = ChatMessage(
                    role: .assistant,
                    content: trimmedPrompt,
                    position: conversation.nextPosition
                )
                assistantMessage.conversation = conversation
                conversation.messages.append(assistantMessage)
                modelContext.insert(assistantMessage)
                conversation.updatedAt = .now
                try? modelContext.save()
            }
        }

        selectedTab = .chat
        deepLinkedConversationID = conversation.id
    }
}
