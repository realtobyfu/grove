import SwiftUI
import SwiftData

// MARK: - HomeView

struct HomeView: View {
    @Binding var selectedItem: Item?
    @Binding var openedItem: Item?
    @Query(sort: \Item.updatedAt, order: .reverse) private var allItems: [Item]

    @State private var isInboxCollapsed = false

    /// Personal captures only — newsletter issues live in the Newsletters
    /// section and must not inflate the inbox badge.
    private var inboxCount: Int {
        allItems.filter { $0.status == .inbox && !$0.isFeedSuggestion }.count
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                CaptureBarView()
                    .padding(.bottom, Spacing.xl)

                DeskSection(items: allItems) { item in
                    selectedItem = item
                    openedItem = item
                }
                .padding(.bottom, Spacing.xxxl)

                HomeInboxSection(
                    selectedItem: $selectedItem,
                    openedItem: $openedItem,
                    inboxCount: inboxCount,
                    isCollapsed: $isInboxCollapsed
                )
                .padding(.bottom, Spacing.xl)

                Spacer(minLength: Spacing.xxxl)
            }
            .padding(.horizontal, LayoutDimensions.contentPaddingH)
            .padding(.top, LayoutDimensions.contentPaddingTop)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.bgPrimary)
        .navigationTitle("")
    }
}

// MARK: - Section Header Style

struct HomeSectionHeader: View {
    let title: String
    let count: Int
    @Binding var isCollapsed: Bool

    var body: some View {
        Button {
            withAnimation(.easeInOut(duration: 0.2)) {
                isCollapsed.toggle()
            }
        } label: {
            HStack(spacing: Spacing.sm) {
                Image(systemName: isCollapsed ? "chevron.right" : "chevron.down")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(Color.textMuted)
                    .frame(width: 12)

                Text(title)
                    .sectionHeaderStyle()

                Text("\(count)")
                    .font(.groveBadge)
                    .padding(.horizontal, Spacing.xsm)
                    .padding(.vertical, 2)
                    .background(Color.accentBadge)
                    .foregroundStyle(Color.textPrimary)
                    .clipShape(RoundedRectangle(cornerRadius: Radius.tag))

                Spacer()
            }
            .padding(.vertical, Spacing.sm)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
