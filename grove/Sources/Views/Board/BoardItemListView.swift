#if os(macOS)
import AppKit
#endif
import SwiftUI
import SwiftData

/// Extracted from BoardDetailView — item list/grid display with sorting, reorder, and context menus.
struct BoardItemListView: View {
    let board: Board
    let sortedFilteredItems: [Item]
    let weekSections: [WeekSection]?
    let canReorder: Bool
    let viewMode: BoardViewMode
    /// The "…" beside the title on the passages page.
    var passagesMenu: AnyView? = nil

    @Binding var selectedItem: Item?
    @Binding var openedItem: Item?
    @Binding var draggingItemID: UUID?
    @Binding var itemToDelete: Item?

    let onMoveGrid: (UUID, UUID) -> Void
    let onMoveList: (IndexSet, Int) -> Void

    @Environment(\.modelContext) private var modelContext
    @Environment(\.openURL) private var openURL
    @State private var finishing: Item?

    var body: some View {
        layout
            .finishReadingSheet(item: $finishing) { item in
                selectedItem = item
                openedItem = item
            }
    }

    @ViewBuilder
    private var layout: some View {
        switch viewMode {
        case .grid:
            BoardGridView(
                items: sortedFilteredItems,
                sections: weekSections,
                canReorder: canReorder,
                selectedItem: $selectedItem,
                openedItem: $openedItem,
                draggingItemID: $draggingItemID,
                itemContextMenu: { item in AnyView(itemContextMenu(for: item)) },
                onReorder: onMoveGrid
            )
        case .list:
            BoardListView(
                items: sortedFilteredItems,
                sections: weekSections,
                canReorder: canReorder,
                selectedItem: $selectedItem,
                openedItem: $openedItem,
                itemContextMenu: { item in AnyView(itemContextMenu(for: item)) },
                onMove: onMoveList
            )
        case .passages:
            BoardPassagesView(board: board, menu: passagesMenu) { item in
                selectedItem = item
                openedItem = item
            }
        }
    }

    // MARK: - Item Context Menu

    @ViewBuilder
    private func itemContextMenu(for item: Item) -> some View {
        Button {
            openedItem = item
            selectedItem = item
        } label: {
            Label("Open", systemImage: "doc.text")
        }

        if let urlString = item.sourceURL, let url = URL(string: urlString),
           !item.isVideoLocalFile {
            Button {
                openedItem = item
                selectedItem = item
            } label: {
                Label("Read in App", systemImage: "doc.text.magnifyingglass")
            }
            Button {
                #if os(macOS)
                NSWorkspace.shared.open(url)
                #else
                openURL(url)
                #endif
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
}
