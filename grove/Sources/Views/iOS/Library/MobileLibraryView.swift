import SwiftUI
import SwiftData

/// Library view for iOS — shows all items with board filter chips,
/// mirroring the macOS LibraryView pattern.
struct MobileLibraryView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(iPadReaderCoordinator.self) private var readerCoordinator: iPadReaderCoordinator?
    @Query(sort: \Item.updatedAt, order: .reverse) private var allItems: [Item]
    @Query(sort: Board.inOrder) private var boards: [Board]

    @State private var searchText: String = ""
    @State private var localSelectedBoardID: UUID?
    @State private var showNewBoardSheet = false
    @State private var showCaptureSheet = false
    @State private var finishing: Item?
    /// A piece opened from the finish sheet, pushed where no pane is there to
    /// open it in.
    @State private var nearbyItem: Item?

    var onOpenItem: ((Item) -> Void)? = nil
    var selectedItem: Binding<Item?>? = nil
    var openedItem: Binding<Item?>? = nil
    var selectedBoard: Binding<UUID?>? = nil
    /// Pushes the board's detail page. Without it the board header is hidden.
    var onOpenBoard: ((UUID) -> Void)? = nil
    /// Pushes the Questions page. The iPad has it in the sidebar instead.
    var onOpenQuestions: (() -> Void)? = nil

    private var selectedBoardID: UUID? {
        get {
            if let selectedBoard { return selectedBoard.wrappedValue }
            return localSelectedBoardID
        }
        nonmutating set {
            if let selectedBoard { selectedBoard.wrappedValue = newValue }
            else { localSelectedBoardID = newValue }
        }
    }

    // MARK: - Computed

    private var selectedBoardModel: Board? {
        guard let selectedBoardID else { return nil }
        return boards.first(where: { $0.id == selectedBoardID })
    }

    /// Items scoped to the board filter (if any), before text search
    private var boardFilteredItems: [Item] {
        guard let boardID = selectedBoardID,
              let board = boards.first(where: { $0.id == boardID }) else {
            // Unkept newsletter issues live in the Newsletters tab, not here.
            return allItems.filter {
                ($0.status == .active || $0.status == .inbox) && !$0.isFeedSuggestion
            }
        }
        return board.items
            .filter { $0.status != .archived }
            .sorted { $0.updatedAt > $1.updatedAt }
    }

    /// Nothing the user saved. Unkept issues from feeds do not count: the list
    /// leaves them out, and would be a blank page.
    private var isLibraryEmpty: Bool {
        !allItems.contains { $0.status != .dismissed && !$0.isFeedSuggestion }
    }

    /// Final displayed items after text search
    private var displayedItems: [Item] {
        let trimmed = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return boardFilteredItems }
        return boardFilteredItems.filter {
            $0.title.localizedCaseInsensitiveContains(trimmed)
        }
    }

    var body: some View {
        Group {
            // With a board there are chips to show, so a new one is not hidden.
            if isLibraryEmpty && boards.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    // A question can come before anything is saved for it.
                    if let onOpenQuestions {
                        questionsRow(onOpen: onOpenQuestions)
                    }
                    GroveEmptyState(
                        title: "Nothing saved yet.",
                        detail: "Links and notes you save will be kept here.",
                        actionTitle: "Add link or note",
                        action: { showCaptureSheet = true }
                    )
                }
                .padding(.horizontal, LayoutDimensions.contentPaddingH)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            } else {
                itemList
            }
        }
        .background(Color.bgPrimary)
        .finishReadingSheet(item: $finishing, onOpenItem: open)
        .navigationDestination(item: $nearbyItem) { item in
            MobileItemRouteDestinationView(route: MobileItemRoute(id: item.id))
        }
        // On every state of the page: Questions can open a piece from an empty one.
        .navigationDestination(for: MobileItemRoute.self) { route in
            MobileItemRouteDestinationView(route: route)
                .remembersOpenPiece(route.id, in: .library)
        }
        .remembersPushedPiece(nearbyItem?.id, in: .library)
        .navigationTitle("Library")
        .searchable(text: $searchText, prompt: "Search items")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Button {
                        showCaptureSheet = true
                    } label: {
                        Label("Add link or note", systemImage: "square.and.pencil")
                    }
                    Button {
                        showNewBoardSheet = true
                    } label: {
                        Label("New board", systemImage: "folder.badge.plus")
                    }
                } label: {
                    Image(systemName: "plus")
                        .fontWeight(.medium)
                }
                .accessibilityLabel("Add")
            }
        }
        .sheet(isPresented: $showCaptureSheet) {
            CaptureSheetView(initialBoardID: selectedBoardModel?.id)
        }
        .sheet(isPresented: $showNewBoardSheet) {
            BoardEditorSheet(
                onSave: { title, icon, color in
                    let viewModel = BoardViewModel(modelContext: modelContext)
                    viewModel.createBoard(title: title, icon: icon, color: color)
                }
            )
        }
    }

    // MARK: - Item list with board filter chips

    private var itemList: some View {
        List {
            if let onOpenQuestions {
                questionsRow(onOpen: onOpenQuestions)
            }

            // Board filter chip bar
            Section {
                boardFilterChips
                    .listRowInsets(EdgeInsets())
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.bgPrimary)
            }

            if let board = selectedBoardModel {
                if let onOpenBoard {
                    boardHeaderRow(board, onOpen: onOpenBoard)
                }
            }

            if selectedBoardModel != nil, boardFilteredItems.isEmpty {
                emptyBoardState
            } else if displayedItems.isEmpty {
                noItemsState
            }

            // Items
            ForEach(displayedItems) { item in
                openItemRow(item: item) {
                    MobileItemCardView(item: item)
                }
                .mobileItemContextMenu(item: item) { finishing = item }
                .alignmentGuide(.listRowSeparatorLeading) { dimensions in
                    dimensions[.leading]
                }
            }
            .listRowBackground(Color.bgPrimary)
            // Same inset as the chip bar, so chips and rows share one edge.
            .listRowInsets(EdgeInsets(
                top: Spacing.xsm,
                leading: LayoutDimensions.contentPaddingH,
                bottom: Spacing.xsm,
                trailing: LayoutDimensions.contentPaddingH
            ))
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(Color.bgPrimary)
    }

    // MARK: - Board filter chips

    private var boardFilterChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Spacing.sm) {
                FilterChip(label: "All", isActive: selectedBoardModel == nil) {
                    selectedBoardID = nil
                }

                ForEach(boards) { board in
                    FilterChip(label: board.title, isActive: selectedBoardID == board.id) {
                        selectedBoardID = board.id
                    }
                }
            }
            .padding(.horizontal, LayoutDimensions.contentPaddingH)
            .padding(.vertical, Spacing.xs)
        }
    }

    // MARK: - Questions

    private func questionsRow(onOpen: @escaping () -> Void) -> some View {
        let count = boards.filter(\.isQuestion).count
        return Button(action: onOpen) {
            HStack(spacing: Spacing.sm) {
                Label("Questions", systemImage: "questionmark.circle")
                    .font(.groveBodyMedium)
                    .foregroundStyle(Color.textPrimary)
                Spacer(minLength: Spacing.sm)
                if count > 0 {
                    Text("\(count)")
                        .font(.groveMeta)
                        .foregroundStyle(Color.textTertiary)
                }
                Image(systemName: "chevron.right")
                    .font(.groveMeta)
                    .fontWeight(.medium)
                    .foregroundStyle(Color.textMuted)
            }
            .frame(minHeight: LayoutDimensions.minTouchTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .listRowInsets(EdgeInsets(
            top: 0,
            leading: LayoutDimensions.contentPaddingH,
            bottom: 0,
            trailing: LayoutDimensions.contentPaddingH
        ))
        .listRowBackground(Color.bgPrimary)
        .accessibilityElement(children: .combine)
    }

    // MARK: - Board header

    /// Table-of-contents entry for the filtered board: serif title, item count
    /// set like a page number, and a chevron into the board's own page.
    private func boardHeaderRow(_ board: Board, onOpen: @escaping (UUID) -> Void) -> some View {
        // The row stands over the board's own list, so it counts what is in it.
        let count = boardFilteredItems.count
        return Button {
            onOpen(board.id)
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
                Text(board.title)
                    .font(.groveListTitle)
                    .foregroundStyle(Color.textPrimary)
                    .lineLimit(1)
                    .layoutPriority(1)

                Spacer(minLength: Spacing.sm)

                Text("\(count)")
                    .font(.groveMeta)
                    .foregroundStyle(Color.textTertiary)
                    .monospacedDigit()
                    .fixedSize()

                Image(systemName: "chevron.right")
                    .font(.groveMeta)
                    .fontWeight(.medium)
                    .foregroundStyle(Color.textMuted)
            }
            .frame(minHeight: LayoutDimensions.minTouchTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .listRowInsets(EdgeInsets(
            top: 0,
            leading: LayoutDimensions.contentPaddingH,
            bottom: 0,
            trailing: LayoutDimensions.contentPaddingH
        ))
        .listRowBackground(Color.bgPrimary)
        .accessibilityLabel("\(board.title), \(count) \(count == 1 ? "item" : "items")")
        .accessibilityHint("Opens the board")
    }

    // MARK: - Empty board

    private var emptyBoardState: some View {
        GroveEmptyState(
            title: "Nothing on this board yet.",
            detail: "Tap + and choose Add link or note to put something here."
        )
        .listRowBackground(Color.bgPrimary)
        .listRowInsets(EdgeInsets(
            top: 0,
            leading: LayoutDimensions.contentPaddingH,
            bottom: 0,
            trailing: LayoutDimensions.contentPaddingH
        ))
        .listRowSeparator(.hidden)
    }

    /// Nothing matches the search, or nothing is saved while boards exist.
    private var noItemsState: some View {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        return GroveEmptyState(
            title: query.isEmpty ? "Nothing saved yet." : "Nothing matches \u{201C}\(query)\u{201D}.",
            detail: query.isEmpty
                ? "Links and notes you save will be kept here."
                : "Try a shorter word or a different spelling."
        )
        .listRowBackground(Color.bgPrimary)
        .listRowInsets(EdgeInsets(
            top: 0,
            leading: LayoutDimensions.contentPaddingH,
            bottom: 0,
            trailing: LayoutDimensions.contentPaddingH
        ))
        .listRowSeparator(.hidden)
    }

    /// Opens a piece the way a tap on its row does.
    private func open(_ item: Item) {
        if let onOpenItem {
            onOpenItem(item)
        } else if let selectedItem, let openedItem {
            selectedItem.wrappedValue = item
            openedItem.wrappedValue = item
        } else if let readerCoordinator {
            readerCoordinator.selectedItem = item
            readerCoordinator.openedItem = item
        } else {
            nearbyItem = item
        }
    }

    @ViewBuilder
    private func openItemRow<Content: View>(item: Item, @ViewBuilder content: () -> Content) -> some View {
        if let onOpenItem {
            Button {
                onOpenItem(item)
            } label: {
                content()
            }
            .buttonStyle(.plain)
        } else if let selectedItem, let openedItem {
            Button {
                selectedItem.wrappedValue = item
                openedItem.wrappedValue = item
            } label: {
                content()
            }
            .buttonStyle(.plain)
        } else if let readerCoordinator {
            Button {
                readerCoordinator.selectedItem = item
                readerCoordinator.openedItem = item
            } label: {
                content()
            }
            .buttonStyle(.plain)
        } else {
            NavigationLink(value: MobileItemRoute(id: item.id)) {
                content()
            }
        }
    }
}
