import SwiftUI
import SwiftData

/// Shared iPad selection state for views that can either highlight or open items.
@Observable
final class iPadReaderCoordinator {
    var openedItem: Item?
    var selectedItem: Item?
}

/// iPad layout: sidebar navigation on the left and a single stacked workspace on the right.
struct iPadRootView: View {
    private struct WriteSheetSession: Identifiable {
        let id = UUID()
        let boardID: UUID?
        let prompt: String?
        let editingItem: Item?
    }

    @Environment(\.modelContext) private var modelContext
    @Environment(DeepLinkRouter.self) private var deepLinkRouter
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Query(sort: Board.inOrder) private var boards: [Board]
    @Query private var allItems: [Item]

    private enum DetailRoute: Hashable {
        case item(UUID)
    }

    enum SidebarSelection: Hashable {
        case home
        case questions
        case library
        case newsletters
        case board(UUID)
        case chat

        var sceneStorageValue: String {
            switch self {
            case .home: "home"
            case .questions: "questions"
            case .library: "library"
            case .newsletters: "newsletters"
            case .board(let id): "board:\(id.uuidString)"
            case .chat: "chat"
            }
        }

        init?(sceneStorageValue: String) {
            if sceneStorageValue == "home" { self = .home }
            else if sceneStorageValue == "inbox" { self = .home }
            else if sceneStorageValue == "questions" { self = .questions }
            else if sceneStorageValue == "library" { self = .library }
            else if sceneStorageValue == "newsletters" { self = .newsletters }
            else if sceneStorageValue == "chat" { self = .chat }
            else if sceneStorageValue == "settings" { self = .home }
            else if sceneStorageValue.hasPrefix("board:"),
                    let uuid = UUID(uuidString: String(sceneStorageValue.dropFirst(6))) {
                self = .board(uuid)
            } else {
                return nil
            }
        }
    }

    @Environment(MobileNavigationState.self) private var navigation: MobileNavigationState?
    @State private var hasRestored = false
    @State private var sidebarSelection: SidebarSelection? = .home
    @State private var splitViewVisibility: NavigationSplitViewVisibility = .doubleColumn
    /// Shows the capture sheet. An empty link is a plain capture.
    @State private var captureLink: CaptureLink?
    /// A link that came while another was being saved. It waits its turn, so
    /// nothing typed is lost.
    @State private var nextCaptureLink: CaptureLink?
    @State private var showSearchSheet = false
    @State private var searchInitialQuery: String?
    /// A search result waiting for the search sheet to close before it opens.
    @State private var pendingSearchResultItem: Item?
    /// A board result waiting for the search sheet to close; it becomes the
    /// sidebar selection rather than a pushed view inside the sheet.
    @State private var pendingSearchResultBoardID: UUID?
    @State private var deepLinkedConversationID: UUID?
    @State private var readerCoordinator = iPadReaderCoordinator()
    @State private var detailPath = NavigationPath()
    @State private var pendingDetailRoute: DetailRoute?
    @State private var writeSheetSession: WriteSheetSession?

    // Board suggestion state (same behavior as TabRootView).
    @State private var pendingSuggestionItemID: UUID?
    @State private var pendingSuggestion: BoardSuggestionDecision?
    @State private var showBoardSuggestion = false
    @State private var showBoardPicker = false
    @State private var showNewBoardSheet = false
    @State private var boardToEdit: Board?
    @State private var boardToDelete: Board?
    @State private var boardToExport: Board?
    @State private var suggestionDismissTask: Task<Void, Never>?

    private var inboxCount: Int {
        allItems.filter { $0.status == .inbox && !$0.isFeedSuggestion }.count
    }

    private var boardViewModel: BoardViewModel {
        BoardViewModel(modelContext: modelContext)
    }

    private var currentBoardID: UUID? {
        guard case .board(let boardID) = sidebarSelection else { return nil }
        return boardID
    }

    private var selectedItemBinding: Binding<Item?> {
        Binding(
            get: { readerCoordinator.selectedItem },
            set: { readerCoordinator.selectedItem = $0 }
        )
    }

    private var openedItemBinding: Binding<Item?> {
        Binding(
            get: { readerCoordinator.openedItem },
            set: { readerCoordinator.openedItem = $0 }
        )
    }

    private var columns: some View {
        NavigationSplitView(columnVisibility: $splitViewVisibility) {
            sidebar
        } detail: {
            NavigationStack(path: $detailPath) {
                primaryContent
                    // Inside the stack: outside it, `detailPath` finds no page.
                    .navigationDestination(for: DetailRoute.self) { route in
                        detailDestination(for: route)
                    }
                    // Today's toolbar search posts this; the search sheet lives here.
                    .onReceive(NotificationCenter.default.publisher(for: .groveToggleSearch)) { _ in
                        searchInitialQuery = nil
                        showSearchSheet = true
                    }
            }
            .environment(readerCoordinator)
        }
        .navigationSplitViewStyle(.balanced)
    }

    /// Apart from `columns`, so the type checker meets two shorter chains.
    var body: some View {
        columns
        .background { navigationShortcuts }
        // The iOS roots own the reader bindings, so they — not the macOS-only
        // ContentViewHandlers — must drop a deleted item before the next
        // body pass reads its properties.
        .onReceive(NotificationCenter.default.publisher(for: .groveItemWillDelete)) { note in
            guard let id = NotificationCenter.itemWillDeleteID(from: note) else { return }
            if readerCoordinator.openedItem?.id == id { readerCoordinator.openedItem = nil }
            if readerCoordinator.selectedItem?.id == id { readerCoordinator.selectedItem = nil }
        }
        .onReceive(NotificationCenter.default.publisher(for: .groveOpenItem)) { note in
            guard let id = note.object as? UUID,
                  let item = allItems.first(where: { $0.id == id }) else { return }
            readerCoordinator.openedItem = item
            readerCoordinator.selectedItem = item
        }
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
        .onAppear {
            restorePlace()
            consumeDeepLinkIntentIfNeeded()
        }
        .onChange(of: detailPath.count) { _, count in
            if count == 0 { navigation?.openPieces = [:] }
        }
        .onChange(of: sidebarSelection?.sceneStorageValue) { _, _ in
            navigation?.section = sidebarSelection ?? .home
            navigation?.openPieces = [:]
            navigation?.openChatID = nil
            detailPath = NavigationPath()
            readerCoordinator.selectedItem = nil
            readerCoordinator.openedItem = nil

            guard let pendingDetailRoute else { return }
            detailPath.append(pendingDetailRoute)
            self.pendingDetailRoute = nil
        }
        .onChange(of: readerCoordinator.openedItem?.id) { _, _ in
            guard let item = readerCoordinator.openedItem else { return }
            readerCoordinator.selectedItem = item
            readerCoordinator.openedItem = nil
            if item.type == .note {
                presentWriteSheet(editingItem: item)
            } else {
                showItemReader(for: item)
            }
        }
        // The route alone decides what the sidebar shows. The router's tab is
        // for the iPhone: a board is a page of its own here, not in Library.
        .onChange(of: deepLinkRouter.routeVersion) { _, _ in
            consumeDeepLinkIntentIfNeeded()
        }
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
        .sheet(isPresented: $showNewBoardSheet) {
            BoardEditorSheet(
                onSave: { title, icon, color in
                    boardViewModel.createBoard(title: title, icon: icon, color: color)
                }
            )
        }
        .sheet(item: $boardToEdit) { board in
            BoardEditorSheet(
                board: board,
                onSave: { title, icon, color in
                    boardViewModel.updateBoard(board, title: title, icon: icon, color: color)
                }
            )
        }
        .modifier(BoardDeletion(board: $boardToDelete, onDelete: deleteBoard))
        .sheet(item: $captureLink, onDismiss: {
            captureLink = nextCaptureLink
            nextCaptureLink = nil
        }) { link in
            CaptureSheetView(link: link)
        }
        .sheet(isPresented: $showSearchSheet, onDismiss: openPendingSearchResult) {
            // A result opens in the detail column, the one reader at regular
            // width, once the sheet has gone.
            MobileSearchView(
                initialQuery: searchInitialQuery,
                onOpenItem: { item in
                    pendingSearchResultItem = item
                },
                onOpenBoard: { board in
                    pendingSearchResultBoardID = board.id
                }
            )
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
            ) { note in
                readerCoordinator.selectedItem = note
                writeSheetSession = nil
            }
        }
    }

    // MARK: - Sidebar

    private var sidebar: some View {
        List(selection: $sidebarSelection) {
            Section {
                Label("Today", systemImage: "sun.max")
                    // Mono ink page-number count, never a tinted system badge.
                    .badge(
                        inboxCount > 0
                            ? Text("\(inboxCount)")
                                .font(.groveMeta)
                                .foregroundStyle(Color.textSecondary)
                            : nil
                    )
                    .tag(SidebarSelection.home)

                Label("Questions", systemImage: "questionmark.circle")
                    .tag(SidebarSelection.questions)

                Label("Library", systemImage: "books.vertical")
                    .tag(SidebarSelection.library)

                Label("Following", systemImage: "newspaper")
                    .tag(SidebarSelection.newsletters)
            }

            Section {
                ForEach(boards.filter { !$0.isQuestion }) { board in
                    Label {
                        Text(board.title)
                    } icon: {
                        // Only a board that was given a colour overrides the
                        // sidebar's own icon ink.
                        if let tint = board.iconTint {
                            Image(systemName: board.icon ?? "folder")
                                .foregroundStyle(tint)
                        } else {
                            Image(systemName: board.icon ?? "folder")
                        }
                    }
                        #if os(iOS)
                        .padding(.leading, Spacing.md)
                        #endif
                        .tag(SidebarSelection.board(board.id))
                        .contextMenu {
                            Button("Edit Board...") {
                                boardToEdit = board
                            }
                            BoardExportMenuItems(board: board) { boardToExport = board }
                                .labelStyle(.titleOnly)
                            Divider()
                            Button("Delete Board...", role: .destructive) {
                                boardToDelete = board
                            }
                        }
                }
            } header: {
                HStack(spacing: Spacing.sm) {
                    Text("Boards")
                        .sectionHeaderStyle()

                    Spacer()

                    Button {
                        showNewBoardSheet = true
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(Color.textMuted)
                            .frame(
                                width: LayoutDimensions.minTouchTarget,
                                height: LayoutDimensions.minTouchTarget
                            )
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("New board")
                    .accessibilityHint("Create a board in the sidebar list.")
                }
                .contextMenu {
                    Button("New Board...") {
                        showNewBoardSheet = true
                    }
                }
            }

            Section {
                Label("Chat", systemImage: "bubble.left.and.bubble.right")
                    .tag(SidebarSelection.chat)
            }

        }
        .navigationTitle("Grove")
        .exportsDraft(of: $boardToExport)
        .mobileSettingsToolbar()
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    captureLink = CaptureLink()
                } label: {
                    Image(systemName: "square.and.pencil")
                }
                .accessibilityLabel("Add a link or note")
                .keyboardShortcut("n", modifiers: .command)
            }
        }
    }

    // MARK: - Keyboard

    /// The Mac's Navigate map: ⌘0 opens Today, ⌘1–9 open boards 1–9 in
    /// sidebar order. Only this regular-width root registers them; the
    /// compact TabView fallback has no number shortcuts.
    private var navigationShortcuts: some View {
        VStack {
            Button("Go to Today") { show(.home) }
                .keyboardShortcut("0", modifiers: .command)

            ForEach(Array(boards.filter { !$0.isQuestion }.prefix(9).enumerated()), id: \.element.id) { index, board in
                Button("Go to \(board.title)") { show(.board(board.id)) }
                    .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")), modifiers: .command)
            }
        }
        .frame(width: 0, height: 0)
        .opacity(0)
        .allowsHitTesting(false)
    }

    /// Shows a page. Choosing the page that is already selected leaves the piece
    /// open on top of it, which setting the selection alone would not do.
    private func show(_ page: SidebarSelection) {
        if sidebarSelection == page { detailPath = NavigationPath() }
        sidebarSelection = page
    }

    // MARK: - Primary Content

    @ViewBuilder
    private var primaryContent: some View {
        switch sidebarSelection {
        case .home, .none:
            MobileHomeView(onOpenItem: { item in
                openItemInPreferredContext(item)
            })
        case .questions:
            QuestionsView(
                onOpenQuestion: { sidebarSelection = .board($0.id) },
                onOpenItem: { openItemInPreferredContext($0) }
            )
        case .library:
            MobileLibraryView(onOpenItem: { item in
                openItemInPreferredContext(item)
            })
        case .newsletters:
            // The view lives outside Views/iOS; the paper is laid down here.
            NewsletterInboxView(onOpenItem: { item in
                openItemInPreferredContext(item)
            })
            .scrollContentBackground(.hidden)
            .background(Color.bgPrimary)
        case .board(let boardID):
            if let board = boards.first(where: { $0.id == boardID }) {
                MobileBoardDetailView(
                    board: board,
                    onOpenItem: { item in
                        openItemInPreferredContext(item)
                    },
                    selectedItem: selectedItemBinding,
                    openedItem: openedItemBinding,
                    onDelete: { boardToDelete = board }
                )
            } else {
                GroveEmptyState(
                    title: "This board is gone.",
                    detail: "It may have been deleted on another device."
                )
                .padding(.horizontal, LayoutDimensions.contentPaddingH)
                .frame(maxHeight: .infinity, alignment: .top)
                .background(Color.bgPrimary)
            }
        case .chat:
            MobileConversationListView(initialConversationID: $deepLinkedConversationID)
        }
    }

    @ViewBuilder
    private func detailDestination(for route: DetailRoute) -> some View {
        switch route {
        case .item(let itemID):
            if let item = fetchItem(id: itemID) {
                // Keyed by item: a connection swaps the route in place, and the
                // next item must not inherit this one's reader state.
                IPadItemReaderHostView(item: item) { linkedItem in
                    openItemInPreferredContext(linkedItem)
                }
                // Inside the identity, so that a swapped route is remembered too.
                .remembersOpenPiece(itemID, in: sidebarSelection?.tab ?? .home)
                .id(item.id)
            } else {
                GroveEmptyState(
                    title: "This item is gone.",
                    detail: "It may have been deleted on another device."
                )
                .padding(.horizontal, LayoutDimensions.contentPaddingH)
                .frame(maxHeight: .infinity, alignment: .top)
                .background(Color.bgPrimary)
            }
        }
    }

    // MARK: - Place

    /// Opens what the narrow layout had open before the window got wide.
    private func restorePlace() {
        guard !hasRestored else { return }
        hasRestored = true
        guard let navigation else { return }

        let section = navigation.section
        if section == .chat { deepLinkedConversationID = navigation.openChatID }
        // A note opens in a sheet here, so only its page is kept.
        let piece = navigation.takeOpenPiece().flatMap { fetchItem(id: $0) }
        let route = piece.flatMap { $0.type == .note ? nil : DetailRoute.item($0.id) }

        if sidebarSelection == section {
            if let route { detailPath.append(route) }
        } else {
            // Choosing a page clears the path, and then opens this.
            pendingDetailRoute = route
            sidebarSelection = section
        }
    }

    /// Leaves the board's page first, so that it is not drawn once it is gone.
    private func deleteBoard(_ board: Board) {
        if currentBoardID == board.id {
            show(board.isQuestion ? .questions : .home)
        }
        boardViewModel.deleteBoard(board)
    }

    // MARK: - Deep Links

    private func consumeDeepLinkIntentIfNeeded() {
        guard let intent = deepLinkRouter.consumeRouteIntent() else { return }

        switch intent {
        case .item(let itemID):
            showSearchSheet = false
            guard let item = fetchItem(id: itemID) else {
                // Its page says that the item is gone.
                detailPath = NavigationPath()
                detailPath.append(DetailRoute.item(itemID))
                return
            }
            openItemInPreferredContext(item)

        case .board(let boardID):
            showSearchSheet = false
            show(.board(boardID))

        case .chat(let conversationID):
            showSearchSheet = false
            show(.chat)
            deepLinkedConversationID = conversationID

        case .capture(let link):
            if captureLink == nil { captureLink = link } else { nextCaptureLink = link }

        case .search(let query):
            sidebarSelection = .library
            searchInitialQuery = query
            showSearchSheet = true
        }
    }

    /// The sidebar lists' path: the coordinator opens it in the detail column.
    private func openPendingSearchResult() {
        if let boardID = pendingSearchResultBoardID {
            pendingSearchResultBoardID = nil
            show(.board(boardID))
            return
        }
        guard let item = pendingSearchResultItem else { return }
        pendingSearchResultItem = nil
        readerCoordinator.selectedItem = item
        readerCoordinator.openedItem = item
    }

    private func openItemInPreferredContext(_ item: Item) {
        readerCoordinator.selectedItem = item

        if item.type == .note {
            presentWriteSheet(editingItem: item)
            return
        }

        let destinationSelection = detailHostingSelection(for: item)
        if sidebarSelection == destinationSelection {
            showItemReader(for: item)
        } else {
            pendingDetailRoute = .item(item.id)
            sidebarSelection = destinationSelection
        }
    }

    private func preferredSidebarSelection(for item: Item) -> SidebarSelection {
        if let board = boards.first(where: { board in
            item.boards.contains(where: { $0.id == board.id })
        }) {
            return .board(board.id)
        }

        return .library
    }

    private func detailHostingSelection(for item: Item) -> SidebarSelection {
        switch sidebarSelection {
        case .home?, .questions?, .library?, .newsletters?:
            return sidebarSelection ?? preferredSidebarSelection(for: item)
        case .board(let boardID)? where item.boards.contains(where: { $0.id == boardID }):
            return .board(boardID)
        default:
            return preferredSidebarSelection(for: item)
        }
    }

    private func showItemReader(for item: Item) {
        detailPath = NavigationPath()
        detailPath.append(DetailRoute.item(item.id))
    }

    private func presentWriteSheet(prompt: String? = nil, editingItem: Item? = nil) {
        let trimmedPrompt = prompt?.trimmingCharacters(in: .whitespacesAndNewlines)
        // The sheet lies over the open piece, which is still there afterwards.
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

        detailPath = NavigationPath()
        sidebarSelection = .chat
        deepLinkedConversationID = conversation.id
    }

    private func fetchItem(id: UUID) -> Item? {
        let descriptor = FetchDescriptor<Item>(predicate: #Predicate { $0.id == id })
        return try? modelContext.fetch(descriptor).first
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
}

/// The Mac sidebar's question before a board is deleted.
private struct BoardDeletion: ViewModifier {
    @Binding var board: Board?
    let onDelete: @MainActor (Board) -> Void

    func body(content: Content) -> some View {
        content.alert(
            "Delete Board",
            isPresented: Binding(
                get: { board != nil },
                set: { if !$0 { board = nil } }
            ),
            presenting: board
        ) { board in
            Button("Cancel", role: .cancel) {}
            Button("Delete", role: .destructive) { onDelete(board) }
        } message: { board in
            Text("Are you sure you want to delete \"\(board.title)\"? Items in this board will not be deleted.")
        }
    }
}
