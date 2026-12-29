import SwiftUI

/// Search bar for the library with the way out of selecting several items.
struct LibrarySearchBar: View {
    @Binding var searchQuery: String
    let isSearching: Bool
    let isMultiSelectMode: Bool
    let onEndMultiSelect: () -> Void

    var body: some View {
        HStack(spacing: Spacing.sm) {
            Image(systemName: isSearching ? "hourglass" : "magnifyingglass")
                .font(.groveBody)
                .foregroundStyle(Color.textSecondary)
                .animation(.easeInOut(duration: 0.15), value: isSearching)

            TextField("Search titles, content, tags, reflections\u{2026}", text: $searchQuery)
                .textFieldStyle(.plain)
                .font(.groveBody)
                .foregroundStyle(Color.textPrimary)

            if !searchQuery.isEmpty {
                Button {
                    searchQuery = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.groveBodySecondary)
                        .foregroundStyle(Color.textMuted)
                }
                .buttonStyle(.plain)
            }

            if isMultiSelectMode {
                Button("Cancel", action: onEndMultiSelect)
                    .buttonStyle(.plain)
                    .font(.groveBodySmall)
                    .foregroundStyle(Color.textPrimary)
            }
        }
        .padding(.horizontal, LayoutDimensions.contentPaddingH)
        .padding(.vertical, Spacing.md)
        .background(Color.bgPrimary)
    }
}

/// Horizontal board chip filter bar for the library.
struct LibraryBoardFilterBar: View {
    let boards: [Board]
    @Binding var selectedBoardID: UUID?

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Spacing.sm) {
                // "All" chip
                boardChip(title: "All", boardID: nil)

                ForEach(boards) { board in
                    boardChip(title: board.title, boardID: board.id)
                }
            }
            .padding(.horizontal, LayoutDimensions.contentPaddingH)
            .padding(.vertical, Spacing.sm)
        }
        .background(Color.bgPrimary)
    }

    private func boardChip(title: String, boardID: UUID?) -> some View {
        FilterChip(label: title, isActive: selectedBoardID == boardID) {
            selectedBoardID = boardID
        }
    }
}
