#if os(macOS)
import AppKit
#endif
import SwiftUI

/// Extracted from BoardDetailView — toolbar cluster and empty state.
@MainActor
struct BoardDetailHeaderView {
    let board: Board
    /// The board's active items in the order they are currently displayed.
    let displayedItems: [Item]
    let sortOption: BoardSortOption
    let onExportDraft: () -> Void

    @Binding var viewMode: BoardViewMode
    @Binding var sortOptionBinding: BoardSortOption

    // MARK: - Empty State

    var emptyState: some View {
        VStack(spacing: Spacing.md) {
            Image(systemName: board.icon ?? "square.grid.2x2")
                .font(.system(size: 48))
                .foregroundStyle(Color.textTertiary)
            Text(board.title)
                .font(.groveItemTitle)
                .foregroundStyle(Color.textPrimary)
            Text("Add an item to this board.")
                .font(.groveBody)
                .foregroundStyle(Color.textSecondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Toolbar Cluster

    var sortPicker: some View {
        Menu {
            ForEach(BoardSortOption.allCases, id: \.self) { option in
                Button {
                    sortOptionBinding = option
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
        .menuStyle(.button)
        .menuIndicator(.hidden)
        .buttonStyle(.grove(.secondary, size: .compact))
        .help("Sort items (\(sortOption.rawValue))")
    }

    var viewModePicker: some View {
        Picker("View", selection: $viewMode) {
            ForEach(BoardViewMode.allCases, id: \.self) { mode in
                Label(mode.label, systemImage: mode.iconName).tag(mode)
            }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .fixedSize()
        .help("Grid, list, or the passages gathered on this board")
    }

    /// Everything that takes this board out of Grove.
    var exportMenu: some View {
        Menu {
            BoardExportMenuItems(board: board, onExportDraft: onExportDraft)
            Button {
                let markdown = BoardExportService.markdownForBoard(
                    board,
                    items: displayedItems,
                    options: BoardExportOptions()
                )
                BoardExportService.copyToClipboard(markdown)
            } label: {
                Label("Copy as Markdown", systemImage: "doc.on.doc")
            }
            .disabled(displayedItems.isEmpty)
        } label: {
            Label("Export", systemImage: "square.and.arrow.up")
        }
        .menuStyle(.button)
        .menuIndicator(.hidden)
        .buttonStyle(.grove(.secondary, size: .compact))
        .help("Export or copy")
    }

    @ViewBuilder
    var toolbarCluster: some View {
        HStack(spacing: Spacing.sm) {
            sortPicker
            viewModePicker
            exportMenu
        }
    }
}
