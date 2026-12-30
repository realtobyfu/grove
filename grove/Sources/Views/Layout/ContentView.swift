import SwiftUI
import SwiftData
#if os(macOS)
import AppKit

/// Hands back the AppKit window a SwiftUI view is hosted in. Window-level
/// notifications are broadcast for every window, so anything that reacts to
/// one needs to know which window is its own.
struct HostWindowReader: NSViewRepresentable {
    var onResolve: (NSWindow?) -> Void

    func makeNSView(context: Context) -> NSView {
        let view = WindowTrackingView()
        view.onResolve = onResolve
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        (nsView as? WindowTrackingView)?.onResolve = onResolve
    }
}

private final class WindowTrackingView: NSView {
    var onResolve: ((NSWindow?) -> Void)?

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        onResolve?(window)
    }
}
#endif

/// macOS sidebar destinations. `.home` is the Today page; the case keeps its
/// name so the stored "home" value stays stable.
enum SidebarItem: Hashable, Codable {
    case home
    case questions
    case newsletters
    case library
    case board(UUID)

    /// String encoding for @SceneStorage persistence.
    var sceneStorageValue: String {
        switch self {
        case .home: "home"
        case .newsletters: "newsletters"
        case .questions: "questions"
        case .library: "library"
        case .board(let id): "board:\(id.uuidString)"
        }
    }

    /// Decode from @SceneStorage string. Returns nil for invalid values.
    /// "inbox" and "settings" were destinations once; they land on Today.
    init?(sceneStorageValue: String) {
        if sceneStorageValue == "home" { self = .home }
        else if sceneStorageValue == "inbox" { self = .home }
        else if sceneStorageValue == "newsletters" { self = .newsletters }
        else if sceneStorageValue == "questions" { self = .questions }
        else if sceneStorageValue == "library" { self = .library }
        else if sceneStorageValue == "settings" { self = .home }
        else if sceneStorageValue.hasPrefix("board:"),
                let uuid = UUID(uuidString: String(sceneStorageValue.dropFirst(6))) {
            self = .board(uuid)
        } else {
            return nil
        }
    }
}

struct ContentView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(OnboardingService.self) private var onboarding
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Query(sort: Board.inOrder) private var boards: [Board]
    @Query private var allItemsForOnboarding: [Item]
    @Query private var allConversationsForOnboarding: [Conversation]
    @State private var viewModel = ContentViewModel()
    /// How far the page moves down for the line Add opened.
    @State private var addLineHeight: CGFloat = 0
    @State private var isShowingSearchResults = false
    /// Goes up when a new note is asked for while another one is open.
    @State private var writeSession = 0
    #if os(macOS)
    @State private var window: NSWindow? = nil
    @State private var isFullScreen = false
    @AppStorage("grove.sidebar.width") private var sidebarWidth = 240.0
    #endif

    var syncService: SyncService

    private var isReadingSurface: Bool {
        viewModel.openedItem != nil && (viewModel.isArticleWebViewActive || viewModel.isPDFReaderActive)
    }

    private var currentBoardID: UUID? {
        if case .board(let boardID) = viewModel.selection {
            return boardID
        }
        return nil
    }

    private var searchScopeBoard: Board? {
        if case .board(let boardID) = viewModel.selection {
            return boards.first(where: { $0.id == boardID })
        }
        return nil
    }

    private var onboardingCaptureCompleted: Bool {
        !allItemsForOnboarding.isEmpty
    }

    private var onboardingOrganizeCompleted: Bool {
        allItemsForOnboarding.contains { !$0.boards.isEmpty }
    }

    private var onboardingChatCompleted: Bool {
        allConversationsForOnboarding.contains { conversation in
            conversation.messages.contains { $0.role == .user }
        }
    }

    var body: some View {
        layout(sidebarSelection: Binding(
            get: { viewModel.selection },
            set: { viewModel.show($0) }
        ))
        .frame(minWidth: 900, minHeight: 600)
        .modifier(NewBoardSheet())
        #if os(macOS)
        .background {
            HostWindowReader { resolved in
                guard resolved !== window else { return }
                window = resolved
                isFullScreen = resolved?.styleMask.contains(.fullScreen) ?? false
            }
            .frame(width: 0, height: 0)
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didEnterFullScreenNotification)) { note in
            guard let transitioned = note.object as? NSWindow, transitioned === window else { return }
            isFullScreen = true
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didExitFullScreenNotification)) { note in
            guard let transitioned = note.object as? NSWindow, transitioned === window else { return }
            isFullScreen = false
        }
        #endif
        .modifier(ContentViewEventHandlers(
            viewModel: viewModel,
            searchScopeBoard: searchScopeBoard,
            boards: boards,
            modelContext: modelContext
        ))
        .onChange(of: viewModel.openedItem) {
            if let item = viewModel.openedItem, item.type == .note {
                viewModel.writePanelEditItem = item
                viewModel.selectedItem = item
                viewModel.openedItem = nil
                withAnimation(RightRailMetrics.widthChange) {
                    viewModel.showWritePanel = true
                }
            } else if let item = viewModel.openedItem, !item.reflections.isEmpty {
                // Save current panel state and collapse for reader (only when item has reflections)
                viewModel.enterFocusMode()
            } else if viewModel.openedItem == nil {
                viewModel.isArticleWebViewActive = false
                viewModel.isPDFReaderActive = false
                if viewModel.savedColumnVisibility != nil {
                    // Restore saved panel state when leaving reader
                    viewModel.exitFocusMode()
                }
                // The details belong to the piece that was open.
                viewModel.inspectorUserOverride = nil
            }
        }
        // Any route that brings chat forward (menu, deep link, "discuss",
        // a started conversation) takes the rail from the writer: there is
        // only ever one trailing column.
        .onChange(of: viewModel.showChatPanel) {
            if viewModel.showChatPanel { closeWritePanelForRail() }
        }
        .onChange(of: viewModel.selectedConversation) {
            if viewModel.selectedConversation != nil { closeWritePanelForRail() }
        }
        .onChange(of: viewModel.showWritePanel) {
            if !viewModel.showWritePanel {
                viewModel.writePanelPrompt = nil
                viewModel.writePanelEditItem = nil
            }
        }
        .onAppear {
            refreshOnboardingState()
        }
        .onChange(of: allItemsForOnboarding.count) {
            refreshOnboardingState()
        }
        .onChange(of: boards.count) {
            refreshOnboardingState()
        }
        .onChange(of: onboardingOrganizeCompleted) {
            refreshOnboardingState()
        }
        .onChange(of: onboardingChatCompleted) {
            refreshOnboardingState()
        }
    }

    // MARK: - Window

    #if os(macOS)
    /// Sidebar and page side by side, up to the top edge of the window. The
    /// system's split view would bring its glass panel and toolbar with it.
    private func layout(sidebarSelection: Binding<SidebarItem?>) -> some View {
        GeometryReader { proxy in
            let titleBar = proxy.safeAreaInsets.top
            let barHeight = titleBar > 0 && !isFullScreen ? titleBar : WindowChrome.defaultHeight
            HStack(spacing: 0) {
                if viewModel.isSidebarShown {
                    SidebarView(
                        selection: sidebarSelection,
                        barHeight: barHeight,
                        leadingInset: isFullScreen ? Spacing.sm : WindowChrome.windowButtonsInset,
                        onHide: { viewModel.toggleSidebar() }
                    )
                    .frame(width: sidebarWidth)
                    .transition(reduceMotion ? .opacity : .move(edge: .leading))
                    SidebarDivider(width: $sidebarWidth)
                }
                detailZStack
                    .environment(\.windowChrome, chrome(barHeight: barHeight))
                    .clipped()
            }
            .background(Color.bgPrimary)
            .ignoresSafeArea(.container, edges: .top)
        }
    }

    private func chrome(barHeight: CGFloat) -> WindowChrome {
        let clearsWindowButtons = !viewModel.isSidebarShown && !isFullScreen
        return WindowChrome(
            height: barHeight,
            leadingInset: clearsWindowButtons ? WindowChrome.windowButtonsInset : Spacing.sm,
            isSidebarShown: viewModel.isSidebarShown,
            isItemOpen: viewModel.openedItem != nil,
            isChatShown: viewModel.rightRailMode == .dialectics,
            toggleSidebar: { viewModel.toggleSidebar() },
            goBack: { viewModel.openedItem = nil },
            toggleChat: { viewModel.toggleChatPanel() },
            toggleDetails: { viewModel.toggleInspector() }
        )
    }
    #else
    private func layout(sidebarSelection: Binding<SidebarItem?>) -> some View {
        detailZStack
    }
    #endif

    // MARK: - Detail Layout

    private var detailZStack: some View {
        ZStack {
            mainContentArea
            passageOverlay
            onboardingOverlay
        }
    }

    private var mainContentArea: some View {
        GeometryReader { geo in
            HStack(spacing: 0) {
                VStack(spacing: 0) {
                    // The reader and the PDF pane carry the window's controls
                    // in their own row.
                    if !isReadingSurface { WindowBar() }
                    // One place for the page whatever it shows: a second branch
                    // here would build the reader anew as it opens its text.
                    ZStack(alignment: .top) {
                        detailContent
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .padding(.top, isReadingSurface ? 0 : pageLineHeight)
                            .accessibilityHidden(isShowingSearchResults)
                        // Over the text of an open piece, so its row stays put.
                        pageLine.belowWindowBar(isReadingSurface)
                    }
                    .clipped()
                }

                sidePanel(availableWidth: geo.size.width)
            }
        }
    }

    // MARK: - Add and Search

    private var isAddLineShown: Bool {
        viewModel.showCaptureOverlay && viewModel.captureLink?.passage == nil
    }

    private var pageLineHeight: CGFloat {
        if viewModel.showSearch { return PageLine<EmptyView>.height }
        return isAddLineShown ? max(addLineHeight, PageLine<EmptyView>.height) : 0
    }

    /// Search or Add, at the top of the page. Only one is open at a time.
    @ViewBuilder
    private var pageLine: some View {
        @Bindable var vm = viewModel
        if viewModel.showSearch {
            SearchOverlayView(
                isPresented: $vm.showSearch,
                isShowingResults: $isShowingSearchResults,
                initialQuery: viewModel.searchPrefill,
                scopeBoard: searchScopeBoard,
                onSelectItem: { item in
                    viewModel.selectedItem = item
                    viewModel.openedItem = item
                },
                onSelectBoard: { board in
                    // Also leaves a piece opened from this same board.
                    viewModel.show(.board(board.id))
                }
            )
            // A second search link while this is open searches again.
            .id(viewModel.searchPrefill)
            .transition(.opacity)
        } else if isAddLineShown {
            CaptureBarOverlayView(
                isPresented: $vm.showCaptureOverlay,
                hasDraft: $vm.captureHasDraft,
                currentBoardID: currentBoardID,
                link: viewModel.captureLink
            )
            // A second link while the line is open starts it again.
            .id(viewModel.captureLink)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { addLineHeight = $0 }
            .transition(.opacity)
        }
    }

    /// A passage sent from a browser, to look over before it is saved.
    @ViewBuilder
    private var passageOverlay: some View {
        if viewModel.showCaptureOverlay, !isAddLineShown {
            Color.black.opacity(0.2)
                .ignoresSafeArea()
                .onTapGesture {
                    guard !viewModel.captureHasDraft else { return }
                    withAnimation(.easeOut(duration: 0.2)) {
                        viewModel.showCaptureOverlay = false
                    }
                }

            VStack {
                @Bindable var vm = viewModel
                CaptureBarOverlayView(
                    isPresented: $vm.showCaptureOverlay,
                    hasDraft: $vm.captureHasDraft,
                    currentBoardID: currentBoardID,
                    link: viewModel.captureLink
                )
                .id(viewModel.captureLink)
                .padding(.top, 80)
                Spacer()
            }
            .transition(reduceMotion ? .opacity : .opacity.combined(with: .move(edge: .top)))
        }
    }

    @ViewBuilder
    private var onboardingOverlay: some View {
        if onboarding.isPresented {
            OnboardingFlowView()
                .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.98)))
        }
    }

    // MARK: - Panels

    /// Close the writer because something else is taking the rail.
    private func closeWritePanelForRail() {
        guard viewModel.showWritePanel else { return }
        withAnimation(RightRailMetrics.widthChange) {
            viewModel.showWritePanel = false
        }
    }

    private func sidePanel(availableWidth: CGFloat) -> some View {
        @Bindable var vm = viewModel
        return RightRailContainer(
            mode: viewModel.rightRailMode,
            availableWidth: availableWidth,
            onCollapse: {
                switch viewModel.rightRailMode {
                case .writing: viewModel.showWritePanel = false
                case .dialectics: viewModel.showChatPanel = false
                default: viewModel.inspectorUserOverride = false
                }
            }
        ) { mode in
            Group {
                switch mode {
                case .writing:
                    NoteWriterPanelView(
                        isPresented: $vm.showWritePanel,
                        currentBoardID: currentBoardID,
                        prompt: viewModel.writePanelPrompt,
                        editingItem: viewModel.writePanelEditItem,
                        isSidePanel: true
                    ) { note in
                        viewModel.writePanelPrompt = nil
                        viewModel.writePanelEditItem = nil
                        viewModel.selectedItem = note
                    }
                    // A different note or prompt is a different writing session:
                    // rebuild the editor so it picks up the new content.
                    .id(WriteSessionKey(
                        editItemID: viewModel.writePanelEditItem?.id,
                        prompt: viewModel.writePanelPrompt,
                        session: writeSession
                    ))
                    // The note that was open is saved as it leaves.
                    .onReceive(NotificationCenter.default.publisher(for: .groveNewNote)) { _ in
                        viewModel.writePanelEditItem = nil
                        writeSession += 1
                    }
                case .dialectics:
                    DialecticalChatPanel(
                        selectedConversation: $vm.selectedConversation,
                        isVisible: $vm.showChatPanel,
                        currentBoard: searchScopeBoard,
                        onNavigateToItem: { item in
                            viewModel.selectedItem = item
                            viewModel.openedItem = item
                        }
                    )
                case .inspector:
                    if let inspectorItem = viewModel.inspectorItem {
                        InspectorPanelView(
                            item: inspectorItem,
                            onNavigateToItem: { target in
                                viewModel.selectedItem = target
                                viewModel.openedItem = target
                            },
                            onClose: { viewModel.toggleInspector() }
                        )
                    }
                default:
                    EmptyView()
                }
            }
            .belowWindowBar()
            .background(Color.bgInspector)
        }
    }

    private struct WriteSessionKey: Hashable {
        let editItemID: UUID?
        let prompt: String?
        let session: Int
    }

    // MARK: - Detail Content

    @ViewBuilder
    private var detailContent: some View {
        @Bindable var vm = viewModel
        if let openedItemValue = viewModel.openedItem {
            ItemReaderView(
                item: openedItemValue,
                isWebViewActive: $vm.isArticleWebViewActive,
                isPDFSurfaceActive: $vm.isPDFReaderActive,
                railYields: viewModel.readerRailYields,
                onClaimRail: { viewModel.claimRailForReader() },
                onNavigateToItem: { item in
                    viewModel.selectedItem = item
                    viewModel.openedItem = item
                }
            )
        } else {
            switch viewModel.selection {
            case .home:
                HomeView(selectedItem: $vm.selectedItem, openedItem: $vm.openedItem)
            case .questions:
                QuestionsView(
                    onOpenQuestion: { viewModel.selection = .board($0.id) },
                    onOpenItem: { item in
                        viewModel.selectedItem = item
                        viewModel.openedItem = item
                    }
                )
            case .library:
                LibraryView(selectedItem: $vm.selectedItem, openedItem: $vm.openedItem)
            case .newsletters:
                NewsletterInboxView { item in
                    viewModel.selectedItem = item
                    viewModel.openedItem = item
                }
            case .board(let boardID):
                if let board = boards.first(where: { $0.id == boardID }) {
                    BoardDetailView(board: board, selectedItem: $vm.selectedItem, openedItem: $vm.openedItem)
                } else {
                    PlaceholderView(icon: "square.grid.2x2", title: "Board", message: "Board not found.")
                }
            case nil:
                PlaceholderView(icon: "leaf", title: "Grove", message: "Select an item from the sidebar to get started.")
            }
        }
    }

    private func refreshOnboardingState() {
        onboarding.updateProgress(
            captureCompleted: onboardingCaptureCompleted,
            organizeCompleted: onboardingOrganizeCompleted,
            chatCompleted: onboardingChatCompleted
        )
        onboarding.evaluateAutoPresentation(
            itemCount: allItemsForOnboarding.count,
            boardCount: boards.count
        )
    }
}

#if os(macOS)
/// The hairline beside the sidebar. Dragging it sets the sidebar's width.
private struct SidebarDivider: View {
    @Binding var width: Double
    @State private var startWidth: Double?
    @State private var hasPushedCursor = false

    var body: some View {
        Rectangle()
            .fill(Color.borderPrimary)
            .frame(width: 1)
            .overlay {
                Color.clear
                    .frame(width: 9)
                    .contentShape(Rectangle())
                    .onHover(perform: showResizeCursor)
                    // Hiding the sidebar with the keys leaves no hover to end.
                    .onDisappear { showResizeCursor(false) }
                    .gesture(
                        // Global, because the line moves under the pointer.
                        DragGesture(coordinateSpace: .global)
                            .onChanged { value in
                                let start = startWidth ?? width
                                startWidth = start
                                width = min(max(start + Double(value.translation.width), 200), 320)
                            }
                            .onEnded { _ in startWidth = nil }
                    )
            }
            .zIndex(1)
            .accessibilityHidden(true)
    }

    private func showResizeCursor(_ shows: Bool) {
        guard shows != hasPushedCursor else { return }
        hasPushedCursor = shows
        if shows { NSCursor.resizeLeftRight.push() } else { NSCursor.pop() }
    }
}
#endif

// MARK: - Placeholder View

struct PlaceholderView: View {
    let icon: String
    let title: String
    let message: String

    var body: some View {
        VStack(spacing: Spacing.md) {
            Image(systemName: icon)
                .font(.system(size: 48))
                .foregroundStyle(Color.textTertiary)
            Text(title)
                .font(.groveItemTitle)
            Text(message)
                .font(.groveBody)
                .foregroundStyle(Color.textSecondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// ⌘⇧B. Here and not in the sidebar, which can be hidden when it is pressed.
/// A modifier of its own: `ContentView.body` is as long as the compiler takes.
private struct NewBoardSheet: ViewModifier {
    @Environment(\.modelContext) private var modelContext
    @State private var isShown = false

    func body(content: Content) -> some View {
        content
            .onReceive(NotificationCenter.default.publisher(for: .groveNewBoard)) { _ in
                isShown = true
            }
            .sheet(isPresented: $isShown) {
                BoardEditorSheet { title, icon, color in
                    BoardViewModel(modelContext: modelContext).createBoard(title: title, icon: icon, color: color)
                }
            }
    }
}
