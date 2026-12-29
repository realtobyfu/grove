#if os(macOS)
import AppKit
#endif
import SwiftUI

/// Extracted from BoardDetailView — the page's menu and empty state.
@MainActor
struct BoardDetailHeaderView {
    let board: Board
    /// The board's active items in the order they are currently displayed.
    let displayedItems: [Item]
    let onExportDraft: () -> Void
    let onEdit: () -> Void

    @Binding var viewMode: BoardViewMode
    @Binding var sortOptionBinding: BoardSortOption

    // MARK: - Empty State

    var emptyState: some View {
        VStack(alignment: .leading, spacing: Spacing.lg) {
            Text("Nothing here yet. A link or note you add now goes on this board.")
                .font(.groveBody)
                .foregroundStyle(Color.textSecondary)
            Button("Add a link or note") {
                NotificationCenter.default.post(name: .groveCaptureBar, object: nil)
            }
            .buttonStyle(.grove(.secondary))
        }
        .padding(.horizontal, LayoutDimensions.contentPaddingH)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    // MARK: - Page Menu

    /// Everything about the page itself, behind one "…" beside its title.
    var pageMenu: some View {
        PageMenu {
            Picker("View", selection: $viewMode) {
                ForEach(BoardViewMode.allCases, id: \.self) { mode in
                    Label(mode.label, systemImage: mode.iconName).tag(mode)
                }
            }
            .pickerStyle(.inline)

            if viewMode != .passages {
                Picker("Sort", selection: $sortOptionBinding) {
                    ForEach(BoardSortOption.allCases, id: \.self) { option in
                        Text(option.rawValue).tag(option)
                    }
                }
                .pickerStyle(.menu)
            }

            Section {
                Button(board.isQuestion ? "Edit Question\u{2026}" : "Edit Board\u{2026}", systemImage: "pencil", action: onEdit)
                BoardExportMenuItems(board: board, onExportDraft: onExportDraft)
                Button("Copy as Markdown", systemImage: "doc.on.doc") {
                    let markdown = BoardExportService.markdownForBoard(
                        board,
                        items: displayedItems,
                        options: BoardExportOptions()
                    )
                    BoardExportService.copyToClipboard(markdown)
                }
                .disabled(displayedItems.isEmpty)
            }
        }
    }
}
