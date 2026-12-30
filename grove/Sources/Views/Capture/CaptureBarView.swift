import SwiftUI
import SwiftData

// MARK: - Board Suggestion Banner

/// Non-blocking inline suggestion shown after auto-tagging proposes the best board action.
private struct BoardSuggestionBanner: View {
    let decision: BoardSuggestionDecision
    let onPrimary: () -> Void
    let onChoose: () -> Void
    let onDismiss: () -> Void

    private var headline: String {
        switch decision.mode {
        case .existing:
            return "Best fit: \"\(decision.suggestedName)\""
        case .create:
            return "Create board \"\(decision.suggestedName)\"?"
        }
    }

    private var primaryLabel: String {
        switch decision.mode {
        case .existing:
            return "Add"
        case .create:
            return "Create"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            HStack(spacing: Spacing.sm) {
                Image(systemName: "square.stack")
                    .font(.groveMeta)
                    .foregroundStyle(Color.textSecondary)

                Text(headline)
                    .font(.groveBodySmall)
                    .foregroundStyle(Color.textPrimary)
                    .lineLimit(1)

                Spacer(minLength: 0)

                Button {
                    onDismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.groveMeta)
                        .foregroundStyle(Color.textTertiary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Dismiss board suggestion")
                .accessibilityHint("Hides this suggestion without assigning a board.")
            }

            HStack(spacing: Spacing.sm) {
                if !decision.reason.isEmpty {
                    Text(decision.reason)
                        .font(.groveMeta)
                        .foregroundStyle(Color.textSecondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 0)

                Text(BoardSuggestionEngine.confidenceLabel(for: decision.confidence))
                    .font(.groveBadge)
                    .foregroundStyle(Color.textTertiary)
            }

            HStack(spacing: Spacing.sm) {
                Button(primaryLabel) {
                    onPrimary()
                }
                .font(.groveBodySmall)
                .foregroundStyle(Color.textPrimary)
                .buttonStyle(.plain)

                Button("Choose…") {
                    onChoose()
                }
                .font(.groveBodySmall)
                .foregroundStyle(Color.textSecondary)
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, Spacing.lg)
        .padding(.vertical, Spacing.sm)
        .background(Color.bgCard)
        .clipShape(RoundedRectangle(cornerRadius: Radius.control))
        .padding(.horizontal, Spacing.lg)
        .transition(.opacity.combined(with: .move(edge: .top)))
    }
}

// MARK: - Capture Confirmation

/// Post-capture flash. A duplicate paste is not a capture, so it never shows
/// the success checkmark — it names the existing item and offers to open it.
private struct CaptureConfirmationChip: View {
    let message: String
    let duplicateItemID: UUID?
    let onOpen: (UUID) -> Void

    var body: some View {
        HStack(spacing: Spacing.xs) {
            if let duplicateItemID {
                Text(message)
                    .font(.groveMeta)
                    .foregroundStyle(Color.textSecondary)

                Text("\u{2014}")
                    .font(.groveMeta)
                    .foregroundStyle(Color.textMuted)

                Button("Open") {
                    onOpen(duplicateItemID)
                }
                .buttonStyle(.plain)
                .font(.groveMeta)
                .foregroundStyle(Color.textPrimary)
            } else {
                Image(systemName: "checkmark.circle.fill")
                    .font(.groveMeta)
                    .foregroundStyle(Color.textSecondary)
                Text(message)
                    .font(.groveMeta)
                    .foregroundStyle(Color.textSecondary)
            }
        }
        .padding(.horizontal, Spacing.md)
        .padding(.vertical, Spacing.xs)
        .background(Color.bgCard)
        .clipShape(RoundedRectangle(cornerRadius: Radius.control))
        .overlay {
            if duplicateItemID != nil {
                RoundedRectangle(cornerRadius: Radius.control)
                    .stroke(Color.borderPrimary, lineWidth: 1)
            }
        }
        .transition(.opacity.combined(with: .scale(scale: 0.9)))
    }
}

// MARK: - CaptureBarView

/// The one capture bar. `.inline` is the field on board pages;
/// `.overlay` is the line ⌘N opens at the top of the page, which focuses
/// itself on appear and closes after each action.
struct CaptureBarView: View {
    enum Presentation {
        case inline
        case overlay(isPresented: Binding<Bool>)
    }

    private static let confirmationDuration: Duration = .seconds(1)
    private static let duplicateConfirmationDuration: Duration = .seconds(5)
    private static let fadeDuration: Double = 0.2

    @Environment(\.modelContext) private var modelContext
    @Query(sort: Board.inOrder) private var boards: [Board]
    @State private var inputText = ""
    @State private var showConfirmation = false
    @State private var confirmationMessage = "Saved"
    /// Set when the last capture matched an item already in the library.
    @State private var duplicateItemID: UUID? = nil
    @FocusState private var isFocused: Bool

    // Board suggestion state
    @State private var pendingSuggestionItemID: UUID? = nil
    @State private var pendingSuggestion: BoardSuggestionDecision? = nil
    @State private var showBoardSuggestion = false
    @State private var showBoardPicker = false
    @State private var suggestionDismissTask: Task<Void, Never>? = nil

    private let presentation: Presentation
    /// Board new captures are filed into, when the bar sits on a board page.
    private let currentBoardID: UUID?
    /// What the line started with, when a link filled it in.
    private let prefill: String?

    /// Words that were typed and not saved, by what the line started with.
    /// Escape, ⌘N, ⌘F and links all close the line; the words come back with it.
    private static var unsaved: [String: String] = [:]

    init(currentBoardID: UUID? = nil) {
        self.init(presentation: .inline, currentBoardID: currentBoardID)
    }

    init(presentation: Presentation, currentBoardID: UUID? = nil, prefill: String? = nil) {
        self.presentation = presentation
        self.prefill = prefill
        _inputText = State(initialValue: prefill ?? "")
        self.currentBoardID = currentBoardID
    }

    private var isOverlay: Bool {
        if case .overlay = presentation { return true }
        return false
    }

    private var isURL: Bool {
        // The same test saving uses, so the label says what will be made.
        CaptureService.isWebLink(inputText.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    var body: some View {
        chrome
            .onAppear {
                if isOverlay, let words = Self.unsaved[prefill ?? ""] { inputText = words }
            }
            .onChange(of: inputText) {
                guard isOverlay else { return }
                Self.unsaved[prefill ?? ""] = hasWords && inputText != prefill ? inputText : nil
            }
            .onReceive(NotificationCenter.default.publisher(for: .groveNewBoardSuggestion)) { notification in
                guard let notificationSuggestion = BoardSuggestionMetadata.decision(from: notification) else { return }

                if currentBoardID != nil { return }

                pendingSuggestionItemID = notificationSuggestion.itemID
                pendingSuggestion = notificationSuggestion.decision
                withAnimation(.easeOut(duration: Self.fadeDuration)) {
                    showBoardSuggestion = true
                }
                scheduleAutoDismiss()
            }
            .sheet(isPresented: $showBoardPicker) {
                if let pendingSuggestion {
                    BoardPickerView(
                        boards: boards,
                        mode: .add,
                        suggestedName: pendingSuggestion.suggestedName,
                        recommendedBoardID: pendingSuggestion.recommendedBoardID,
                        alternativeBoardIDs: pendingSuggestion.alternativeBoardIDs,
                        onSelect: { board in
                            selectBoardFromPicker(board)
                        },
                        onCreate: { boardName in
                            createBoardFromPicker(named: boardName)
                        }
                    )
                }
            }
            .onChange(of: showBoardPicker) { _, isPresented in
                if !isPresented, showBoardSuggestion {
                    scheduleAutoDismiss()
                }
            }
            #if os(macOS)
            .onExitCommand(perform: isOverlay ? { closeOverlay() } : nil)
            #endif
    }

    // MARK: - Chrome

    @ViewBuilder
    private var chrome: some View {
        switch presentation {
        case .inline:
            VStack(spacing: 0) {
                inputRow
                    .padding(.horizontal, Spacing.lg)
                    .padding(.vertical, Spacing.sm)
                    .background(Color.bgInput)
                    .clipShape(RoundedRectangle(cornerRadius: Radius.control))
                    .overlay(
                        RoundedRectangle(cornerRadius: Radius.control)
                            .stroke(isFocused ? Color.borderPrimary : Color.borderInput, lineWidth: 1)
                    )
                    .padding(.horizontal, Spacing.lg)
                    .padding(.vertical, Spacing.sm)
                    .overlay { confirmationChip }

                suggestionBanner
                    .padding(.top, Spacing.xs)
            }
        case .overlay:
            VStack(alignment: .leading, spacing: 0) {
                PageLine(
                    prompt: "Paste a link or write a note",
                    text: $inputText,
                    isFocused: $isFocused,
                    onSubmit: { capture() },
                    onClose: { closeOverlay() },
                    onLeave: {
                        // A click elsewhere puts an empty line away.
                        if !hasWords, !showConfirmation, !showBoardSuggestion { closeOverlay() }
                    }
                ) {
                    if showConfirmation {
                        confirmationChip
                    } else if hasWords {
                        Text(destination)
                            .font(.groveMeta)
                            .foregroundStyle(Color.textTertiary)
                            .lineLimit(1)
                        Button("Save") { capture() }
                            .buttonStyle(.grove(.primary, size: .compact))
                    }
                }

                if showBoardSuggestion {
                    suggestionBanner
                        .padding(.vertical, Spacing.xs)
                }
            }
            .background(Color.bgPrimary)
        }
    }

    private var hasWords: Bool {
        !inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// What Save makes of the words, and the board it goes to if one is open.
    private var destination: String {
        let kind = isURL ? "Link" : "Note"
        guard let board = boards.first(where: { $0.id == currentBoardID }) else { return kind }
        return "\(kind) in \(board.title)"
    }

    private var inputRow: some View {
        HStack(spacing: Spacing.sm) {
            Image(systemName: isURL ? "link" : "note.text")
                .font(.groveMeta)
                .foregroundStyle(Color.textMuted)
                .frame(width: 16)

            TextField("", text: $inputText, prompt:
                Text("Paste a URL or type a note...")
                    .font(.groveGhostText)
                    .foregroundStyle(Color.textMuted)
            )
            .textFieldStyle(.plain)
            .font(.groveBody)
            .foregroundStyle(Color.textPrimary)
            .focused($isFocused)
            .onSubmit {
                capture()
            }

            if !inputText.isEmpty {
                Button {
                    capture()
                } label: {
                    Image(systemName: "arrow.right.circle.fill")
                        .font(.groveBody)
                        .foregroundStyle(Color.textSecondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Capture item")
                .accessibilityHint("Saves the current note or URL.")
            }

            Text("⏎")
                .font(.groveShortcut)
                .foregroundStyle(Color.textTertiary)
        }
    }

    @ViewBuilder
    private var confirmationChip: some View {
        if showConfirmation {
            CaptureConfirmationChip(
                message: confirmationMessage,
                duplicateItemID: duplicateItemID,
                onOpen: { openDuplicate($0) }
            )
        }
    }

    @ViewBuilder
    private var suggestionBanner: some View {
        if showBoardSuggestion, let pendingSuggestion {
            BoardSuggestionBanner(
                decision: pendingSuggestion,
                onPrimary: { acceptBoardSuggestion() },
                onChoose: {
                    suggestionDismissTask?.cancel()
                    showBoardPicker = true
                },
                onDismiss: { dismissBoardSuggestion() }
            )
        }
    }

    // MARK: - Capture

    private func capture() {
        let trimmed = inputText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        let captureService = CaptureService(modelContext: modelContext)
        let board = currentBoardID.flatMap { boardID in
            boards.first(where: { $0.id == boardID })
        }
        let result = captureService.captureItemDetailed(input: trimmed, board: board)

        inputText = ""

        // A duplicate is not a capture: no new item, no success checkmark.
        // The flash names the existing item and stays long enough to open it.
        duplicateItemID = result.isDuplicate ? result.item.id : nil
        confirmationMessage = result.isDuplicate ? "Already in your library" : "Saved"
        withAnimation(.easeIn(duration: 0.15)) {
            showConfirmation = true
        }
        let visibleFor = result.isDuplicate ? Self.duplicateConfirmationDuration : Self.confirmationDuration
        Task { @MainActor in
            try? await Task.sleep(for: visibleFor)
            withAnimation(.easeOut(duration: Self.fadeDuration)) {
                showConfirmation = false
            }
            // Words typed since are the next thing to add.
            if !showBoardSuggestion, !hasWords {
                closeOverlay()
            }
        }
    }

    /// In the overlay, opening the existing item replaces the card — the
    /// handler for `.groveOpenItem` closes it on the way to the reader.
    private func openDuplicate(_ itemID: UUID) {
        withAnimation(.easeOut(duration: Self.fadeDuration)) { showConfirmation = false }
        NotificationCenter.default.post(name: .groveOpenItem, object: itemID)
        closeOverlay()
    }

    /// Closes the floating card; a no-op for the inline field.
    private func closeOverlay() {
        guard case .overlay(let isPresented) = presentation else { return }
        withAnimation(.easeOut(duration: Self.fadeDuration)) {
            isPresented.wrappedValue = false
        }
    }

    // MARK: - Board Suggestion Actions
    //
    // Each handler reads `pendingSuggestionItemID` into a local before queuing
    // its Task: `dismissBoardSuggestion()` clears it synchronously, before the
    // Task body runs.

    private func acceptBoardSuggestion() {
        guard let pendingSuggestion, let itemID = pendingSuggestionItemID else {
            dismissBoardSuggestion()
            return
        }

        let viewModel = ItemViewModel(modelContext: modelContext)
        Task { @MainActor in
            viewModel.assignPendingItem(itemID, accepting: pendingSuggestion)
        }

        dismissBoardSuggestion()
        closeOverlay()
    }

    private func selectBoardFromPicker(_ board: Board) {
        if let itemID = pendingSuggestionItemID {
            let viewModel = ItemViewModel(modelContext: modelContext)
            Task { @MainActor in
                viewModel.assignPendingItem(itemID, to: board)
            }
        }

        dismissBoardSuggestion()
        closeOverlay()
    }

    private func createBoardFromPicker(named boardName: String) {
        let normalizedName = BoardSuggestionEngine.cleanedBoardName(boardName)
        guard !normalizedName.isEmpty else { return }

        if let itemID = pendingSuggestionItemID {
            let viewModel = ItemViewModel(modelContext: modelContext)
            Task { @MainActor in
                viewModel.assignPendingItem(itemID, toBoardNamed: normalizedName)
            }
        }

        dismissBoardSuggestion()
        closeOverlay()
    }

    private func dismissBoardSuggestion() {
        suggestionDismissTask?.cancel()
        suggestionDismissTask = nil
        showBoardPicker = false

        withAnimation(.easeOut(duration: Self.fadeDuration)) {
            showBoardSuggestion = false
        }

        pendingSuggestionItemID = nil
        pendingSuggestion = nil
    }

    private func scheduleAutoDismiss() {
        suggestionDismissTask?.cancel()
        suggestionDismissTask = MainActorTaskScheduler.schedule(
            after: .seconds(AppConstants.Capture.boardSuggestionAutoDismissSeconds)
        ) {
            dismissBoardSuggestion()
            if !hasWords { closeOverlay() }
        }
    }
}

// MARK: - Capture Bar Overlay

/// What ⌘N opens: `CaptureBarView` as a line at the top of the page, or `PassageCaptureCard` when a link brought a passage.
struct CaptureBarOverlayView: View {
    @Binding var isPresented: Bool
    @Binding var hasDraft: Bool
    var currentBoardID: UUID?
    /// What a grove://capture link brought. Nothing is saved until the user
    /// confirms it.
    var link: CaptureLink?

    var body: some View {
        if let passage = link?.passage {
            PassageCaptureCard(
                passage: passage.text,
                page: passage.page,
                isPresented: $isPresented,
                hasDraft: $hasDraft
            )
        } else {
            CaptureBarView(
                presentation: .overlay(isPresented: $isPresented),
                // A link comes from another app, so the board that happens to
                // be open here has nothing to do with it.
                currentBoardID: link == nil ? currentBoardID : nil,
                prefill: link?.prefill
            )
        }
    }
}
