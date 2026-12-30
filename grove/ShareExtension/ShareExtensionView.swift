import SwiftUI
import SwiftData

/// SwiftUI view for the Share Extension — shows a preview of the shared
/// content (title + domain), any text that came with the page, a board
/// picker from the shared store, an optional note field, and Save/Cancel
/// toolbar buttons.
///
/// The view writes directly to the shared ModelContainer (App Group).
/// Heavy processing (metadata fetch, auto-tagging, overview generation)
/// is deferred to the main app's next launch to stay within the
/// extension's 120 MB memory limit.
struct ShareExtensionView: View {
    let content: SharedContent
    let onComplete: () -> Void

    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Board.sortOrder) private var boards: [Board]

    @State private var noteText = ""
    @State private var selectedBoardID: UUID?
    @State private var isSaving = false
    @State private var saveFailed = false
    /// Whether the text that came with a page is kept as a passage. Off means
    /// it is only used as the page's title.
    @State private var keepsPassage: Bool

    init(content: SharedContent, onComplete: @escaping () -> Void) {
        self.content = content
        self.onComplete = onComplete
        _keepsPassage = State(initialValue: content.textIsLikelyPassage)
    }

    private var displayTitle: String {
        itemTitle ?? content.pageURL ?? content.text ?? ""
    }

    /// The title the sharing app gave, or the shared text when the person says
    /// it is not a passage. Fetching the page replaces it later.
    private var itemTitle: String? {
        content.title ?? (content.pageURL != nil && !keepsPassage ? content.text : nil)
    }

    private var domain: String? {
        guard let page = content.pageURL, let url = URL(string: page),
              let host = url.host else { return nil }
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }

    var body: some View {
        NavigationStack {
            Form {
                Group {
                    previewSection
                    passageSection
                    boardPickerSection
                    noteSection
                }
                .listRowBackground(Color.bgCard)
            }
            .scrollContentBackground(.hidden)
            .background(Color.bgPrimary)
            .navigationTitle("Save to Grove")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        onComplete()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        save()
                    }
                    .fontWeight(.semibold)
                    .disabled(isSaving)
                }
            }
        }
        .tint(Color.textPrimary)
        .alert("This could not be saved", isPresented: $saveFailed) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Your note is still here. Try again, or copy it before you cancel.")
        }
    }

    // MARK: - Sections

    private var previewSection: some View {
        Section {
            VStack(alignment: .leading, spacing: Spacing.xsm) {
                Text(displayTitle)
                    .font(.headline)
                    .foregroundStyle(.primary)
                    .lineLimit(3)

                if let domain {
                    HStack(spacing: Spacing.xs) {
                        Image(systemName: "globe")
                            .font(.caption)
                        Text(domain)
                            .font(.subheadline.monospaced())
                    }
                    .foregroundStyle(.secondary)
                }
            }
            .padding(.vertical, Spacing.xs)
        } header: {
            Text("Saving to Grove")
        }
    }

    /// Text that came along with a page. It may be what the person selected or
    /// only the page's title, so they can say which.
    @ViewBuilder
    private var passageSection: some View {
        if content.pageURL != nil, let text = content.text {
            Section {
                Toggle("Keep as a highlight", isOn: $keepsPassage)
                if keepsPassage {
                    Text(text)
                        .font(.body)
                        .foregroundStyle(.primary)
                }
            } header: {
                Text("Shared Text")
            }
        }
    }

    private var boardPickerSection: some View {
        Section {
            Picker("Board", selection: $selectedBoardID) {
                Text("None (Inbox)")
                    .tag(UUID?.none)
                ForEach(boards) { board in
                    Label(board.title, systemImage: board.icon ?? "folder")
                        .tag(Optional(board.id))
                }
            }
        } header: {
            Text("Add to Board")
        }
    }

    private var noteSection: some View {
        Section {
            TextField("Add a note...", text: $noteText, axis: .vertical)
                .lineLimit(3...6)
        } header: {
            Text("Note")
        }
    }

    // MARK: - Save

    private func save() {
        isSaving = true

        let trimmedNote = noteText.trimmingCharacters(in: .whitespacesAndNewlines)
        let item: Item

        if let page = content.pageURL {
            item = Item(title: itemTitle ?? page, type: .article)
            item.sourceURL = page
            // Mark as needing metadata fetch so the main app picks it up
            item.isFetchingMetadata = true
            item.isPendingFromExtension = true
            modelContext.insert(item)
            // The passage and the note are a block, as in the reader. Fetching
            // the page later replaces `content`, so a note there would be lost.
            ReadingCapture.addBlock(
                highlight: keepsPassage ? content.text : nil,
                words: trimmedNote,
                to: item,
                in: modelContext
            )
        } else {
            let text = content.text ?? ""
            item = Item(title: String(text.prefix(80)), type: .note)
            item.content = trimmedNote.isEmpty ? text : text + "\n\n---\n" + trimmedNote
            // No page to fetch, but the app still tags it, as it does its own.
            item.isPendingFromExtension = true
            modelContext.insert(item)
        }
        item.status = .inbox

        // Assign to board if selected
        if let boardID = selectedBoardID,
           let board = boards.first(where: { $0.id == boardID }) {
            item.boards.append(board)
            // Choosing a board sorts the item, as it does in the app. Boards
            // and questions show only sorted items.
            item.status = .active
        }

        do {
            try modelContext.save()
            onComplete()
        } catch {
            modelContext.rollback()
            isSaving = false
            saveFailed = true
        }
    }
}
