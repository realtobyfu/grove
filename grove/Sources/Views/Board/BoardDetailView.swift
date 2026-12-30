#if os(macOS)
import AppKit
#endif
import SwiftUI
import SwiftData

enum BoardViewMode: String, CaseIterable, Sendable {
    case grid
    case list
    case passages

    var label: String {
        switch self {
        case .grid: "Grid"
        case .list: "List"
        case .passages: "Passages"
        }
    }

    var iconName: String {
        switch self {
        case .grid: "square.grid.2x2"
        case .list: "list.bullet"
        case .passages: "text.quote"
        }
    }
}

enum BoardSortOption: String, CaseIterable, Sendable {
    case manual = "Manual"
    case dateAdded = "Date Added"
    case title = "Title"
}

struct BoardDetailView: View {
    let board: Board
    @Binding var selectedItem: Item?
    @Binding var openedItem: Item?
    @Environment(\.modelContext) private var modelContext
    @State private var viewMode: BoardViewMode = .grid
    @State private var sortOption: BoardSortOption = .manual
    @State private var draggingItemID: UUID?
    @State private var itemToDelete: Item?
    @State private var boardToExport: Board?
    @State private var isEditing = false

    /// How each board was last shown, kept while the app runs. Opening a piece
    /// takes this page away, and Back should bring the same page.
    private static var shown: [UUID: (view: BoardViewMode, sort: BoardSortOption)] = [:]

    /// The active items that belong to this board.
    private var effectiveItems: [Item] {
        board.items.filter { $0.status == .active }
    }

    private var sortedFilteredItems: [Item] {
        sortItems(effectiveItems)
    }

    private var weekSections: [WeekSection]? {
        guard sortOption == .dateAdded, effectiveItems.count > 5 else { return nil }
        return WeekSection.group(sortedFilteredItems)
    }

    // MARK: - Header Helper

    private var headerView: BoardDetailHeaderView {
        BoardDetailHeaderView(
            board: board,
            displayedItems: sortedFilteredItems,
            onExportDraft: { boardToExport = board },
            onEdit: { isEditing = true },
            viewMode: $viewMode,
            sortOptionBinding: $sortOption
        )
    }

    // MARK: - Body

    var body: some View {
        VStack(spacing: 0) {
            // The passages page carries its own title, which scrolls with it.
            if viewMode != .passages {
                PageTitle(title: board.title) { headerView.pageMenu }
                    .padding(.horizontal, LayoutDimensions.contentPaddingH)
                    .padding(.top, LayoutDimensions.contentPaddingTop)
                    .padding(.bottom, Spacing.sm)
            }

            // Passages also come from archived items, so an empty grid does
            // not mean an empty page.
            if effectiveItems.isEmpty, viewMode != .passages {
                headerView.emptyState
            } else {
                BoardItemListView(
                    board: board,
                    sortedFilteredItems: sortedFilteredItems,
                    weekSections: weekSections,
                    canReorder: sortOption == .manual,
                    viewMode: viewMode,
                    passagesMenu: AnyView(headerView.pageMenu),
                    selectedItem: $selectedItem,
                    openedItem: $openedItem,
                    draggingItemID: $draggingItemID,
                    itemToDelete: $itemToDelete,
                    onMoveGrid: moveGridItem,
                    onMoveList: moveListItems
                )
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .navigationTitle(board.title)
        .exportsDraft(of: $boardToExport)
        .background(Color.bgPrimary)
        .sheet(isPresented: $isEditing) {
            BoardEditorSheet(board: board) { title, icon, color in
                BoardViewModel(modelContext: modelContext)
                    .updateBoard(board, title: title, icon: icon, color: color)
            }
        }
        .onKeyPress(phases: [.down]) { keyPress in
            handleBoardKeyPress(keyPress)
        }
        .onKeyPress(.return) {
            guard canHandleBoardShortcuts else { return .ignored }
            openSelectedItem()
            return .handled
        }
        .onChange(of: board.id, initial: true) {
            let last = Self.shown[board.id]
            // Pieces the user put in an order open in that order.
            sortOption = last?.sort ?? (board.itemOrderData == nil ? .dateAdded : .manual)
            // A question opens on its answer and passages, a board on its items.
            viewMode = last?.view ?? (board.isQuestion ? .passages : .grid)
        }
        .onChange(of: viewMode) { Self.shown[board.id] = (viewMode, sortOption) }
        .onChange(of: sortOption) { Self.shown[board.id] = (viewMode, sortOption) }
        .alert(
            "Delete Item",
            isPresented: Binding(
                get: { itemToDelete != nil },
                set: { if !$0 { itemToDelete = nil } }
            )
        ) {
            Button("Cancel", role: .cancel) {
                itemToDelete = nil
            }
            Button("Delete", role: .destructive) {
                if let item = itemToDelete {
                    // Presentation state (selection, reader, write panel) is
                    // cleared by the .groveItemWillDelete observer.
                    ItemViewModel(modelContext: modelContext).deleteItem(item)
                }
                itemToDelete = nil
            }
        } message: {
            if let item = itemToDelete {
                Text("Are you sure you want to delete \"\(item.title)\"? This cannot be undone.")
            }
        }
    }

    // MARK: - Keyboard Handlers

    private var canHandleBoardShortcuts: Bool {
        !isTextInputFocusedInKeyWindow
    }

    private var isTextInputFocusedInKeyWindow: Bool {
        #if os(macOS)
        guard let firstResponder = NSApp.keyWindow?.firstResponder else { return false }
        if firstResponder is NSTextView { return true }
        guard let responderView = firstResponder as? NSView else { return false }
        return responderView.conforms(to: NSTextInputClient.self)
        #else
        return false
        #endif
    }

    private func handleBoardKeyPress(_ keyPress: KeyPress) -> KeyPress.Result {
        guard canHandleBoardShortcuts else { return .ignored }
        guard keyPress.modifiers.isEmpty else { return .ignored }

        switch keyPress.characters.lowercased() {
        case "j":
            navigateItems(by: 1)
            return .handled
        case "k":
            navigateItems(by: -1)
            return .handled
        default:
            return .ignored
        }
    }

    private func navigateItems(by offset: Int) {
        let items = sortedFilteredItems
        guard !items.isEmpty else { return }

        if let current = selectedItem,
           let currentIndex = items.firstIndex(where: { $0.id == current.id }) {
            let newIndex = max(0, min(items.count - 1, currentIndex + offset))
            selectedItem = items[newIndex]
        } else {
            selectedItem = offset > 0 ? items.first : items.last
        }
    }

    private func openSelectedItem() {
        guard let item = selectedItem else { return }
        openedItem = item
    }

    // MARK: - Sort & Reorder

    private func sortItems(_ items: [Item]) -> [Item] {
        switch sortOption {
        case .manual:
            let order = board.manualOrder()
            let orderedItems = order.compactMap { id in items.first(where: { $0.id == id }) }
            let unorderedIDs = Set(items.map(\.id)).subtracting(Set(order))
            let unordered = items.filter { unorderedIDs.contains($0.id) }
            return unordered.sorted { $0.createdAt > $1.createdAt } + orderedItems
        case .dateAdded:
            return items.sorted { $0.createdAt > $1.createdAt }
        case .title:
            return items.sorted { $0.title.localizedCompare($1.title) == .orderedAscending }
        }
    }

    private func moveGridItem(fromID: UUID, toID: UUID) {
        var order = sortedFilteredItems.map(\.id)
        guard let fromIndex = order.firstIndex(of: fromID),
              let toIndex = order.firstIndex(of: toID),
              fromIndex != toIndex else { return }
        order.move(fromOffsets: IndexSet(integer: fromIndex),
                   toOffset: toIndex > fromIndex ? toIndex + 1 : toIndex)
        store(order)
    }

    private func moveListItems(from source: IndexSet, to destination: Int) {
        var order = sortedFilteredItems.map(\.id)
        order.move(fromOffsets: source, toOffset: destination)
        store(order)
    }

    /// Takes the order on screen, so the row that was dragged is the one that
    /// moves. Archived pieces are not on screen and go after the rest.
    private func store(_ order: [UUID]) {
        let shown = Set(order)
        board.setManualOrder(order + board.manualOrder().filter { !shown.contains($0) })
        try? modelContext.save()
    }
}

// MARK: - Grid Drop Delegate

struct BoardGridDropDelegate: DropDelegate {
    let targetItemID: UUID
    @Binding var draggingItemID: UUID?
    let isEnabled: Bool
    let onReorder: (UUID, UUID) -> Void

    func performDrop(info: DropInfo) -> Bool {
        draggingItemID = nil
        return true
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        guard isEnabled else { return DropProposal(operation: .forbidden) }
        return DropProposal(operation: .move)
    }

    func dropEntered(info: DropInfo) {
        guard isEnabled,
              let from = draggingItemID,
              from != targetItemID else { return }
        onReorder(from, targetItemID)
    }
}
