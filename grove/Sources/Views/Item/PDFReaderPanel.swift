import SwiftUI
import SwiftData
import PDFKit
#if os(macOS)
import AppKit
#else
import UIKit
#endif

// MARK: - PDF Reader Panel

/// The reading surface for an item whose source is a document.
///
/// It stands exactly where the web panel stands, so the notes column beside it
/// never moves. A PDF routed into a web view *looks* fine — WebKit's plugin
/// renders it — but selection, find, Reader mode and reading progress are all
/// silently dead there, which is the whole reason this exists.
struct PDFReaderPanel: View {
    let item: Item
    /// Back to the item overview. Absent on surfaces that already carry their
    /// own navigation (iOS pushes the reader as a screen of its own).
    var onExit: (() -> Void)? = nil
    /// The selected text as one line of prose; nil when nothing is selected.
    var onTextSelected: ((String?) -> Void)? = nil
    /// Opens another piece from the finish sheet.
    var onOpenItem: ((Item) -> Void)? = nil
    /// Brings back the reflections beside the page, while they are closed.
    var onShowReflections: (() -> Void)? = nil

    @Environment(\.modelContext) private var modelContext
    @Environment(\.openURL) private var openURL
    /// On the Mac the bar is also the top row of the window.
    @Environment(\.windowChrome) private var chrome

    private enum LoadState {
        case loading
        case loaded(PDFDocument)
        case failed
    }

    @State private var state: LoadState = .loading
    @State private var currentPageIndex = 0
    @State private var pageCount = 0
    /// Mirrors ItemReaderViewModel.updateReadingProgress: the model is only
    /// dirtied past a meaningful delta, so paging through a long document
    /// doesn't fan out an observation invalidation per page. Seeded from the
    /// stored value in `load()`, so the first write has to genuinely differ
    /// from what is already persisted.
    @State private var lastSavedProgress: Double = -1
    @State private var finishing: Item?
    /// Hides the blank paper around the text. App-wide: whoever wants bigger
    /// type in one paper wants it in the next.
    @AppStorage("grove.pdf.trimsMargins") private var trimsMargins = false

    private var highlights: [String] {
        // Sorted, because a relationship has no fixed order and a change in
        // order would redraw the marks and drop the current selection.
        item.reflections
            .sorted { $0.position < $1.position }
            .compactMap(\.highlight)
            .filter { !$0.isEmpty }
    }

    private var sourceURL: URL? {
        resolvedSourceURL(from: item.sourceURL)
    }

    /// Persisted 0–1 progress, in the same format the web reader writes.
    private var storedProgress: Double {
        item.readingProgress
    }

    var body: some View {
        VStack(spacing: 0) {
            if chrome != nil { windowRow } else { navBar }
            Divider()
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Color.bgPrimary)
        .task(id: item.id) { await load() }
        .finishReadingSheet(item: $finishing, onOpenItem: onOpenItem)
    }

    // MARK: - Nav Bar

    /// Page and file name, and the rest behind "…".
    private var windowRow: some View {
        HStack(spacing: Spacing.sm) {
            WindowBarLeading()
            Text(sourceURL?.lastPathComponent ?? item.title)
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer(minLength: Spacing.sm)
            if pageCount > 0 {
                Text("\(currentPageIndex + 1) / \(pageCount)")
                    .monospacedDigit()
                    .fixedSize()
                    .accessibilityLabel("Page \(currentPageIndex + 1) of \(pageCount)")
            }
            HStack(spacing: Spacing.xs) {
                WindowBarTrailing()
                PageMenu {
                    DeskMenuItems(item: item) { finishing = item }
                    Section {
                        Toggle("Trim Page Margins", isOn: $trimsMargins)
                            .disabled(pageCount == 0)
                        if sourceURL != nil {
                            Button("Open in Browser", systemImage: "arrow.up.right.square") { openInBrowser() }
                        }
                        if let onExit {
                            Button("Overview", systemImage: "doc.text", action: onExit)
                        }
                        if let chrome {
                            Button("Details", systemImage: "info.circle", action: chrome.toggleDetails)
                        }
                        if let onShowReflections {
                            Button("Show Reflections", systemImage: "sidebar.trailing", action: onShowReflections)
                        }
                    }
                }
            }
        }
        .font(.groveMeta)
        .foregroundStyle(Color.textTertiary)
        .padding(.trailing, Spacing.sm)
        .frame(height: chrome?.height)
        .background(Color.bgPrimary)
    }

    private var navBar: some View {
        HStack(spacing: Spacing.sm) {
            if let onExit {
                Button {
                    onExit()
                } label: {
                    HStack(spacing: Spacing.xs) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 11, weight: .medium))
                        Text("Overview")
                            .font(.groveMeta)
                    }
                    .foregroundStyle(Color.textSecondary)
                    #if os(iOS)
                    .frame(minHeight: LayoutDimensions.minTouchTarget)
                    #endif
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Back to overview")
                .accessibilityLabel("Back to overview")
            }

            Text(sourceURL?.lastPathComponent ?? item.title)
                .font(.groveMeta)
                .foregroundStyle(Color.textTertiary)
                .lineLimit(1)
                .truncationMode(.middle)

            Spacer()

            if pageCount > 0 {
                Text("\(currentPageIndex + 1) / \(pageCount)")
                    .font(.groveMeta)
                    .monospacedDigit()
                    .foregroundStyle(Color.textTertiary)
                    .accessibilityLabel("Page \(currentPageIndex + 1) of \(pageCount)")

                Button {
                    trimsMargins.toggle()
                } label: {
                    Image(systemName: "crop")
                        .font(.groveBody)
                        .foregroundStyle(trimsMargins ? Color.textPrimary : Color.textMuted)
                        #if os(iOS)
                        .frame(minWidth: LayoutDimensions.minTouchTarget, minHeight: LayoutDimensions.minTouchTarget)
                        #endif
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(trimsMargins ? "Show whole pages" : "Trim page margins")
                .accessibilityLabel("Trim page margins")
                .accessibilityAddTraits(trimsMargins ? .isSelected : [])
            }

            // Also when the document cannot be opened: it may have been read
            // on paper or in another app.
            if item.finishedAt == nil {
                Button("Finish") { finishing = item }
                    .buttonStyle(.grove(.secondary, size: .compact))
            }

            if sourceURL != nil {
                Button {
                    openInBrowser()
                } label: {
                    Image(systemName: "arrow.up.right.square")
                        .font(.groveBody)
                        .foregroundStyle(Color.textMuted)
                        #if os(iOS)
                        .frame(minWidth: LayoutDimensions.minTouchTarget, minHeight: LayoutDimensions.minTouchTarget)
                        #endif
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Open in browser")
                .accessibilityLabel("Open in browser")
            }
        }
        .padding(.horizontal, Spacing.md)
        .padding(.vertical, Spacing.xsm)
        .background(Color.bgCard)
    }

    // MARK: - Content

    @ViewBuilder
    private var content: some View {
        switch state {
        case .loading:
            statusColumn {
                ProgressView()
                    .controlSize(.small)
                    .tint(Color.textSecondary)
                Text("Fetching document\u{2026}")
                    .font(.groveMeta)
                    .foregroundStyle(Color.textTertiary)
            }
        case .failed:
            statusColumn {
                Text("This document could not be opened.")
                    .font(.groveMeta)
                    .foregroundStyle(Color.textTertiary)
                if sourceURL != nil {
                    Button {
                        openInBrowser()
                    } label: {
                        Text("Open in browser")
                            .font(.groveMeta)
                            .foregroundStyle(Color.textSecondary)
                            .underline()
                            #if os(iOS)
                            .frame(minHeight: LayoutDimensions.minTouchTarget)
                            #endif
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        case .loaded(let document):
            PDFDocumentView(
                document: document,
                initialProgress: storedProgress,
                highlights: highlights,
                trimsMargins: trimsMargins,
                onTextSelected: onTextSelected,
                onPageChanged: { index, count, persist in
                    currentPageIndex = index
                    pageCount = count
                    // Page changes during the restore settle are PDFKit's own
                    // relayout, not the reader's; persisting them would write
                    // page one over the place they left off.
                    if persist {
                        recordProgress(pageIndex: index, pageCount: count)
                    }
                }
            )
        }
    }

    @ViewBuilder
    private func statusColumn<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(spacing: Spacing.sm) {
            content()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.bgPrimary)
    }

    // MARK: - Loading

    /// The enricher normally caches the file while it pulls title and cover
    /// out of it, so opening is usually a disk read. Downloading here is the
    /// fallback for an item captured before that ran, or whose cache was
    /// cleared.
    private func load() async {
        lastSavedProgress = storedProgress

        if let cached = PDFMetadataService.cachedFileURL(itemID: item.id),
           let document = PDFDocument(url: cached) {
            state = .loaded(document)
            return
        }

        guard let url = sourceURL else {
            state = .failed
            return
        }

        state = .loading
        guard let extracted = await PDFMetadataService.downloadAndExtract(url: url, itemID: item.id),
              let document = PDFDocument(url: extracted.cachedFileURL) else {
            state = .failed
            return
        }

        if !item.isPDFCached {
            item.isPDFCached = true
            try? modelContext.save()
        }
        state = .loaded(document)
    }

    // MARK: - Reading Progress

    /// Page position as the same 0–1 fraction the web reader stores, so a
    /// document and an article report their progress in one currency.
    private func recordProgress(pageIndex: Int, pageCount: Int) {
        guard pageCount > 0 else { return }
        let fraction = min(max(Double(pageIndex) / Double(max(pageCount - 1, 1)), 0), 1)
        guard abs(fraction - lastSavedProgress) >= 0.05 || fraction >= 0.995 else { return }
        lastSavedProgress = fraction
        item.readingProgress = fraction
        item.lastReadAt = .now
        try? modelContext.save()
    }

    // MARK: - Actions

    private func openInBrowser() {
        guard let sourceURL else { return }
        #if os(macOS)
        NSWorkspace.shared.open(sourceURL)
        #else
        openURL(sourceURL)
        #endif
    }
}

// MARK: - PDFView Representable

/// PDFKit's view, in one representable for both platforms: continuous vertical
/// scrolling on the reader's own background, with no page shadows — the app has
/// no drop shadows anywhere else either.
private struct PDFDocumentView {
    let document: PDFDocument
    /// 0–1 fraction to open at, restored to the nearest page.
    let initialProgress: Double
    /// Saved quotes to mark. Marks are drawn on the document in memory; the
    /// file itself is never written.
    let highlights: [String]
    let trimsMargins: Bool
    var onTextSelected: ((String?) -> Void)?
    /// `(pageIndex, pageCount, persist)`. `persist` is false while the restore
    /// is still settling — the page counter may follow those reports, reading
    /// progress must not.
    var onPageChanged: ((Int, Int, Bool) -> Void)?

    @MainActor
    fileprivate func makePDFView(coordinator: Coordinator) -> PDFView {
        let view = PDFView()
        view.autoScales = true
        view.displayMode = .singlePageContinuous
        view.displayDirection = .vertical
        view.displaysPageBreaks = true
        view.backgroundColor = Self.paneBackground
        #if os(macOS)
        view.pageShadowsEnabled = false
        #endif
        view.document = document

        coordinator.onPageChanged = onPageChanged
        coordinator.onTextSelected = onTextSelected
        coordinator.attach(view)
        coordinator.setTrimmed(trimsMargins, in: view)
        coordinator.restore(progress: initialProgress, in: view)
        coordinator.show(highlights: highlights, in: view)
        return view
    }

    @MainActor
    fileprivate func updatePDFView(_ view: PDFView, coordinator: Coordinator) {
        coordinator.onPageChanged = onPageChanged
        coordinator.onTextSelected = onTextSelected
        if view.document !== document {
            coordinator.documentChanged()
            view.document = document
            coordinator.restore(progress: initialProgress, in: view)
        }
        // After this update, not during it: both make PDFKit report a page or
        // selection change, which writes view state.
        let trims = trimsMargins
        let quotes = highlights
        Task { @MainActor in
            coordinator.setTrimmed(trims, in: view)
            coordinator.show(highlights: quotes, in: view)
        }
    }

    #if os(macOS)
    private static var paneBackground: NSColor {
        NSColor(named: "bgPrimary") ?? .textBackgroundColor
    }
    #else
    private static var paneBackground: UIColor {
        UIColor(named: "bgPrimary") ?? .systemBackground
    }
    #endif

    // MARK: Coordinator

    @MainActor
    final class Coordinator {
        var onPageChanged: ((Int, Int, Bool) -> Void)?
        var onTextSelected: ((String?) -> Void)?
        private weak var view: PDFView?
        private var observer: NSObjectProtocol?
        private var selectionObserver: NSObjectProtocol?
        private var pendingRestoreIndex: Int?
        private var didRestore = false

        /// Reading progress is only written once the restore has settled:
        /// the corrective re-jump has run *and* enough time has passed since
        /// mount that the report can only be the reader's own doing. PDFKit
        /// emits a burst of page changes while it lays the document out, and
        /// every one of them looks like "the user is on page one".
        private static let settleWindow: TimeInterval = 0.6
        private var mountedAt = Date()
        private var didFinishRestoreJump = false

        private var mayPersistProgress: Bool {
            didFinishRestoreJump && Date().timeIntervalSince(mountedAt) >= Self.settleWindow
        }

        func attach(_ view: PDFView) {
            self.view = view
            guard observer == nil else { return }
            mountedAt = Date()
            observer = NotificationCenter.default.addObserver(
                forName: .PDFViewPageChanged,
                object: view,
                queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.reportPage() }
            }
            selectionObserver = NotificationCenter.default.addObserver(
                forName: .PDFViewSelectionChanged,
                object: view,
                queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.reportSelection() }
            }
        }

        // MARK: Selection and marks

        private var shownHighlights: [String] = []
        private var annotations: [(page: PDFPage, annotation: PDFAnnotation)] = []
        private var pageTexts: [Int: PDFTextMatch.Page] = [:]
        private var markTask: Task<Void, Never>?
        private var isTrimmed = false
        private var untrimmedBoxes: [Int: CGRect] = [:]

        private func reportSelection() {
            let text = view?.currentSelection?.string.map(PDFTextMatch.cleaned) ?? ""
            onTextSelected?(text.isEmpty ? nil : text)
        }

        func documentChanged() {
            markTask?.cancel()
            shownHighlights = []
            annotations = []
            pageTexts = [:]
            isTrimmed = false
            untrimmedBoxes = [:]
            didRestore = false
            // Page reports from the new document do not count until it settles.
            mountedAt = Date()
            didFinishRestoreJump = false
            pendingRestoreIndex = nil
        }

        /// Draws the saved quotes. Pages are read a few at a time so a long
        /// document stays responsive while it is searched.
        func show(highlights: [String], in view: PDFView) {
            guard highlights != shownHighlights, let document = view.document else { return }
            shownHighlights = highlights
            if view.currentSelection != nil { view.clearSelection() }

            markTask?.cancel()
            for (page, annotation) in annotations { page.removeAnnotation(annotation) }
            annotations = []
            guard !highlights.isEmpty else { return }

            markTask = Task { @MainActor [weak self] in
                var pending = highlights
                for index in 0..<document.pageCount where !pending.isEmpty {
                    guard let self, !Task.isCancelled else { return }
                    guard let page = document.page(at: index) else { continue }
                    let text = self.pageTexts[index] ?? PDFTextMatch.Page(page.string ?? "")
                    self.pageTexts[index] = text
                    pending.removeAll { quote in
                        guard let range = PDFTextMatch.range(of: quote, in: text),
                              let selection = page.selection(for: range) else { return false }
                        self.mark(selection, on: page)
                        return true
                    }
                    if index % 5 == 4 { await Task.yield() }
                }
            }
        }

        private func mark(_ selection: PDFSelection, on page: PDFPage) {
            for line in selection.selectionsByLine() {
                let annotation = PDFAnnotation(
                    bounds: line.bounds(for: page), forType: .highlight, withProperties: nil
                )
                #if os(macOS)
                annotation.color = NSColor.gray.withAlphaComponent(0.35)
                #else
                annotation.color = UIColor.gray.withAlphaComponent(0.35)
                #endif
                page.addAnnotation(annotation)
                annotations.append((page, annotation))
            }
        }

        // MARK: Margins

        /// Crops every page to the area the text uses. One area for the whole
        /// document, so pages keep their alignment and a figure wider than
        /// its page's text is safe if any sampled page is as wide.
        func setTrimmed(_ trimmed: Bool, in view: PDFView) {
            guard trimmed != isTrimmed, let document = view.document else { return }
            isTrimmed = trimmed
            let page = view.currentPage
            if trimmed {
                guard let area = textArea(of: document) else { return }
                for index in 0..<document.pageCount {
                    guard let page = document.page(at: index) else { continue }
                    let box = page.bounds(for: .cropBox)
                    let cropped = box.intersection(area)
                    guard !cropped.isNull, cropped.width > box.width * 0.4 else { continue }
                    untrimmedBoxes[index] = box
                    page.setBounds(cropped, for: .cropBox)
                }
            } else {
                for (index, box) in untrimmedBoxes {
                    document.page(at: index)?.setBounds(box, for: .cropBox)
                }
                untrimmedBoxes = [:]
            }
            view.layoutDocumentView()
            view.autoScales = true
            if let page { view.go(to: page) }
        }

        private func textArea(of document: PDFDocument) -> CGRect? {
            let count = document.pageCount
            guard count > 0 else { return nil }
            var area = CGRect.null
            for index in stride(from: 0, to: count, by: max(1, count / 24)) {
                guard let page = document.page(at: index),
                      let selection = page.selection(for: page.bounds(for: .cropBox)),
                      !(selection.string ?? "").isEmpty else { continue }
                area = area.union(selection.bounds(for: page))
            }
            return area.isNull ? nil : area.insetBy(dx: -14, dy: -14)
        }

        func detach() {
            if let observer {
                NotificationCenter.default.removeObserver(observer)
            }
            if let selectionObserver {
                NotificationCenter.default.removeObserver(selectionObserver)
            }
            markTask?.cancel()
            observer = nil
            selectionObserver = nil
            view = nil
        }

        /// Opens at the saved place, then repeats the jump once after the
        /// first layout pass: PDFKit re-lays out its scroll view when the
        /// document is first displayed and otherwise snaps back to page one.
        func restore(progress: Double, in view: PDFView) {
            guard !didRestore,
                  let document = view.document,
                  document.pageCount > 0 else { return }
            didRestore = true

            let lastIndex = document.pageCount - 1
            let target = Int((progress * Double(max(lastIndex, 1))).rounded())
            let clamped = min(max(target, 0), lastIndex)

            if clamped > 0 {
                pendingRestoreIndex = clamped
                go(to: clamped, in: view)
                MainActorTaskScheduler.schedule(after: .milliseconds(150)) { [weak self] in
                    self?.applyPendingRestore()
                }
            } else {
                // Nothing to re-jump to; only the settle window stands between
                // mount and the first honest report.
                didFinishRestoreJump = true
            }
            reportPage()
        }

        private func applyPendingRestore() {
            defer { didFinishRestoreJump = true }
            guard let index = pendingRestoreIndex, let view else { return }
            pendingRestoreIndex = nil
            if currentIndex(in: view) != index {
                go(to: index, in: view)
            }
            reportPage()
        }

        private func go(to index: Int, in view: PDFView) {
            guard let page = view.document?.page(at: index) else { return }
            view.go(to: page)
        }

        private func currentIndex(in view: PDFView) -> Int {
            guard let document = view.document, let page = view.currentPage else { return 0 }
            return document.index(for: page)
        }

        private func reportPage() {
            guard let view, let document = view.document else { return }
            onPageChanged?(currentIndex(in: view), document.pageCount, mayPersistProgress)
        }
    }
}

#if os(macOS)
extension PDFDocumentView: NSViewRepresentable {
    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> PDFView {
        makePDFView(coordinator: context.coordinator)
    }

    func updateNSView(_ nsView: PDFView, context: Context) {
        updatePDFView(nsView, coordinator: context.coordinator)
    }

    static func dismantleNSView(_ nsView: PDFView, coordinator: Coordinator) {
        coordinator.detach()
    }
}
#else
extension PDFDocumentView: UIViewRepresentable {
    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> PDFView {
        makePDFView(coordinator: context.coordinator)
    }

    func updateUIView(_ uiView: PDFView, context: Context) {
        updatePDFView(uiView, coordinator: context.coordinator)
    }

    static func dismantleUIView(_ uiView: PDFView, coordinator: Coordinator) {
        coordinator.detach()
    }
}
#endif
