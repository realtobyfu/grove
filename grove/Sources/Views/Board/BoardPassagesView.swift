import SwiftUI
import SwiftData

/// A board as a page of thinking: what the user thinks about its subject so
/// far, then every passage and note gathered from its items. A question shows
/// them under the pictures of the pieces they come from.
struct BoardPassagesView: View {
    let board: Board
    /// What stands at the end of the title's line. iPhone and iPad keep it in
    /// their own bar.
    var menu: AnyView? = nil
    let onOpenItem: (Item) -> Void

    @Environment(\.modelContext) private var modelContext
    @State private var draft = ""
    @State private var draftKind: BoardThinking.Kind?
    /// What the line held when it opened.
    @State private var original = ""
    @State private var showsEarlier = false
    @FocusState private var writing: BoardThinking.Kind?

    /// Words not saved yet, kept while the app runs. Opening a piece on the
    /// Mac or the iPad takes this page away, and going back to look at one is
    /// part of writing.
    private static var unsaved: [UUID: (kind: BoardThinking.Kind, text: String)] = [:]

    var body: some View {
        let positions = BoardThinking.entries(.position, for: board)
        let uses = BoardThinking.entries(.use, for: board)
        let passages = BoardThinking.passages(in: board)

        ScrollView {
            LazyVStack(alignment: .leading, spacing: Spacing.xxl) {
                VStack(alignment: .leading, spacing: Spacing.sm) {
                    PageTitle(title: board.title) { menu }
                    positionSection(positions)
                        .frame(maxWidth: 640, alignment: .leading)
                }
                if !board.isQuestion {
                    useSection(uses, hasPosition: !positions.isEmpty)
                }

                if board.isQuestion {
                    QuestionPieces(board: board, onOpenItem: onOpenItem)
                        .id(board.id)
                        .padding(.top, Spacing.md)
                    useSection(uses, hasPosition: !positions.isEmpty)
                        .padding(.top, Spacing.md)
                } else if passages.isEmpty {
                    Text("Highlights and notes you make on this board's items gather here.")
                        .font(.groveBody)
                        .foregroundStyle(Color.textSecondary)
                } else {
                    ForEach(passages) { block in
                        Divider()
                        passageRow(block)
                    }
                }
            }
            .padding(.horizontal, LayoutDimensions.contentPaddingH)
            .padding(.top, LayoutDimensions.contentPaddingTop)
            .padding(.bottom, 40)
            .frame(maxWidth: 980, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Color.bgPrimary)
        .onAppear { restoreDraft(for: board.id) }
        .onDisappear { keepDraft(for: board.id) }
        .onChange(of: board.id) { old, new in
            keepDraft(for: old)
            draft = ""
            draftKind = nil
            original = ""
            showsEarlier = false
            restoreDraft(for: new)
        }
    }

    private func keepDraft(for boardID: UUID) {
        guard let draftKind, !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        Self.unsaved[boardID] = (kind: draftKind, text: draft)
    }

    private func restoreDraft(for boardID: UUID) {
        guard let kept = Self.unsaved.removeValue(forKey: boardID), draftKind == nil else { return }
        draft = kept.text
        draftKind = kept.kind
    }

    // MARK: - What the user thinks so far

    /// The answer, set as text of the page. With none yet, a line to type in
    /// that looks like the answer it will become.
    @ViewBuilder
    private func positionSection(_ positions: [ReflectionBlock]) -> some View {
        if draftKind == .position || positions.isEmpty {
            editor(.position, prompt: "What do you think so far?", canCancel: !positions.isEmpty)
                // One line of writing at a time.
                .disabled(draftKind == .use)
        } else if let current = positions.first {
            VStack(alignment: .leading, spacing: Spacing.sm) {
                Text(current.content)
                    .font(.groveAnswer)
                    .foregroundStyle(Color.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
                HStack(spacing: Spacing.lg) {
                    Text(day(current.createdAt))
                    quietButton("Revise") { begin(.position, with: current.content) }
                        .disabled(hasDraft)
                    if positions.count > 1 {
                        quietButton(showsEarlier ? "Hide earlier" : "\(positions.count - 1) earlier") {
                            showsEarlier.toggle()
                        }
                    }
                }
                .font(.groveMeta)
                .foregroundStyle(Color.textTertiary)
                if showsEarlier {
                    ForEach(positions.dropFirst()) { datedLine($0) }
                }
            }
        }
    }

    /// Words that act, without a box around them.
    private func quietButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .underline()
                .foregroundStyle(Color.textSecondary)
                #if os(iOS)
                .frame(minHeight: LayoutDimensions.minTouchTarget)
                #endif
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - Put to use

    @ViewBuilder
    private func useSection(_ uses: [ReflectionBlock], hasPosition: Bool) -> some View {
        if hasPosition || !uses.isEmpty {
            VStack(alignment: .leading, spacing: Spacing.sm) {
                Text("Put to use")
                    .font(.groveBodyMedium)
                    .foregroundStyle(Color.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                ForEach(uses) { datedLine($0) }
                if draftKind == .use {
                    editor(.use, prompt: "What did you do differently?", canCancel: true)
                } else {
                    quietButton("Add") { begin(.use) }
                        .disabled(hasDraft)
                        .font(.groveMeta)
                        .accessibilityLabel("Add something you did with this")
                }
            }
        }
    }

    private func datedLine(_ block: ReflectionBlock) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(block.content)
                .font(.groveBody)
                .foregroundStyle(Color.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
            Text(day(block.createdAt))
                .font(.groveMeta)
                .foregroundStyle(Color.textTertiary)
        }
        .padding(.vertical, Spacing.xs)
    }

    // MARK: - Writing

    /// No box, and no buttons until there is something to save.
    private func editor(_ kind: BoardThinking.Kind, prompt: String, canCancel: Bool) -> some View {
        let words = Binding<String>(
            get: { draftKind == kind ? draft : "" },
            set: { new in
                // A field that closes writes its old words once more. Only
                // typing in it starts a draft.
                guard draftKind == kind || (writing == kind && !new.isEmpty) else { return }
                draftKind = kind
                draft = new
            }
        )
        let hasWords = !words.wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return VStack(alignment: .leading, spacing: Spacing.sm) {
            TextField(
                prompt, text: words,
                prompt: Text(prompt).font(.groveAnswerPrompt).foregroundStyle(Color.textTertiary),
                axis: .vertical
            )
            .textFieldStyle(.plain)
            .font(.groveAnswer)
            .foregroundStyle(Color.textPrimary)
            .lineLimit(1...12)
            .focused($writing, equals: kind)
            .onKeyPress(.escape) { leaveIfUnchanged() ? .handled : .ignored }
            #if os(iOS)
            .frame(minHeight: LayoutDimensions.minTouchTarget)
            #endif
            if hasWords || canCancel {
                HStack(spacing: Spacing.sm) {
                    Button("Save") { save() }
                        .buttonStyle(.grove(.primary, size: .compact))
                        .keyboardShortcut(.return, modifiers: .command)
                        .disabled(!hasWords)
                    if canCancel {
                        quietButton("Cancel") { stopWriting() }
                            .font(.groveBodySmall)
                    }
                }
            }
        }
    }

    private func begin(_ kind: BoardThinking.Kind, with text: String = "") {
        draft = text
        draftKind = kind
        writing = kind
        original = text
        #if os(macOS)
        // A field that takes the focus selects all it holds, and the next key
        // would then replace the whole answer.
        if !text.isEmpty { FieldCursor.moveToEnd() }
        #endif
    }

    /// Escape puts the line away as long as nothing was changed. Changed words
    /// are only dropped by Cancel.
    private func leaveIfUnchanged() -> Bool {
        guard draftKind == nil || draft == original else { return false }
        stopWriting()
        return true
    }

    private func save() {
        guard let draftKind else { return }
        BoardThinking.record(draft, as: draftKind, for: board, in: modelContext)
        stopWriting()
    }

    private func stopWriting() {
        writing = nil
        draftKind = nil
        draft = ""
        original = ""
    }

    /// Words are waiting to be saved, so no other line may take their place.
    private var hasDraft: Bool {
        draftKind != nil && !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    // MARK: - Passages

    private func passageRow(_ block: ReflectionBlock) -> some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            PassageText(block: block)
            if let item = block.item {
                Button {
                    onOpenItem(item)
                } label: {
                    Text("\(item.title), \(day(block.createdAt))")
                        .font(.groveMeta)
                        .foregroundStyle(Color.textTertiary)
                        .underline()
                        .multilineTextAlignment(.leading)
                        #if os(iOS)
                        .frame(minHeight: LayoutDimensions.minTouchTarget)
                        #endif
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint("Opens the source")
            }
        }
    }

    private func day(_ date: Date) -> String {
        date.formatted(date: .abbreviated, time: .omitted)
    }
}
