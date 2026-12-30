import SwiftUI
import SwiftData
#if os(iOS)
import UIKit
#endif

/// iOS board detail.
/// - iPad regular width: mac-like board workspace with grid/list toggle and reorder.
/// - iPhone/compact width: simplified adaptive grid with navigation pushes.
struct MobileBoardDetailView: View {
#if os(iOS)
    @MainActor
    private enum Device {
        static let isIPad = UIDevice.current.userInterfaceIdiom == .pad
    }
#endif

    let board: Board
    var onOpenItem: ((Item) -> Void)? = nil
    var selectedItem: Binding<Item?>? = nil
    var openedItem: Binding<Item?>? = nil
    /// Asks the screen to delete the board. The iPad does it from its sidebar,
    /// where this page is not one to go back from. Nil deletes it here.
    var onDelete: (() -> Void)? = nil

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(\.openURL) private var openURL
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(iPadReaderCoordinator.self) private var readerCoordinator: iPadReaderCoordinator?

    @State private var localSelectedItem: Item?
    @State private var viewMode: BoardViewMode = .grid
    @State private var sortOption: BoardSortOption = .dateAdded
    @State private var draggingItemID: UUID?
    @State private var itemToDelete: Item?
    @State private var showCapture = false
    @State private var finishing: Item?
    @State private var boardToExport: Board?
    @State private var isEditing = false
    @State private var isConfirmingDelete = false
    /// The board goes once its page has closed, not while it is still drawn.
    @State private var deletesOnClose = false
    /// A piece opened from a passage or the finish sheet, pushed onto this stack
    /// in compact width.
    @State private var pushedItem: Item?

    private var isRegularSplitMode: Bool {
        horizontalSizeClass == .regular && (selectedItem != nil || openedItem != nil || readerCoordinator != nil)
    }

    private var selectedItemBinding: Binding<Item?> {
        if let selectedItem {
            return selectedItem
        }
        if let readerCoordinator {
            return Binding(
                get: { readerCoordinator.selectedItem },
                set: { readerCoordinator.selectedItem = $0 }
            )
        }
        return $localSelectedItem
    }

    private var openedItemBinding: Binding<Item?> {
        if let openedItem {
            return openedItem
        }
        if let readerCoordinator {
            return Binding(
                get: { readerCoordinator.openedItem },
                set: { readerCoordinator.openedItem = $0 }
            )
        }
        return .constant(nil)
    }

    private var effectiveItems: [Item] {
        Self.effectiveItems(for: board)
    }

    private var sortedFilteredItems: [Item] {
        Self.sortedItems(effectiveItems, for: board, sortOption: sortOption)
    }

    private var weekSections: [WeekSection]? {
        guard sortOption == .dateAdded, effectiveItems.count > 5 else { return nil }
        return WeekSection.group(sortedFilteredItems)
    }

    private var compactColumns: [GridItem] {
        if usesMacStyleCompactCards {
            return [
                GridItem(
                    .adaptive(minimum: 300, maximum: 420),
                    spacing: Spacing.lg,
                    alignment: .top
                )
            ]
        }
        return [GridItem(.adaptive(minimum: 280), spacing: Spacing.md)]
    }

    @MainActor
    private var usesMacStyleCompactCards: Bool {
#if os(iOS)
        Device.isIPad
#else
        false
#endif
    }

    private var page: some View {
        Group {
            if viewMode == .passages {
                BoardPassagesView(board: board, onOpenItem: openOrPush)
            } else if isRegularSplitMode {
                splitBoardLayout
            } else {
                compactBoardLayout
            }
        }
        .finishReadingSheet(item: $finishing, onOpenItem: openOrPush)
        .exportsDraft(of: $boardToExport)
        // Paper under every layout, including the shared list/grid views
        // mounted in split mode (their lists inherit the hidden background).
        .scrollContentBackground(.hidden)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.bgPrimary)
        .navigationTitle(board.title)
        .navigationDestination(for: MobileItemRoute.self) { route in
            MobileItemRouteDestinationView(route: route)
                .remembersOpenPiece(route.id, in: .library)
        }
        .remembersPushedPiece(pushedItem?.id, in: .library)
        .navigationDestination(item: $pushedItem) { item in
            MobileItemRouteDestinationView(route: MobileItemRoute(id: item.id))
        }
    }

    /// Apart from `page`, so the type checker meets two shorter chains.
    var body: some View {
        page
        .toolbar {
            toolbarCluster
            ToolbarItem(placement: .secondaryAction) {
                Button("Export as Draft\u{2026}", systemImage: "square.and.arrow.up") {
                    boardToExport = board
                }
            }
            ToolbarItem(placement: .secondaryAction) {
                Button("Copy Grove Link", systemImage: "link") {
                    BoardExportService.copyToClipboard(board.groveURL.absoluteString)
                }
            }
            ToolbarItem(placement: .secondaryAction) {
                Button("Copy as Markdown", systemImage: "doc.on.doc") {
                    let markdown = BoardExportService.markdownForBoard(
                        board,
                        items: sortedFilteredItems,
                        options: BoardExportOptions()
                    )
                    BoardExportService.copyToClipboard(markdown)
                }
                .disabled(sortedFilteredItems.isEmpty)
            }
            ToolbarItem(placement: .secondaryAction) {
                Button("Edit Board\u{2026}", systemImage: "pencil") {
                    isEditing = true
                }
            }
            ToolbarItem(placement: .secondaryAction) {
                Button("Delete Board\u{2026}", systemImage: "trash", role: .destructive) {
                    if let onDelete { onDelete() } else { isConfirmingDelete = true }
                }
            }
        }
        .sheet(isPresented: $isEditing) {
            BoardEditorSheet(
                board: board,
                onSave: { title, icon, color in
                    BoardViewModel(modelContext: modelContext)
                        .updateBoard(board, title: title, icon: icon, color: color)
                }
            )
        }
        .alert("Delete Board", isPresented: $isConfirmingDelete) {
            Button("Cancel", role: .cancel) {}
            Button("Delete", role: .destructive) {
                deletesOnClose = true
                dismiss()
            }
        } message: {
            Text("Are you sure you want to delete \"\(board.title)\"? Items in this board will not be deleted.")
        }
        .onDisappear {
            guard deletesOnClose else { return }
            deletesOnClose = false
            BoardViewModel(modelContext: modelContext).deleteBoard(board)
        }
        .sheet(isPresented: $showCapture) {
            CaptureSheetView(initialBoardID: board.id)
        }
        .onChange(of: board.id, initial: true) {
            sortOption = .dateAdded
            viewMode = board.isQuestion ? .passages : .grid
        }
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
                    // The iOS roots don't mount ContentViewHandlers, so the
                    // local bindings are cleared here before the shared
                    // deletion path runs.
                    if selectedItemBinding.wrappedValue?.id == item.id {
                        selectedItemBinding.wrappedValue = nil
                    }
                    if openedItemBinding.wrappedValue?.id == item.id {
                        openedItemBinding.wrappedValue = nil
                    }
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

    // MARK: - Layouts

    @ViewBuilder
    private var splitBoardLayout: some View {
        VStack(spacing: 0) {
            if effectiveItems.isEmpty {
                emptyState
            } else {
                switch viewMode {
                case .grid:
                    BoardGridView(
                        items: sortedFilteredItems,
                        sections: weekSections,
                        canReorder: sortOption == .manual,
                        selectedItem: selectedItemBinding,
                        openedItem: openedItemBinding,
                        draggingItemID: $draggingItemID,
                        onOpenItem: onOpenItem,
                        itemContextMenu: { item in AnyView(itemContextMenu(for: item)) },
                        onReorder: moveGridItem
                    )
                case .list:
                    BoardListView(
                        items: sortedFilteredItems,
                        sections: weekSections,
                        canReorder: sortOption == .manual,
                        selectedItem: selectedItemBinding,
                        openedItem: openedItemBinding,
                        onOpenItem: onOpenItem,
                        itemContextMenu: { item in AnyView(itemContextMenu(for: item)) },
                        onMove: moveListItems
                    )
                case .passages:
                    // Shown by `body`, which also covers a board with no
                    // active items.
                    EmptyView()
                }
            }
        }
    }

    @ViewBuilder
    private var compactBoardLayout: some View {
        if sortedFilteredItems.isEmpty {
            emptyState
        } else {
            ScrollView {
                LazyVGrid(columns: compactColumns, spacing: Spacing.md) {
                    ForEach(sortedFilteredItems) { item in
                        NavigationLink(value: MobileItemRoute(id: item.id)) {
                            compactItemCard(for: item)
                        }
                        .buttonStyle(.plain)
                        .mobileItemContextMenu(item: item) { finishing = item }
                    }
                }
                .padding(.horizontal, LayoutDimensions.contentPaddingH)
                .padding(.top, Spacing.md)
            }
        }
    }

    @ViewBuilder
    private func compactItemCard(for item: Item) -> some View {
        if usesMacStyleCompactCards {
            ItemCardView(item: item, showTags: true, usesContainerReadAction: true)
                .padding(.horizontal, Spacing.xs)
        } else {
            MobileItemCardView(item: item)
                .cardStyle()
                .padding(.horizontal, Spacing.xs)
        }
    }

    private var emptyState: some View {
        ScrollView {
            GroveEmptyState(
                title: "Nothing on this board yet.",
                detail: "Tap + to add a link or a note."
            )
            .padding(.horizontal, LayoutDimensions.contentPaddingH)
        }
    }

    // MARK: - Toolbar

    @ToolbarContentBuilder
    private var toolbarCluster: some ToolbarContent {
        ToolbarItemGroup(placement: .primaryAction) {
            Button {
                showCapture = true
            } label: {
                Image(systemName: "plus")
                    .fontWeight(.medium)
                    .frame(minWidth: LayoutDimensions.minTouchTarget,
                           minHeight: LayoutDimensions.minTouchTarget)
                    .contentShape(Rectangle())
            }
            .keyboardShortcut("n", modifiers: .command)
            .accessibilityLabel("Add to board")

            // Passages have an order of their own.
            if viewMode != .passages {
                Menu {
                    ForEach(BoardSortOption.allCases, id: \.self) { option in
                        Button {
                            sortOption = option
                        } label: {
                            HStack {
                                Text(option.rawValue)
                                if sortOption == option {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                } label: {
                    Label("Sort", systemImage: "arrow.up.arrow.down")
                }
            }

            if isRegularSplitMode {
                Menu {
                    Picker("View", selection: $viewMode) {
                        ForEach(BoardViewMode.allCases, id: \.self) { mode in
                            Label(mode.label, systemImage: mode.iconName).tag(mode)
                        }
                    }
                } label: {
                    Label("View", systemImage: viewMode.iconName)
                }
            } else {
                // The compact board has one card layout, so this is a switch.
                Button {
                    viewMode = viewMode == .passages ? .grid : .passages
                } label: {
                    Label(
                        viewMode == .passages ? "Items" : "Passages",
                        systemImage: viewMode == .passages
                            ? BoardViewMode.grid.iconName : BoardViewMode.passages.iconName
                    )
                }
            }

            if isRegularSplitMode && sortOption == .manual && viewMode == .list {
#if os(iOS)
                EditButton()
#endif
            }
        }
    }

    // MARK: - Context Menu

    @ViewBuilder
    private func itemContextMenu(for item: Item) -> some View {
        Button {
            openItem(item)
        } label: {
            Label("Open", systemImage: "doc.text")
        }

        if let urlString = item.sourceURL, let url = URL(string: urlString),
           !item.isVideoLocalFile {
            Button {
                openURL(url)
            } label: {
                Label("Open in Browser", systemImage: "safari")
            }
        }

        DeskMenuItems(item: item) { finishing = item }

        Divider()

        Button {
            let viewModel = ItemViewModel(modelContext: modelContext)
            viewModel.removeFromBoard(item, board: board)
        } label: {
            Label("Remove from Board", systemImage: "folder.badge.minus")
        }

        Button(role: .destructive) {
            itemToDelete = item
        } label: {
            Label("Delete Item", systemImage: "trash")
        }
    }

    private func openOrPush(_ item: Item) {
        if isRegularSplitMode || onOpenItem != nil {
            openItem(item)
        } else {
            pushedItem = item
        }
    }

    private func openItem(_ item: Item) {
        selectedItemBinding.wrappedValue = item
        if let onOpenItem {
            onOpenItem(item)
        } else {
            openedItemBinding.wrappedValue = item
        }
    }

    // MARK: - Reorder

    private func moveGridItem(fromID: UUID, toID: UUID) {
        var order = sortedFilteredItems.map(\.id)
        guard let fromIndex = order.firstIndex(of: fromID),
              let toIndex = order.firstIndex(of: toID),
              fromIndex != toIndex else { return }
        order.move(fromOffsets: IndexSet(integer: fromIndex),
                   toOffset: toIndex > fromIndex ? toIndex + 1 : toIndex)
        saveOrder(order)
    }

    private func moveListItems(from source: IndexSet, to destination: Int) {
        var order = sortedFilteredItems.map(\.id)
        order.move(fromOffsets: source, toOffset: destination)
        saveOrder(order)
    }

    /// A move is among the pieces on screen. The board's others, archived ones
    /// say, keep their own order after them.
    private func saveOrder(_ shown: [UUID]) {
        let onScreen = Set(shown)
        board.setManualOrder(shown + board.manualOrder().filter { !onScreen.contains($0) })
        try? modelContext.save()
    }

    // MARK: - Testable Data Helpers

    static func effectiveItems(for board: Board) -> [Item] {
        board.items.filter { $0.status == .active }
    }

    static func sortedItems(_ items: [Item], for board: Board, sortOption: BoardSortOption) -> [Item] {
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
            return items.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
        }
    }
}
