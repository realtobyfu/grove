import SwiftUI
import SwiftData

// MARK: - Library Sort Option

/// User-selectable sort order for the library list.
///
/// Persisted by raw value through `@AppStorage("librarySortOption")`. A stored
/// value with no matching case (e.g. "depth", from the removed Depth sort)
/// fails to decode and `@AppStorage` falls back to the default sort.
enum LibrarySortOption: String, CaseIterable, Identifiable {
    case recentlyUpdated
    case dateAdded
    case titleAZ

    var id: String { rawValue }

    var label: String {
        switch self {
        case .recentlyUpdated: "Recently updated"
        case .dateAdded: "Date added"
        case .titleAZ: "Title A\u{2013}Z"
        }
    }

    func sorted(_ items: [Item]) -> [Item] {
        switch self {
        case .recentlyUpdated:
            items.sorted { $0.updatedAt > $1.updatedAt }
        case .dateAdded:
            items.sorted { $0.createdAt > $1.createdAt }
        case .titleAZ:
            items.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
        }
    }
}

// MARK: - LibraryView

/// Everything the user kept, newest first. The boards in a line above the list
/// narrow it. Search in the sidebar finds words.
struct LibraryView: View {
    @Binding var selectedItem: Item?
    @Binding var openedItem: Item?

    @Environment(\.modelContext) private var modelContext
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @Query(sort: \Item.updatedAt, order: .reverse) private var allItems: [Item]
    @Query(sort: Board.inOrder) private var allBoards: [Board]

    @State private var selectedBoardID: UUID? = nil
    @State private var showingArchived = false
    @State private var itemToDelete: Item?

    @AppStorage("librarySortOption") private var sortOption: LibrarySortOption = .recentlyUpdated

    // Multi-select state
    @State private var isMultiSelectMode = false
    @State private var selectedIDs: Set<UUID> = []
    @State private var showBoardPicker = false
    @State private var showBulkDeleteConfirm = false

    /// What the list was narrowed to when a piece was opened from it. Opening
    /// one takes this page away, and Back should bring the same list.
    private static var left: (boardID: UUID?, archived: Bool)?

    // MARK: - Computed

    /// The pieces in the list: one board's or all, archived or not, sorted.
    private var displayedItems: [Item] {
        let base: [Item]
        if let boardID = selectedBoardID,
           let board = allBoards.first(where: { $0.id == boardID }) {
            base = board.items
        } else {
            base = allItems
        }
        let statusFiltered: [Item]
        if showingArchived {
            statusFiltered = base.filter { $0.status == .archived }
        } else if selectedBoardID != nil {
            // Board views keep their historical status behavior, minus archived
            statusFiltered = base.filter { $0.status != .archived }
        } else {
            // Unkept newsletter issues stay in the Newsletters section
            // until explicitly promoted into the library.
            statusFiltered = base.filter {
                ($0.status == .active || $0.status == .inbox) && !$0.isFeedSuggestion
            }
        }
        return sortOption.sorted(statusFiltered)
    }

    /// Questions have their own page, so only boards are named above the list.
    private var filterBoards: [Board] {
        allBoards.filter { !$0.isQuestion || $0.id == selectedBoardID }
    }

    private var emptyText: String {
        if showingArchived { return "Nothing is archived here." }
        if selectedBoardID != nil { return "Nothing on this board yet." }
        return "What you keep is listed here."
    }

    // MARK: - Body

    var body: some View {
        libraryLayout
            .alert("Delete Item", isPresented: deleteAlertBinding) {
                deleteAlertButtons
            } message: {
                Text("\"\(itemToDelete?.title ?? "")\" will be permanently deleted.")
            }
            .alert(selectedItems.count == 1 ? "Delete 1 Item" : "Delete \(selectedItems.count) Items", isPresented: $showBulkDeleteConfirm) {
                Button("Cancel", role: .cancel) {}
                Button("Delete", role: .destructive) {
                    performBulkDelete()
                }
            } message: {
                Text("The selected items will be permanently deleted.")
            }
            .sheet(isPresented: $showBoardPicker) {
                boardPickerSheet
            }
    }

    private var libraryLayout: some View {
        VStack(spacing: 0) {
            PageTitle(title: showingArchived ? "Library, archived" : "Library") { pageMenu }
                .padding(.horizontal, LayoutDimensions.contentPaddingH)
                .padding(.top, LayoutDimensions.contentPaddingTop)

            if filterBoards.isEmpty {
                Spacer().frame(height: Spacing.md)
            } else {
                LibraryBoardFilterBar(
                    boards: filterBoards,
                    selectedBoardID: $selectedBoardID
                )
            }

            Divider()

            ZStack(alignment: .bottom) {
                LibraryListView(
                    displayedItems: displayedItems,
                    emptyText: emptyText,
                    isMultiSelectMode: isMultiSelectMode,
                    selectedIDs: selectedIDs,
                    selectedItem: $selectedItem,
                    openedItem: $openedItem,
                    onToggleSelection: { toggleSelection(for: $0) },
                    onEnterMultiSelect: { item in
                        withAnimation(.easeInOut(duration: 0.15)) {
                            isMultiSelectMode = true
                            selectedIDs.insert(item.id)
                        }
                    },
                    onDeleteRequest: { itemToDelete = $0 }
                )

                if isMultiSelectMode {
                    multiSelectToolbar
                        .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                }
            }
        }
        .navigationTitle("Library")
        .onAppear {
            guard let left = Self.left else { return }
            Self.left = nil
            selectedBoardID = allBoards.contains { $0.id == left.boardID } ? left.boardID : nil
            showingArchived = left.archived
        }
        .onDisappear {
            guard openedItem != nil else { return }
            Self.left = (selectedBoardID, showingArchived)
        }
        .onChange(of: allBoards.map(\.id)) { _, ids in
            // The board the list was narrowed to is gone.
            if let id = selectedBoardID, !ids.contains(id) { selectedBoardID = nil }
        }
        .onKeyPress(.escape) {
            guard isMultiSelectMode else { return .ignored }
            exitMultiSelect()
            return .handled
        }
    }

    private var pageMenu: some View {
        PageMenu {
            Picker("Sort by", selection: $sortOption) {
                ForEach(LibrarySortOption.allCases) { option in
                    Text(option.label).tag(option)
                }
            }
            .pickerStyle(.inline)
            Section {
                Button("Select Items", systemImage: "checkmark.circle") {
                    withAnimation(.easeInOut(duration: 0.15)) { isMultiSelectMode = true }
                }
                .disabled(isMultiSelectMode)
                Toggle("Show Archived", isOn: $showingArchived)
            }
        }
    }

    private var deleteAlertBinding: Binding<Bool> {
        Binding(
            get: { itemToDelete != nil },
            set: { if !$0 { itemToDelete = nil } }
        )
    }

    @ViewBuilder
    private var deleteAlertButtons: some View {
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
    }

    // MARK: - Multi-Select Helpers

    private func exitMultiSelect() {
        withAnimation(.easeInOut(duration: 0.15)) {
            isMultiSelectMode = false
            selectedIDs = []
        }
    }

    private func toggleSelection(for item: Item) {
        if selectedIDs.contains(item.id) {
            selectedIDs.remove(item.id)
            if selectedIDs.isEmpty {
                isMultiSelectMode = false
            }
        } else {
            selectedIDs.insert(item.id)
        }
    }

    private func performMove(to board: Board?) {
        let itemVM = ItemViewModel(modelContext: modelContext)
        let itemsToMove = displayedItems.filter { selectedIDs.contains($0.id) }
        itemVM.moveItemsToBoard(itemsToMove, board: board)
        exitMultiSelect()
    }

    /// Currently selected items in multi-select mode
    private var selectedItems: [Item] {
        guard !selectedIDs.isEmpty else { return [] }
        return displayedItems.filter { selectedIDs.contains($0.id) }
    }

    private func performBulkArchive() {
        let newStatus: ItemStatus = showingArchived ? .active : .archived
        for item in selectedItems {
            item.status = newStatus
            item.updatedAt = .now
            if newStatus == .archived {
                if selectedItem?.id == item.id { selectedItem = nil }
                if openedItem?.id == item.id { openedItem = nil }
            }
        }
        try? modelContext.save()
        exitMultiSelect()
    }

    private func performBulkDelete() {
        // Presentation state is cleared per item by the
        // .groveItemWillDelete observer in ContentViewHandlers.
        ItemViewModel(modelContext: modelContext).deleteItems(selectedItems)
        exitMultiSelect()
    }

    // MARK: - Multi-Select Toolbar

    /// Shown as soon as the user is choosing, so there is always a way out.
    private var multiSelectToolbar: some View {
        let count = selectedItems.count
        return ViewThatFits(in: .horizontal) {
            multiSelectRow(count).labelStyle(.titleAndIcon)
            // Icons alone where the words would break over two lines.
            multiSelectRow(count).labelStyle(.iconOnly)
        }
        .padding(.horizontal, LayoutDimensions.contentPaddingH)
        .padding(.vertical, Spacing.md)
        .background(Color.bgPrimary)
        .overlay(alignment: .top) {
            Rectangle()
                .fill(Color.borderPrimary)
                .frame(height: 1)
        }
    }

    private func multiSelectRow(_ count: Int) -> some View {
        HStack(spacing: Spacing.lg) {
            Text("\(count) selected")
                .foregroundStyle(Color.textSecondary)
                .monospacedDigit()

            Spacer(minLength: 0)

            Group {
                Button {
                    showBoardPicker = true
                } label: {
                    Label("Move to Board\u{2026}", systemImage: "folder")
                        .contentShape(Rectangle())
                }
                .keyboardShortcut("m", modifiers: [.command, .shift])
                .help("Move to Board")

                Button {
                    performBulkArchive()
                } label: {
                    Label(showingArchived ? "Unarchive" : "Archive",
                          systemImage: showingArchived ? "tray.and.arrow.up" : "archivebox")
                        .contentShape(Rectangle())
                }
                .help(showingArchived ? "Unarchive" : "Archive")

                Button {
                    showBulkDeleteConfirm = true
                } label: {
                    Label("Delete", systemImage: "trash")
                        .contentShape(Rectangle())
                }
                .help("Delete")
            }
            .foregroundStyle(count == 0 ? Color.textMuted : Color.textPrimary)
            .disabled(count == 0)

            Button {
                exitMultiSelect()
            } label: {
                Text("Done")
                    .contentShape(Rectangle())
            }
            .foregroundStyle(Color.textSecondary)
            // The list never has the keyboard, so Escape has to come from here.
            .keyboardShortcut(.cancelAction)
        }
        .buttonStyle(.plain)
        .font(.groveBodySmall)
        .lineLimit(1)
    }

    // MARK: - Board Picker Sheet

    /// Multi-select move. `.move` mode replaces board membership (matching
    /// `moveItemsToBoard`) and offers Unfiled as an explicit target.
    private var boardPickerSheet: some View {
        BoardPickerView(
            boards: allBoards,
            mode: .move,
            onSelect: { board in
                showBoardPicker = false
                performMove(to: board)
            },
            onCreate: { name in
                showBoardPicker = false
                guard let board = BoardViewModel(modelContext: modelContext)
                    .createBoard(title: name, icon: nil) else { return }
                performMove(to: board)
            },
            onSelectUnfiled: {
                showBoardPicker = false
                performMove(to: nil)
            }
        )
    }
}
