#if os(macOS)
import AppKit
#endif
import SwiftUI
import SwiftData

struct ItemReaderView: View {
    @Bindable var item: Item
    @Binding var isWebViewActive: Bool
    // Optional so hosts that don't manage window chrome (iPad) can omit it.
    var isPDFSurfaceActive: Binding<Bool>? = nil
    var alwaysShowReflectionPanel: Bool = false
    /// True while the window's own rail is showing something (writing, chat,
    /// the inspector). The reader's reflections rail then resolves to
    /// `.hidden`, so there is never a second trailing column; it returns as
    /// soon as the window's rail closes.
    var railYields: Bool = false
    /// Asks the host to clear its rail when the reader needs its own.
    var onClaimRail: (() -> Void)? = nil
    var onNavigateToItem: ((Item) -> Void)?
    @Environment(\.modelContext) private var modelContext

    /// Holds the one view model of the open item. Kept in a class so that it
    /// can be stored at once: stored a turn later, a redraw in between made a
    /// second one, and what the first was told, such as to open the text, was
    /// lost.
    private final class ViewModelHolder {
        var current: ItemReaderViewModel?
        /// The piece that was open before, until its editor has been closed.
        var previous: ItemReaderViewModel?
    }
    @State private var holder = ViewModelHolder()

    // Pure UI state (stays in the View)
    @State private var draggingBlock: ReflectionBlock?
    @State private var showDeleteConfirmation = false
    /// Presented from here because writing a sentence can switch the overview
    /// between its two layouts.
    @State private var finishing: Item?
    @FocusState private var isNewReflectionFocused: Bool

    private var viewModel: ItemReaderViewModel {
        if let current = holder.current, current.item.id == item.id { return current }
        let newVM = ItemReaderViewModel(item: item, modelContext: modelContext, onNavigateToItem: onNavigateToItem)
        newVM.onClaimRail = onClaimRail
        holder.previous = holder.current
        holder.current = newVM
        return newVM
    }

    var body: some View {
        let vm = viewModel
        ZStack(alignment: .topTrailing) {
            // The web pane renders in ONE structural position regardless of
            // whether the reflections rail is up — the rail collapses to
            // .hidden instead of the layout switching branches. A branch flip
            // here would give the panel a fresh identity and wipe its web
            // navigation state mid-highlight.
            if vm.showPDFReader, vm.isPDFItem {
                // A document reads in PDFKit, in the pane the web view would
                // have occupied — the rail beside it does not move for it.
                readerPaneLayout(vm: vm) {
                    PDFReaderPanel(
                        item: vm.item,
                        onExit: { withAnimation(.easeOut(duration: 0.2)) { vm.showPDFReader = false } },
                        onTextSelected: { vm.webSelectedText = $0 },
                        onOpenItem: vm.onNavigateToItem,
                        onShowReflections: vm.isReflectionPanelCollapsed && !vm.sortedReflections.isEmpty
                            ? { vm.expandReflectionPanel() } : nil
                    )
                }
            } else if vm.showArticleWebView, let url = vm.readerWebURL {
                readerPaneLayout(vm: vm) {
                    ItemReaderWebViewPanel(vm: vm, url: url, focusTrigger: focusReflectionEditor)
                }
            } else if shouldShowSplitLayout(vm) {
                splitLayout(vm: vm)
            } else {
                singleColumnLayout(vm: vm)
            }
        }
        .overlay(alignment: .bottom) {
            // Native-content highlight actions. The web panel shows its own
            // bar internally, so this only covers non-web selections.
            // The PDF pane reports its selection here and takes this bar.
            if !vm.showArticleWebView, let selection = vm.highlightableSelection {
                HighlightActionBarOverlay(vm: vm, selection: selection, focusTrigger: focusReflectionEditor)
            }
        }
        .animation(
            .easeOut(duration: 0.15),
            value: !vm.showArticleWebView && vm.highlightableSelection != nil
        )
        .onAppear {
            vm.migrateLegacyOverviewIfNeeded()
            vm.backfillThumbnailIfNeeded()
            openSourceFirst(vm)
        }
        // Back, or another page, with the editor open.
        .onDisappear { holder.current?.leaveReflectionEditor() }
        .onReceive(NotificationCenter.default.publisher(for: .groveOpenReflectMode)) { _ in
            // An editor already open behind the window's rail: Reflect brings
            // it back rather than closing it out of sight.
            if railYields, vm.showReflectionEditor {
                onClaimRail?()
                return
            }
            vm.toggleReflectionEditor(focusTrigger: focusReflectionEditor)
        }
        .onChange(of: item.id) {
            holder.previous?.leaveReflectionEditor()
            holder.previous = nil
            // Reset first, then decide: the reset closes the web pane, so an
            // auto-open registered ahead of it would be undone by it.
            vm.resetOnItemChange()
            vm.migrateLegacyOverviewIfNeeded()
            openSourceFirst(vm)
        }
        .onChange(of: vm.showArticleWebView) {
            isWebViewActive = vm.showArticleWebView
            if !vm.showArticleWebView { vm.closeFindBar() }
        }
        .onChange(of: vm.showPDFReader) {
            isPDFSurfaceActive?.wrappedValue = vm.showPDFReader
            vm.webSelectedText = nil
        }
        .onChange(of: vm.isPDFItem) { _, isPDF in
            // The metadata enricher can discover a PDF after the reader has
            // already opened the web pane (an extension-less URL reads as an
            // article until the response's content type comes back). When it
            // lands, `readerWebURL` goes nil and the web branch would fall
            // through to the overview, yanking the reader out of the document
            // mid-read. Hand the read to the PDF pane instead.
            guard isPDF, vm.showArticleWebView else { return }
            withAnimation(.easeOut(duration: 0.2)) {
                vm.showArticleWebView = false
                vm.showPDFReader = true
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .groveFindInArticle)) { _ in
            vm.showFindBar.toggle()
            if !vm.showFindBar { vm.closeFindBar() }
        }
        .alert("Delete this reflection?", isPresented: $showDeleteConfirmation) {
            Button("Cancel", role: .cancel) {
                vm.cancelDeleteBlock()
            }
            Button("Delete", role: .destructive) {
                vm.confirmDeleteBlock()
            }
        } message: {
            Text("It cannot be brought back.")
        }
        .onChange(of: vm.blockToDelete != nil) { _, hasBlock in
            if hasBlock { showDeleteConfirmation = true }
        }
        .finishReadingSheet(item: $finishing, onOpenItem: onNavigateToItem)
    }

    private func shouldShowSplitLayout(_ vm: ItemReaderViewModel) -> Bool {
        let panelIsNeeded = alwaysShowReflectionPanel || !vm.sortedReflections.isEmpty || vm.showReflectionEditor
        return panelIsNeeded && !vm.isReflectionPanelCollapsed
    }

    /// The reader rail's mode when it is wanted: `.hidden` while the
    /// window's rail holds the one trailing column.
    private func readerRailMode(_ vm: ItemReaderViewModel) -> RightRailMode {
        if railYields { return .hidden }
        return vm.showReflectionEditor ? .reflectionEditor : .reflections
    }

    // MARK: - Reader Pane Layout (source pane + optional rail, one identity)

    /// Hosts a full-bleed source pane — the web view, or PDFKit for a document
    /// — beside the rail. The pane is ALWAYS at the same structural position;
    /// when no reflections exist and no editor is open the rail mode is
    /// .hidden (0pt) rather than a different layout branch, so highlighting
    /// from the pane never remounts it.
    private func readerPaneLayout<Pane: View>(
        vm: ItemReaderViewModel,
        @ViewBuilder pane: () -> Pane
    ) -> some View {
        let paneContent = pane()
        return GeometryReader { geo in
            let railMode: RightRailMode = shouldShowSplitLayout(vm)
                ? readerRailMode(vm)
                : .hidden

            HStack(spacing: 0) {
                paneContent
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.bgPrimary)

                RightRailContainer(
                    mode: railMode,
                    availableWidth: geo.size.width,
                    onCollapse: {
                        if vm.showReflectionEditor {
                            vm.closeReflectionEditor()
                        }
                        vm.isReflectionPanelCollapsed = true
                    }
                ) { mode in
                    switch mode {
                    case .reflectionEditor:
                        reflectionEditorPanel(vm: vm)
                    case .reflections:
                        ReflectionsListPanel(vm: vm, draggingBlock: $draggingBlock, focusTrigger: focusReflectionEditor)
                    default:
                        EmptyView()
                    }
                }
                .belowWindowBar()
                .frame(maxHeight: .infinity)
                .background(Color.bgPrimary)
            }
        }
    }

    // MARK: - Split Layout (Modes B and C)

    @ViewBuilder
    private func splitLayout(vm: ItemReaderViewModel) -> some View {
        GeometryReader { geo in
            // Reflections list and reflection editor are two modes of the one
            // rail, at one width — the swap is a crossfade, not a resize, so
            // the article never re-wraps for it and there is no blank frame
            // between the old panel leaving and the new one arriving.
            let railMode = readerRailMode(vm)

            HStack(spacing: 0) {
                ScrollView {
                    // Fixed measure, flexible gutters: a rail width
                    // change is absorbed either side of the text
                    // instead of re-flowing it.
                    ReaderMeasureColumn {
                        VStack(alignment: .leading, spacing: 0) {
                            ItemReaderHeaderView(vm: vm, onExport: { ItemExportAction.exportAsMarkdown(item) }, onFinish: { finishing = item })
                            coverImage(vm: vm)
                            Divider().padding(.horizontal)
                            sourceContent(vm: vm).padding()
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color.bgPrimary)

                RightRailContainer(
                    mode: railMode,
                    availableWidth: geo.size.width,
                    onCollapse: {
                        if vm.showReflectionEditor {
                            vm.closeReflectionEditor()
                        }
                        vm.isReflectionPanelCollapsed = true
                    }
                ) { mode in
                    switch mode {
                    case .reflectionEditor:
                        reflectionEditorPanel(vm: vm)
                    case .reflections:
                        ReflectionsListPanel(vm: vm, draggingBlock: $draggingBlock, focusTrigger: focusReflectionEditor)
                    default:
                        EmptyView()
                    }
                }
                .frame(maxHeight: .infinity)
                .background(Color.bgPrimary)
            }
        }
    }

    // MARK: - Single Column Layout (Mode A)

    @ViewBuilder
    private func singleColumnLayout(vm: ItemReaderViewModel) -> some View {
        GeometryReader { geo in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ItemReaderHeaderView(vm: vm, onExport: { ItemExportAction.exportAsMarkdown(item) }, onFinish: { finishing = item })
                    coverImage(vm: vm)
                    Divider().padding(.horizontal)
                    sourceContent(vm: vm)
                        // Lines as wide as the window are hard to read.
                        .frame(maxWidth: RightRailMetrics.proseMeasure, alignment: .leading)
                        .padding()
                    Divider().padding(.horizontal)
                    if vm.isReflectionPanelCollapsed && !vm.sortedReflections.isEmpty {
                        InlineReflectionsSection(
                            vm: vm,
                            draggingBlock: $draggingBlock,
                            focusTrigger: focusReflectionEditor,
                            showExpandButton: true
                        )
                        .padding()
                    } else if vm.sortedReflections.isEmpty {
                        InlineReflectionsSection(
                            vm: vm,
                            draggingBlock: $draggingBlock,
                            focusTrigger: focusReflectionEditor
                        )
                        .padding()
                    }
                }
                // The parts bring 16 of their own; the title lines up with
                // the titles of the other pages.
                .padding(.horizontal, max(0, LayoutDimensions.contentPaddingH - Spacing.lg))
                .frame(width: geo.size.width)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .background(Color.bgPrimary)
    }

    // MARK: - Cover Image

    @ViewBuilder
    private func coverImage(vm: ItemReaderViewModel) -> some View {
        if let thumbnailData = vm.item.thumbnail {
            CoverImageView(
                imageData: thumbnailData,
                height: 200,
                showPlayOverlay: false,
                cornerRadius: 0,
                contentMode: vm.item.type == .article ? .fit : .fill
            )
            .padding(.horizontal)
            .onTapGesture {
                if vm.isPDFItem {
                    withAnimation(.easeOut(duration: 0.2)) {
                        vm.showPDFReader = true
                    }
                } else if vm.readerWebURL != nil {
                    withAnimation(.easeOut(duration: 0.2)) {
                        vm.showArticleWebView = true
                    }
                }
            }
        }
    }

    // MARK: - Source Content

    @ViewBuilder
    private func sourceContent(vm: ItemReaderViewModel) -> some View {
        if vm.item.type == .video, let videoURL = vm.localVideoURL {
            // Local video files are no longer played in Grove. Items saved
            // that way still open here and point back to the file on disk.
            VStack(alignment: .leading, spacing: Spacing.sm) {
                Text(vm.item.title)
                    .font(.groveItemTitle)
                    .foregroundStyle(Color.textPrimary)
                Text(videoURL.path)
                    .font(.groveMeta)
                    .foregroundStyle(Color.textSecondary)
                    .textSelection(.enabled)
                #if os(macOS)
                Button("Open in Finder") {
                    NSWorkspace.shared.activateFileViewerSelecting([videoURL])
                }
                #endif

                if let content = vm.item.content, !content.isEmpty {
                    Divider()
                    SelectableMarkdownView(markdown: content, onSelectText: { vm.webSelectedText = $0 })
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else if vm.item.type == .video, vm.remoteVideoEmbedURL != nil {
            // A video that lives on someone else's site plays in the web pane,
            // not here. The overview keeps whatever description was captured,
            // with one way back to the player above it — without this the
            // description branch below swallowed the item and the video was
            // unreachable from the overview.
            VStack(alignment: .leading, spacing: Spacing.md) {
                watchButton(vm: vm)

                if let content = vm.item.content, !content.isEmpty {
                    SelectableMarkdownView(markdown: content, onSelectText: { vm.webSelectedText = $0 })
                }
            }
        } else if vm.isEditingContent && vm.canEditContent {
            RichMarkdownEditor(
                text: Binding(
                    get: { vm.item.content ?? "" },
                    set: {
                        vm.item.content = $0.isEmpty ? nil : $0
                        vm.item.updatedAt = .now
                    }
                ),
                sourceItem: vm.item,
                minHeight: 200
            )
        } else if let content = vm.item.content, !content.isEmpty {
            if vm.item.hasLLMOverview {
                AIMetaLabel(text: "AI Overview")
                    .padding(.bottom, Spacing.xs)
            }

            SelectableMarkdownView(markdown: content, onSelectText: { vm.webSelectedText = $0 })
        } else if (vm.item.overview ?? "").isEmpty {
            VStack(alignment: .leading, spacing: Spacing.md) {
                if !vm.isPDFItem, vm.readerWebURL == nil {
                    Text("The text of this piece is not kept here.")
                        .font(.groveBody)
                        .foregroundStyle(Color.textSecondary)
                }
                if vm.isPDFItem || vm.readerWebURL != nil {
                    Button("Read it") {
                        withAnimation(.easeOut(duration: 0.2)) {
                            if vm.isPDFItem { vm.showPDFReader = true } else { vm.showArticleWebView = true }
                        }
                    }
                    .buttonStyle(.grove(.primary))
                }
            }
        }
    }

    /// The way back to a remote video's player from the item overview. Named
    /// with the host and, when it is known, the runtime — the same mono meta
    /// line the rest of the header speaks in.
    @ViewBuilder
    private func watchButton(vm: ItemReaderViewModel) -> some View {
        Button {
            withAnimation(.easeOut(duration: 0.2)) { vm.showArticleWebView = true }
        } label: {
            HStack(spacing: Spacing.xsm) {
                Image(systemName: "play.rectangle")
                    .font(.groveMeta)
                Text(vm.item.sourceURL.map { "Watch on \(domainFrom($0))" } ?? "Watch")
                    .font(.groveMeta)
                if let duration = vm.item.videoDurationLabel {
                    Text(duration)
                        .font(.groveMeta)
                        .monospacedDigit()
                        .foregroundStyle(Color.textTertiary)
                }
            }
            .foregroundStyle(Color.textSecondary)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Play in the reader")
    }

    // MARK: - Reflection Editor Panel (Mode C)

    @ViewBuilder
    private func reflectionEditorPanel(vm: ItemReaderViewModel) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if let block = vm.editingBlock {
                // Subtle top bar: type badge (left) + close button (right)
                HStack {
                    Menu {
                        ForEach(ReflectionBlockType.allCases, id: \.self) { type in
                            Button {
                                block.blockType = type
                                vm.item.updatedAt = .now
                            } label: {
                                Label(type.displayName, systemImage: type.systemImage)
                            }
                        }
                    } label: {
                        HStack(spacing: Spacing.xs) {
                            Image(systemName: block.blockType.systemImage)
                            Text(block.blockType.displayName)
                        }
                        .font(.groveMeta)
                        .foregroundStyle(Color.textTertiary)
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()

                    Spacer()

                    Button { vm.closeReflectionEditor() } label: {
                        Image(systemName: "xmark")
                            .font(.groveBody)
                            .foregroundStyle(Color.textMuted)
                            // A place to hit around the cross, which stays where it was.
                            #if os(iOS)
                            .frame(width: LayoutDimensions.minTouchTarget, height: LayoutDimensions.minTouchTarget)
                            .contentShape(Rectangle())
                            #else
                            .padding(Spacing.sm)
                            .contentShape(Rectangle())
                            .padding(-Spacing.sm)
                            #endif
                    }
                    .buttonStyle(.plain)
                    .keyboardShortcut(.return, modifiers: .command)
                    .help("Close (Esc)")
                    .accessibilityLabel("Close")
                }
                .padding(.leading, Spacing.xxl)
                .padding(.trailing, Spacing.md)
                .padding(.top, Spacing.xl)
                .padding(.bottom, Spacing.sm)

                // Highlight preview (if reflecting on selection)
                if let highlight = block.highlight, !highlight.isEmpty {
                    HighlightQuoteChip(
                        quote: highlight,
                        kicker: vm.articleURL != nil ? "From article" : "From source",
                        onJump: vm.articleURL != nil ? { vm.jumpToHighlight(highlight) } : nil
                    )
                    .padding(.horizontal, 40)
                    .padding(.bottom, Spacing.md)
                }

                // Editor -- fills remaining space
                RichMarkdownEditor(
                    text: Binding(
                        get: { block.content },
                        set: {
                            block.content = $0
                            vm.item.updatedAt = .now
                        }
                    ),
                    sourceItem: vm.item,
                    minHeight: 200,
                    proseMode: true
                )
                .focused($isNewReflectionFocused)
                .frame(maxHeight: .infinity, alignment: .top)
            }
        }
        #if os(macOS)
        // As in the note writer: what was written is kept.
        .onExitCommand { vm.closeReflectionEditor() }
        #endif
    }

    // MARK: - Focus Helper

    /// Opens on what the user saved the item for: the document of a PDF, the
    /// player of a remote video, the text of an article. The article pane
    /// shows Reader mode once a page has been extracted and returns to where
    /// reading stopped. Details and any older AI overview are one Back away.
    private func openSourceFirst(_ vm: ItemReaderViewModel) {
        if vm.isPDFItem {
            if !vm.showPDFReader { vm.showPDFReader = true }
            return
        }
        guard !vm.showArticleWebView, vm.readerWebURL != nil else { return }
        vm.showArticleWebView = true
    }

    private func focusReflectionEditor() {
        isNewReflectionFocused = true
    }

    // MARK: - Selection Helper

    /// Non-empty trimmed native-content selection, or nil.
}

// MARK: - Block Drop Delegate

struct BlockDropDelegate: DropDelegate {
    let targetBlock: ReflectionBlock
    let allBlocks: [ReflectionBlock]
    @Binding var draggingBlock: ReflectionBlock?
    let modelContext: ModelContext

    func performDrop(info: DropInfo) -> Bool {
        draggingBlock = nil
        return true
    }

    func dropEntered(info: DropInfo) {
        guard let dragging = draggingBlock, dragging.id != targetBlock.id else { return }

        guard let fromIndex = allBlocks.firstIndex(where: { $0.id == dragging.id }),
              let toIndex = allBlocks.firstIndex(where: { $0.id == targetBlock.id }) else { return }

        if fromIndex != toIndex {
            // Reorder positions
            var reordered = allBlocks
            let moved = reordered.remove(at: fromIndex)
            reordered.insert(moved, at: toIndex)

            for (index, block) in reordered.enumerated() {
                block.position = index
            }
            try? modelContext.save()
        }
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        DropProposal(operation: .move)
    }
}
