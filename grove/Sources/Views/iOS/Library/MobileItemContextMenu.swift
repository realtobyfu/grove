import SwiftUI
import SwiftData

/// Context menu for item cards on iOS — the desk and finish actions, Boards,
/// Archive or Unarchive, and Delete with confirmation.
struct MobileItemContextMenu: ViewModifier {
    let item: Item
    /// Asks the screen to present the finish sheet: finishing moves the row.
    let onFinish: () -> Void
    @Environment(\.modelContext) private var modelContext
    @Query(sort: Board.inOrder) private var boards: [Board]

    @State private var showDeleteConfirmation = false

    func body(content: Content) -> some View {
        content
            .contextMenu {
                DeskMenuItems(item: item, onFinish: onFinish)

                // A tap adds the piece to a board, or takes it off again.
                Menu {
                    ForEach(boards) { board in
                        boardToggle(board)
                    }
                } label: {
                    Label("Boards", systemImage: "folder")
                }

                Divider()

                // Archive
                let isArchived = item.status == .archived
                Button {
                    item.status = isArchived ? .active : .archived
                    item.updatedAt = .now
                    try? modelContext.save()
                } label: {
                    Label(
                        isArchived ? "Unarchive" : "Archive",
                        systemImage: isArchived ? "tray.and.arrow.up" : "archivebox"
                    )
                }

                Divider()

                // Delete
                Button(role: .destructive) {
                    showDeleteConfirmation = true
                } label: {
                    Label("Delete", systemImage: "trash")
                }
            } preview: {
                // Preview: title + source + first 3 lines of content
                VStack(alignment: .leading, spacing: Spacing.sm) {
                    Text(item.title)
                        .font(.groveBody)
                        .fontWeight(.semibold)
                        .foregroundStyle(Color.textPrimary)

                    if let sourceURL = item.sourceURL,
                       let host = URL(string: sourceURL)?.host(percentEncoded: false) {
                        Text(host)
                            .font(.groveMeta)
                            .foregroundStyle(Color.textMuted)
                    }

                    if let preview = item.previewText {
                        Text(preview)
                            .font(.groveBodySecondary)
                            .foregroundStyle(Color.textSecondary)
                            .lineLimit(3)
                    }
                }
                .padding(Spacing.md)
                .frame(width: 280)
            }
            .alert("Delete Item?", isPresented: $showDeleteConfirmation) {
                Button("Delete", role: .destructive) {
                    let viewModel = ItemViewModel(modelContext: modelContext)
                    viewModel.deleteItem(item)
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This will permanently delete \"\(item.title)\".")
            }
    }

    private func boardToggle(_ board: Board) -> some View {
        let isOn = item.boards.contains { $0.id == board.id }
        return Button {
            let viewModel = ItemViewModel(modelContext: modelContext)
            if isOn {
                viewModel.removeFromBoard(item, board: board)
            } else {
                viewModel.assignToBoard(item, board: board)
            }
        } label: {
            Label(board.title, systemImage: isOn ? "checkmark" : (board.icon ?? "folder"))
        }
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

extension View {
    func mobileItemContextMenu(item: Item, onFinish: @escaping () -> Void) -> some View {
        modifier(MobileItemContextMenu(item: item, onFinish: onFinish))
    }
}
