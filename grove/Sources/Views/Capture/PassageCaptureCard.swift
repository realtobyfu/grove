import SwiftUI
import SwiftData

/// The floating capture card for a passage sent from another app: the passage,
/// where it comes from, and room for the person's own words.
struct PassageCaptureCard: View {
    private static let confirmationDuration: Duration = .seconds(1)

    let passage: String
    let page: URL
    @Binding var isPresented: Bool
    /// Whether there are words here that would be lost.
    @Binding var hasDraft: Bool

    @Environment(\.modelContext) private var modelContext
    @Query(sort: Board.inOrder) private var boards: [Board]
    @State private var words = ""
    @State private var boardID: UUID?
    /// The item already holding this page, looked up once when the card opens.
    @State private var existingTitle: String?
    /// Set once saved. The card shows it briefly, then closes.
    @State private var confirmation: String?
    @FocusState private var isWriting: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.lg) {
            PassagePreview(
                passage: passage,
                address: CaptureLink.displayAddress(page),
                existingTitle: existingTitle
            )

            TextField("Your own words, if you like", text: $words, axis: .vertical)
                .textFieldStyle(.plain)
                .font(.groveBody)
                .foregroundStyle(Color.textPrimary)
                .lineLimit(2...6)
                .focused($isWriting)
                .padding(Spacing.md)
                .overlay(
                    RoundedRectangle(cornerRadius: Radius.control)
                        .stroke(Color.borderInput, lineWidth: 1)
                )
                .disabled(confirmation != nil)

            if let confirmation {
                Text(confirmation)
                    .font(.groveMeta)
                    .foregroundStyle(Color.textSecondary)
            } else {
                actions
            }
        }
        .padding(Spacing.lg)
        .frame(width: 600)
        .background(Color.bgCard)
        .clipShape(RoundedRectangle(cornerRadius: Radius.card))
        .overlay(
            RoundedRectangle(cornerRadius: Radius.card)
                .stroke(Color.borderPrimary, lineWidth: 1)
        )
        // The same one shadow as the plain card: it floats over content.
        .shadow(color: .black.opacity(0.12), radius: 16, y: 6)
        .onAppear {
            existingTitle = CaptureService(modelContext: modelContext)
                .existingItem(forURL: page.absoluteString)?.title
            isWriting = true
        }
        .onChange(of: words) { updateDraft() }
        .onChange(of: confirmation) { updateDraft() }
        .task(id: confirmation) {
            guard confirmation != nil else { return }
            try? await Task.sleep(for: Self.confirmationDuration)
            guard !Task.isCancelled else { return }
            close()
        }
        #if os(macOS)
        // Like a click beside the card: words are only left behind by Cancel.
        .onExitCommand { if !hasDraft { close() } }
        #endif
    }

    private var actions: some View {
        HStack(spacing: Spacing.sm) {
            Picker("Board", selection: $boardID) {
                Text(existingTitle == nil ? "No board" : "Keep its boards").tag(UUID?.none)
                ForEach(boards) { board in
                    Text(board.title).tag(Optional(board.id))
                }
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .frame(maxWidth: 220, alignment: .leading)

            Spacer(minLength: 0)

            Button("Cancel") { close() }
                .buttonStyle(.grove(.secondary, size: .compact))
            Button("Save") { save() }
                .buttonStyle(.grove(.primary, size: .compact))
                .keyboardShortcut(.return, modifiers: .command)
                .help("Save (⌘ Return)")
        }
    }

    private func save() {
        guard confirmation == nil else { return }
        let result = ReadingCapture.addPassage(
            passage,
            words: words,
            fromPage: page,
            board: boards.first { $0.id == boardID },
            in: modelContext
        )
        confirmation = result.isDuplicate ? "Added to the piece in your library" : "Saved to your library"
    }

    private func updateDraft() {
        hasDraft = confirmation == nil && !words.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func close() {
        withAnimation(.easeOut(duration: 0.2)) { isPresented = false }
    }
}
