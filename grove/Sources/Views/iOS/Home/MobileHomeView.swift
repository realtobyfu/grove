import SwiftUI
import SwiftData

/// iOS Today screen — the desk, recent notes, then the inbox.
struct MobileHomeView: View {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.modelContext) private var modelContext
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Query(sort: \Item.createdAt, order: .reverse) private var allItemsByDate: [Item]
    @Query(sort: Board.inOrder) private var boards: [Board]

    @Environment(iPadReaderCoordinator.self) private var readerCoordinator: iPadReaderCoordinator?
    @State private var isInboxExpanded = false
    @State private var showCaptureSheet = false
    @State private var itemToAssign: Item?
    @State private var finishing: Item?
    /// A desk piece pushed onto this stack, where no pane is there to open it in.
    @State private var deskItem: Item?

    var onOpenItem: ((Item) -> Void)? = nil
    var selectedItem: Binding<Item?>? = nil
    var openedItem: Binding<Item?>? = nil

    private var inboxItems: [Item] {
        allItemsByDate.filter { $0.status == .inbox && !$0.isFeedSuggestion }
    }

    var body: some View {
        let deskIsEmpty = ReadingDesk.isEmpty(in: allItemsByDate)
        let notes = ReadingDesk.recentNotes(in: allItemsByDate)
        let rowInsets = EdgeInsets(
            top: Spacing.sm,
            leading: LayoutDimensions.contentPaddingH,
            bottom: Spacing.lg,
            trailing: LayoutDimensions.contentPaddingH
        )

        List {
            Section {
                if !deskIsEmpty {
                    DeskSection(items: allItemsByDate, finishing: $finishing, onOpen: open)
                        .listRowInsets(rowInsets)
                }
                if !notes.isEmpty {
                    RecentNotesSection(notes: notes, onOpen: open)
                        .listRowInsets(rowInsets)
                }
                if deskIsEmpty && notes.isEmpty {
                    TodayStart(showsButton: inboxItems.isEmpty) { showCaptureSheet = true }
                        .listRowInsets(rowInsets)
                }
            }
            .listRowSeparator(.hidden)
            .listSectionSeparator(.hidden)
            .listRowBackground(Color.bgPrimary)

            inboxSection
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(Color.bgPrimary)
        .navigationTitle("Today")
        .navigationDestination(for: MobileItemRoute.self) { route in
            MobileItemRouteDestinationView(route: route)
                .remembersOpenPiece(route.id, in: .home)
        }
        .remembersPushedPiece(deskItem?.id, in: .home)
        .navigationDestination(item: $deskItem) { item in
            MobileItemRouteDestinationView(route: MobileItemRoute(id: item.id))
        }
        .toolbar {
            // The iPad's sidebar has its own Add button.
            if horizontalSizeClass == .compact {
                ToolbarItem(placement: .primaryAction) {
                    Button { showCaptureSheet = true } label: {
                        Image(systemName: "plus")
                    }
                    .accessibilityLabel("Add a link or note")
                }
            }
            ToolbarItem(placement: .primaryAction) {
                Button {
                    // The root view owns the one search sheet.
                    NotificationCenter.default.post(name: .groveToggleSearch, object: nil)
                } label: {
                    Image(systemName: "magnifyingglass")
                }
                .accessibilityLabel("Search")
                .keyboardShortcut("f", modifiers: .command)
            }
        }
        .sheet(isPresented: $showCaptureSheet) {
            CaptureSheetView()
        }
        .sheet(item: $itemToAssign) { item in
            boardPickerSheet(for: item)
        }
        .finishReadingSheet(item: $finishing, onOpenItem: open)
        .onChange(of: ReadingDesk.lead(in: allItemsByDate)?.id) {
            ReadingWidget.refresh(from: allItemsByDate)
        }
    }

    // MARK: - Inbox section

    @ViewBuilder
    private var inboxSection: some View {
        if !inboxItems.isEmpty {
            Section {
                InboxLine(count: inboxItems.count, isExpanded: $isInboxExpanded)
                    .listRowInsets(EdgeInsets(
                        top: 0,
                        leading: LayoutDimensions.contentPaddingH,
                        bottom: 0,
                        trailing: LayoutDimensions.contentPaddingH
                    ))
                    .listRowBackground(Color.bgPrimary)
                    .listRowSeparator(.hidden)

                ForEach(isInboxExpanded ? inboxItems : []) { item in
                    openItemRow(item: item) {
                        MobileInboxCard(item: item)
                    }
                    .alignmentGuide(.listRowSeparatorLeading) { dimensions in
                        dimensions[.leading]
                    }
                    .listRowBackground(Color.bgPrimary)
                    // Same edge as the desk and the Inbox line above.
                    .listRowInsets(EdgeInsets(
                        top: Spacing.xsm,
                        leading: LayoutDimensions.contentPaddingH,
                        bottom: Spacing.xsm,
                        trailing: LayoutDimensions.contentPaddingH
                    ))
                    .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                        Button {
                            keepItem(item)
                        } label: {
                            Label("Keep", systemImage: "checkmark.circle")
                        }
                        .tint(Color.textPrimary)

                        Button {
                            itemToAssign = item
                        } label: {
                            Label("Board", systemImage: "folder")
                        }
                        .tint(Color.textSecondary)
                    }
                    .swipeActions(edge: .leading, allowsFullSwipe: true) {
                        Button(role: .destructive) {
                            dismissItem(item)
                        } label: {
                            Label("Drop", systemImage: "xmark")
                        }
                        .tint(Color.textTertiary)
                    }
                }
            }
            .listSectionSeparator(.hidden)
        }
    }

    // MARK: - Board picker sheet

    /// The app's one board picker, led by the item's stored suggestion.
    private func boardPickerSheet(for item: Item) -> some View {
        let decision = BoardSuggestionMetadata.decision(from: item)
        return BoardPickerView(
            boards: boards,
            mode: .add,
            suggestedName: decision?.suggestedName ?? item.suggestedBoard ?? "",
            recommendedBoardID: decision?.recommendedBoardID,
            alternativeBoardIDs: decision?.alternativeBoardIDs ?? [],
            onSelect: { board in
                assignToBoard(item, board: board)
            },
            onCreate: { name in
                createBoard(named: name, for: item)
            }
        )
    }

    // MARK: - Inbox triage actions

    private func keepItem(_ item: Item) {
        #if os(iOS)
        let generator = UIImpactFeedbackGenerator(style: .medium)
        generator.impactOccurred()
        #endif
        withAnimation(reduceMotion ? nil : .default) {
            item.status = .active
            item.updatedAt = .now
            try? modelContext.save()
        }
    }

    private func dismissItem(_ item: Item) {
        #if os(iOS)
        let generator = UIImpactFeedbackGenerator(style: .rigid)
        generator.impactOccurred()
        #endif
        withAnimation(reduceMotion ? nil : .default) {
            item.status = .dismissed
            item.updatedAt = .now
            try? modelContext.save()
        }
    }

    private func assignToBoard(_ item: Item, board: Board) {
        #if os(iOS)
        let generator = UINotificationFeedbackGenerator()
        generator.notificationOccurred(.success)
        #endif
        BoardSuggestionMetadata.clearPendingSuggestion(on: item)
        let viewModel = ItemViewModel(modelContext: modelContext)
        viewModel.assignToBoard(item, board: board)
    }

    private func createBoard(named name: String, for item: Item) {
        let cleaned = BoardSuggestionEngine.cleanedBoardName(name)
        guard !cleaned.isEmpty else { return }
        if let existing = boards.first(where: {
            $0.title.localizedCaseInsensitiveCompare(cleaned) == .orderedSame
        }) {
            assignToBoard(item, board: existing)
        } else {
            let board = Board(title: cleaned)
            board.sortOrder = (boards.map(\.sortOrder).max() ?? -1) + 1
            modelContext.insert(board)
            assignToBoard(item, board: board)
        }
    }

    /// Opens an item the way `openItemRow` does, for content that has its
    /// own buttons.
    private func open(_ item: Item) {
        if let onOpenItem {
            onOpenItem(item)
        } else if let selectedItem, let openedItem {
            selectedItem.wrappedValue = item
            openedItem.wrappedValue = item
        } else if let readerCoordinator {
            readerCoordinator.selectedItem = item
            readerCoordinator.openedItem = item
        } else {
            deskItem = item
        }
    }

    @ViewBuilder
    private func openItemRow<Content: View>(item: Item, @ViewBuilder content: () -> Content) -> some View {
        if let onOpenItem {
            Button {
                onOpenItem(item)
            } label: {
                content()
            }
            .buttonStyle(.plain)
        } else if let selectedItem, let openedItem {
            Button {
                selectedItem.wrappedValue = item
                openedItem.wrappedValue = item
            } label: {
                content()
            }
            .buttonStyle(.plain)
        } else if let coordinator = readerCoordinator {
            Button {
                coordinator.selectedItem = item
                coordinator.openedItem = item
            } label: {
                content()
            }
            .buttonStyle(.plain)
        } else {
            NavigationLink(value: MobileItemRoute(id: item.id)) {
                content()
            }
            .buttonStyle(.plain)
        }
    }
}
