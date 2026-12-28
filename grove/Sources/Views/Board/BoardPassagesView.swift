import SwiftUI
import SwiftData

/// A board as a page of thinking: what the user thinks about its subject so
/// far, then every passage and note gathered from its items. A question shows
/// them under the pictures of the pieces they come from.
struct BoardPassagesView: View {
    let board: Board
    let onOpenItem: (Item) -> Void

    @Environment(\.modelContext) private var modelContext
    @State private var draft = ""
    @State private var draftKind: BoardThinking.Kind?
    @State private var showsEarlier = false
    @FocusState private var isWriting: Bool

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
                Text(board.title)
                    .font(.groveTitle)
                    .foregroundStyle(Color.textPrimary)
                    .accessibilityAddTraits(.isHeader)

                positionSection(positions)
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
            .padding(.vertical, Spacing.xxxl)
            .frame(maxWidth: board.isQuestion ? 980 : 820, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: board.isQuestion ? .leading : .center)
        }
        .background(Color.bgPrimary)
        .onAppear { restoreDraft(for: board.id) }
        .onDisappear { keepDraft(for: board.id) }
        .onChange(of: board.id) { old, new in
            keepDraft(for: old)
            draft = ""
            draftKind = nil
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

    @ViewBuilder
    private func positionSection(_ positions: [ReflectionBlock]) -> some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            if draftKind == .position {
                editor(prompt: "What do you think so far?")
            } else if let current = positions.first {
                Text(current.content)
                    .font(.groveBodyLarge)
                    .foregroundStyle(Color.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
                Text("Written \(day(current.createdAt))")
                    .font(.groveMeta)
                    .foregroundStyle(Color.textTertiary)
                HStack(spacing: Spacing.sm) {
                    Button("Revise") { begin(.position, with: current.content) }
                    if positions.count > 1 {
                        Button(showsEarlier ? "Hide earlier" : "Earlier (\(positions.count - 1))") {
                            showsEarlier.toggle()
                        }
                    }
                }
                .buttonStyle(.grove(.secondary, size: .compact))
                if showsEarlier {
                    ForEach(positions.dropFirst()) { datedLine($0) }
                }
            } else {
                Button("Write what you think so far") { begin(.position) }
                    .buttonStyle(.grove(.secondary, size: .compact))
            }
        }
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
                    editor(prompt: "What did you do differently?")
                } else {
                    Button("Add") { begin(.use) }
                        .buttonStyle(.grove(.secondary, size: .compact))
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

    private func editor(prompt: String) -> some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            TextField(prompt, text: $draft, axis: .vertical)
                .textFieldStyle(.plain)
                .font(.groveBodyLarge)
                .lineLimit(2...10)
                .focused($isWriting)
                .padding(Spacing.md)
                .overlay(
                    RoundedRectangle(cornerRadius: Radius.control)
                        .stroke(Color.borderInput, lineWidth: 1)
                )
            HStack(spacing: Spacing.sm) {
                Button("Save") { save() }
                    .buttonStyle(.grove(.primary, size: .compact))
                    .keyboardShortcut(.return, modifiers: .command)
                    .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                Button("Cancel") { draftKind = nil }
                    .buttonStyle(.grove(.secondary, size: .compact))
            }
        }
    }

    private func begin(_ kind: BoardThinking.Kind, with text: String = "") {
        draft = text
        draftKind = kind
        isWriting = true
    }

    private func save() {
        guard let draftKind else { return }
        BoardThinking.record(draft, as: draftKind, for: board, in: modelContext)
        self.draftKind = nil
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
