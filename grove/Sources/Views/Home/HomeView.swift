import SwiftUI
import SwiftData

// MARK: - HomeView

struct HomeView: View {
    @Binding var selectedItem: Item?
    @Binding var openedItem: Item?
    @Query(sort: \Item.updatedAt, order: .reverse) private var allItems: [Item]

    @State private var isInboxExpanded = false
    @State private var finishing: Item?

    /// Personal captures only — newsletter issues live in the Newsletters
    /// section and must not inflate the inbox badge.
    private var inboxCount: Int {
        allItems.filter { $0.status == .inbox && !$0.isFeedSuggestion }.count
    }

    var body: some View {
        let deskIsEmpty = ReadingDesk.isEmpty(in: allItems)
        let notes = ReadingDesk.recentNotes(in: allItems)

        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if !deskIsEmpty {
                    DeskSection(items: allItems, finishing: $finishing, onOpen: open)
                        .padding(.bottom, 40)
                }
                if !notes.isEmpty {
                    RecentNotesSection(notes: notes, onOpen: open)
                        .padding(.bottom, 40)
                }
                if deskIsEmpty && notes.isEmpty {
                    TodayStart(showsButton: inboxCount == 0) {
                        NotificationCenter.default.post(name: .groveCaptureBar, object: nil)
                    }
                }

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
        .finishReadingSheet(item: $finishing, onOpenItem: open)
    }

    private func open(_ item: Item) {
        selectedItem = item
        openedItem = item
    }
}

// MARK: - Notes

/// The last few notes on Today, one line each, for someone who saves ideas
/// here and reads elsewhere. No count: it is not a list to work through.
struct RecentNotesSection: View {
    let notes: [Item]
    let onOpen: (Item) -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Recent notes")
                .sectionHeaderStyle()
                .accessibilityAddTraits(.isHeader)
                .padding(.bottom, Spacing.xs)
            ForEach(notes) { note in
                Button { onOpen(note) } label: { row(note) }
                    .buttonStyle(.plain)
            }
        }
        .frame(maxWidth: 860, alignment: .leading)
    }

    private func row(_ note: Item) -> some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.xs))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Spacing.lg))
        return layout {
            Text(ReadingDesk.noteLine(note))
                .font(.groveListTitle)
                .foregroundStyle(Color.textPrimary)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? 3 : 1)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(note.updatedAt.formatted(.relative(presentation: .named)))
                .font(.groveMeta)
                .foregroundStyle(Color.textSecondary)
                .fixedSize()
        }
        .multilineTextAlignment(.leading)
        .frame(minHeight: 44)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// Today with nothing being read and no recent note.
struct TodayStart: View {
    let showsButton: Bool
    let onAdd: () -> Void

    var body: some View {
        GroveEmptyState(
            title: "Save a link, a note or an idea.",
            detail: "Read it here or anywhere else. What you write about it stays here.",
            actionTitle: showsButton ? "Add a link or note" : nil,
            action: onAdd
        )
    }
}
