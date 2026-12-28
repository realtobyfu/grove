import SwiftUI
import SwiftData

// MARK: - HomeView

struct HomeView: View {
    @Binding var selectedItem: Item?
    @Binding var openedItem: Item?
    @Query(sort: \Item.updatedAt, order: .reverse) private var allItems: [Item]

    @State private var isInboxExpanded = false

    /// Personal captures only — newsletter issues live in the Newsletters
    /// section and must not inflate the inbox badge.
    private var inboxCount: Int {
        allItems.filter { $0.status == .inbox && !$0.isFeedSuggestion }.count
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                DeskSection(items: allItems) { item in
                    selectedItem = item
                    openedItem = item
                }
                .padding(.bottom, 56)

                // What is captured lands in the inbox, so the two sit together.
                CaptureBarView()
                    .padding(.horizontal, -Spacing.lg)
                    .padding(.bottom, Spacing.sm)

                HomeInboxSection(
                    selectedItem: $selectedItem,
                    openedItem: $openedItem,
                    inboxCount: inboxCount,
                    isExpanded: $isInboxExpanded
                )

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
