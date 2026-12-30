import SwiftUI

/// The boards in one line of plain words; the one in dark ink is shown.
struct LibraryBoardFilterBar: View {
    let boards: [Board]
    @Binding var selectedBoardID: UUID?

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Spacing.lg) {
                choice(title: "All", boardID: nil)

                ForEach(boards) { board in
                    choice(title: board.title, boardID: board.id)
                }
            }
            .padding(.horizontal, LayoutDimensions.contentPaddingH)
        }
    }

    private func choice(title: String, boardID: UUID?) -> some View {
        let isActive = selectedBoardID == boardID
        return Button {
            selectedBoardID = boardID
        } label: {
            // As wide as its heavier self, so choosing one moves none of them.
            Text(title)
                .font(.groveBodyMedium)
                .hidden()
                .overlay {
                    Text(title)
                        .font(isActive ? .groveBodyMedium : .groveBody)
                        .foregroundStyle(isActive ? Color.textPrimary : Color.textSecondary)
                        .fixedSize()
                }
                .lineLimit(1)
                .padding(.vertical, Spacing.sm)
                #if os(iOS)
                .frame(minHeight: LayoutDimensions.minTouchTarget)
                #endif
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityAddTraits(isActive ? .isSelected : [])
    }
}
