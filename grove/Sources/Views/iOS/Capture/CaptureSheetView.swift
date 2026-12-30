import SwiftUI
import SwiftData

/// Add sheet for iOS — URL/text entry with paste and board picker.
/// Presented from Today's and Library's add buttons or the capture deep link.
struct CaptureSheetView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query(sort: Board.inOrder) private var boards: [Board]

    /// What a grove://capture link brought: a page, a passage on it, or text.
    var link: CaptureLink?
    /// Board to preselect, e.g. the Library's active board filter.
    var initialBoardID: UUID?

    @State private var urlText: String = ""
    /// What the person writes about a passage.
    @State private var words: String = ""
    /// The item already holding the passage's page, if any.
    @State private var existingTitle: String?
    @State private var selectedBoardID: UUID?
    @State private var isSaving = false
    /// The link was saved before, so there was nothing to add.
    @State private var isAlreadySaved = false

    private var canSave: Bool {
        guard !isSaving else { return false }
        return passage != nil || !urlText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var hasTyped: Bool {
        !words.isEmpty || urlText != (link?.prefill ?? "")
    }

    private var passage: (text: String, page: URL)? { link?.passage }

    private var noBoardLabel: String {
        if passage == nil { return "None (Inbox)" }
        return existingTitle == nil ? "None" : "Keep its boards"
    }

    private var noBoardFooter: String? {
        if passage == nil { return "Without a board, it lands in Today's inbox." }
        return existingTitle == nil ? "Without a board, it goes to the Library." : nil
    }

    var body: some View {
        NavigationStack {
            Form {
                if let passage {
                    passageSection(passage)
                    wordsSection
                } else {
                    inputSection
                }

                // MARK: - Board picker
                Section {
                    Picker(selection: $selectedBoardID) {
                        Text(noBoardLabel)
                            .font(.groveBody)
                            .tag(UUID?.none)
                        ForEach(boards) { board in
                            Label {
                                Text(board.title)
                                    .font(.groveBody)
                            } icon: {
                                Image(systemName: board.icon ?? "folder")
                            }
                            .tag(Optional(board.id))
                        }
                    } label: {
                        Text("Board")
                            .font(.groveBody)
                            .foregroundStyle(Color.textPrimary)
                    }
                } header: {
                    Text("Add to Board")
                        .sectionHeaderStyle()
                } footer: {
                    if let noBoardFooter {
                        Text(noBoardFooter)
                            .font(.groveMeta)
                            .foregroundStyle(Color.textTertiary)
                    }
                }
                .listRowBackground(Color.bgCard)
            }
            .scrollContentBackground(.hidden)
            .background(Color.bgPrimary)
            .navigationTitle("Add")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text("Add")
                        .font(.groveListTitle)
                        .foregroundStyle(Color.textPrimary)
                }
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        dismiss()
                    } label: {
                        Text("Cancel")
                            .font(.groveBody)
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        save()
                    } label: {
                        Text("Save")
                            .font(.groveBodyMedium)
                    }
                    .disabled(!canSave)
                }
            }
            .onAppear {
                if let passage {
                    existingTitle = CaptureService(modelContext: modelContext)
                        .existingItem(forURL: passage.page.absoluteString)?.title
                } else if let prefill = link?.prefill, urlText.isEmpty {
                    urlText = prefill
                }
                if selectedBoardID == nil, let initialBoardID,
                   boards.contains(where: { $0.id == initialBoardID }) {
                    selectedBoardID = initialBoardID
                }
            }
            // A swipe must not throw away what was written.
            .interactiveDismissDisabled(hasTyped)
        }
    }

    // MARK: - Sections

    private var inputSection: some View {
        Section {
            HStack {
                TextField(
                    "URL or text",
                    text: $urlText,
                    prompt: Text("Paste a URL or type a note")
                        .font(.groveBody)
                        .foregroundStyle(Color.textMuted)
                )
                .font(.groveBody)
                .foregroundStyle(Color.textPrimary)
                .textContentType(.URL)
                #if os(iOS)
                // The URL keyboard has no space bar, and this takes notes too.
                .keyboardType(.webSearch)
                .textInputAutocapitalization(.never)
                #endif
                .autocorrectionDisabled()

                Button {
                    pasteFromClipboard()
                } label: {
                    Image(systemName: "doc.on.clipboard")
                        .font(.groveBody)
                        .fontWeight(.medium)
                        .foregroundStyle(Color.textSecondary)
                        .frame(minWidth: LayoutDimensions.minTouchTarget,
                               minHeight: LayoutDimensions.minTouchTarget)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Paste from clipboard")
            }
        } header: {
            Text("Link or Text")
                .sectionHeaderStyle()
        } footer: {
            if isAlreadySaved {
                Text("Already in your library. Choose a board to add it there.")
                    .font(.groveMeta)
                    .foregroundStyle(Color.textSecondary)
            }
        }
        .onChange(of: urlText) { isAlreadySaved = false }
        .listRowBackground(Color.bgCard)
    }

    private func passageSection(_ passage: (text: String, page: URL)) -> some View {
        Section {
            PassagePreview(
                passage: passage.text,
                address: CaptureLink.displayAddress(passage.page),
                existingTitle: existingTitle
            )
            .padding(.vertical, Spacing.xs)
        } header: {
            Text("Passage")
                .sectionHeaderStyle()
        }
        .listRowBackground(Color.bgCard)
    }

    private var wordsSection: some View {
        Section {
            TextField("Your own words, if you like", text: $words, axis: .vertical)
                .font(.groveBody)
                .foregroundStyle(Color.textPrimary)
                .lineLimit(3...8)
                .frame(minHeight: LayoutDimensions.minTouchTarget)
        } header: {
            Text("Note")
                .sectionHeaderStyle()
        }
        .listRowBackground(Color.bgCard)
    }

    // MARK: - Actions

    private func pasteFromClipboard() {
        #if os(iOS)
        if let string = UIPasteboard.general.string {
            urlText = string
        }
        #endif
    }

    private func save() {
        guard canSave else { return }
        isSaving = true

        let board = selectedBoardID.flatMap { boardID in
            boards.first(where: { $0.id == boardID })
        }
        if let passage {
            ReadingCapture.addPassage(
                passage.text,
                words: words,
                fromPage: passage.page,
                board: board,
                in: modelContext
            )
        } else {
            let trimmed = urlText.trimmingCharacters(in: .whitespacesAndNewlines)
            let saved = CaptureService(modelContext: modelContext)
                .captureItemDetailed(input: trimmed, board: board)
            if saved.isDuplicate, board == nil {
                isSaving = false
                isAlreadySaved = true
                return
            }
        }

        dismiss()
    }
}
