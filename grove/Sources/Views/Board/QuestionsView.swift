import SwiftUI
import SwiftData

/// Every question as a row: its name, what the user thinks so far, and a
/// picture for each piece, in color as far as it was read. Under them, one
/// group of unread pieces that could become the next question.
struct QuestionsView: View {
    let onOpenQuestion: (Board) -> Void
    let onOpenItem: (Item) -> Void

    @Environment(\.modelContext) private var modelContext
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Query(sort: Board.inOrder) private var boards: [Board]
    @Query private var allItems: [Item]

    @State private var isAdding = false
    /// A side panel or a small window leaves no room for words beside pictures.
    @State private var isNarrow = false
    @State private var nearbyIDs: [UUID] = []
    /// A question is being written for the group on screen, so it stays.
    @State private var isNamingNearby = false
    /// Counts the groups called not related, to look for the next one.
    @State private var turnedDown = 0
    @State private var boardToEdit: Board?
    @State private var boardToDelete: Board?
    @State private var boardToExport: Board?

    /// What the search for a group depends on.
    private struct NearbySearch: Equatable {
        let ids: [UUID]
        let turnedDown: Int
    }

    private var hasLargeText: Bool { dynamicTypeSize.isAccessibilitySize }
    private var isStacked: Bool { horizontalSizeClass == .compact || hasLargeText || isNarrow }

    var body: some View {
        let questions = boards.filter(\.isQuestion)
        let waiting = Questions.withoutQuestion(allItems)
        let nearby = nearbyIDs.compactMap { id in waiting.first { $0.id == id } }

        ScrollView {
            VStack(alignment: .leading, spacing: 32) {
                if questions.isEmpty {
                    VStack(alignment: .leading, spacing: Spacing.sm) {
                        Text("What do you keep coming back to?")
                            .font(.groveTitle)
                            .foregroundStyle(Color.textPrimary)
                            .accessibilityAddTraits(.isHeader)
                        Text("Write it as a question. What you read about it gathers here.")
                            .font(.groveBody)
                            .foregroundStyle(Color.textSecondary)
                        QuestionField(prompt: "Your question", button: "Add", onSave: add)
                            .padding(.top, Spacing.sm)
                    }
                } else {
                    #if os(macOS)
                    PageTitle(title: "Questions")
                    #endif
                    ForEach(questions) { row($0) }
                    if isAdding {
                        QuestionField(
                            prompt: "Your question", button: "Add", startsFocused: true,
                            onCancel: { isAdding = false }, onSave: add
                        )
                    } else {
                        Button("Add a question") { isAdding = true }
                            .buttonStyle(.grove(.secondary, size: .compact))
                    }
                }

                if nearby.count >= 3 {
                    Divider()
                    nearbySection(nearby)
                }
            }
            .padding(.horizontal, LayoutDimensions.contentPaddingH)
            .padding(.top, LayoutDimensions.contentPaddingTop)
            .padding(.bottom, 40)
            .frame(maxWidth: 980, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onGeometryChange(for: Bool.self) { $0.size.width < 720 } action: { isNarrow = $0 }
        .background(Color.bgPrimary)
        .navigationTitle("Questions")
        .exportsDraft(of: $boardToExport)
        .task(id: NearbySearch(ids: waiting.map(\.id), turnedDown: turnedDown)) {
            let found = await Questions.nearby(among: allItems)
            guard !Task.isCancelled, !isNamingNearby else { return }
            nearbyIDs = found
        }
        .sheet(item: $boardToEdit) { board in
            BoardEditorSheet(board: board) { title, icon, color in
                BoardViewModel(modelContext: modelContext)
                    .updateBoard(board, title: title, icon: icon, color: color)
            }
        }
        .alert(
            "Delete Question",
            isPresented: Binding(get: { boardToDelete != nil }, set: { if !$0 { boardToDelete = nil } })
        ) {
            Button("Cancel", role: .cancel) { boardToDelete = nil }
            Button("Delete", role: .destructive) {
                if let board = boardToDelete {
                    BoardViewModel(modelContext: modelContext).deleteBoard(board)
                }
                boardToDelete = nil
            }
        } message: {
            if let board = boardToDelete {
                Text("Are you sure you want to delete \"\(board.title)\"? The pieces on it and what you wrote stay in your library.")
            }
        }
    }

    private func add(_ text: String) {
        guard Questions.add(text, in: modelContext) != nil else { return }
        isAdding = false
    }

    // MARK: - One question

    private func row(_ board: Board) -> some View {
        let pieces = Questions.pieces(of: board)
        let answer = BoardThinking.entries(.position, for: board).first?.content

        return Button { onOpenQuestion(board) } label: {
            Group {
                if isStacked {
                    VStack(alignment: .leading, spacing: Spacing.md) {
                        words(board, answer)
                        strip(pieces, shown: hasLargeText ? 3 : 4, height: 84, minWidth: 72)
                    }
                } else {
                    HStack(alignment: .center, spacing: Spacing.xxxl) {
                        words(board, answer).frame(width: 260, alignment: .leading)
                        strip(pieces, shown: 6, height: 118, minWidth: 90)
                    }
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button("Edit Question\u{2026}") { boardToEdit = board }
            BoardExportMenuItems(board: board) { boardToExport = board }
                .labelStyle(.titleOnly)
            Divider()
            Button("Delete Question", role: .destructive) { boardToDelete = board }
        }
        .accessibilityLabel(spokenLabel(board, answer, pieces))
        .accessibilityHint("Opens the question")
    }

    private func words(_ board: Board, _ answer: String?) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(board.title)
                .font(.groveItemTitle)
                .foregroundStyle(Color.textPrimary)
                .lineLimit(hasLargeText ? nil : 3)
            if let answer {
                Text(answer)
                    .font(.groveBodySecondary)
                    .foregroundStyle(Color.textSecondary)
                    .lineLimit(hasLargeText ? 8 : 4)
            }
        }
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder
    private func strip(_ pieces: [Item], shown: Int, height: CGFloat, minWidth: CGFloat) -> some View {
        if pieces.isEmpty {
            Text("Nothing here yet")
                .font(.groveBodySecondary)
                .foregroundStyle(Color.textTertiary)
                .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            // Fewer pictures where there is less room, never slivers of them.
            ViewThatFits(in: .horizontal) {
                ForEach(Array((1...min(shown, pieces.count)).reversed()), id: \.self) { count in
                    HStack(spacing: Spacing.xsm) {
                        ForEach(pieces.prefix(count)) { piece in
                            DeskPicture(item: piece)
                                .frame(minWidth: minWidth, idealWidth: minWidth, maxWidth: 180)
                                .frame(height: height)
                        }
                        if pieces.count > count {
                            Text("+\(pieces.count - count)")
                                .font(.groveMeta)
                                .foregroundStyle(Color.textSecondary)
                                .fixedSize()
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func spokenLabel(_ board: Board, _ answer: String?, _ pieces: [Item]) -> String {
        let read = pieces.filter { $0.shownProgress >= 1 }.count
        let count = pieces.count == 1 ? "1 piece" : "\(pieces.count) pieces"
        return [board.title, answer, "\(count), \(read) read"].compactMap { $0 }.joined(separator: ", ")
    }

    // MARK: - Nearby

    private func nearbySection(_ items: [Item]) -> some View {
        VStack(alignment: .leading, spacing: Spacing.lg) {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text("Nearby")
                    .font(.groveItemTitle)
                    .foregroundStyle(Color.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                Text("Unread pieces that seem to be about the same thing.")
                    .font(.groveBodySecondary)
                    .foregroundStyle(Color.textSecondary)
            }
            PieceGrid(items: items, onOpenItem: onOpenItem)
                .task(id: items.map(\.id)) { FeedPictures.want(items, in: modelContext) }
            QuestionField(
                prompt: "What question do they share?", button: "Keep", cancel: "Not related",
                group: nearbyIDs, onDraft: { isNamingNearby = $0 },
                onCancel: {
                    Questions.dismiss(items.map(\.id))
                    isNamingNearby = false
                    nearbyIDs = []
                    turnedDown += 1
                },
                onSave: { text in
                    guard Questions.add(text, with: items, in: modelContext) != nil else { return }
                    isNamingNearby = false
                    nearbyIDs = []
                }
            )
            // A new group is a new sentence to write. A piece leaving this one,
            // because it was read or filed elsewhere, does not make it new.
            .id(nearbyIDs)
        }
    }
}

/// One line to write a question in.
private struct QuestionField: View {
    let prompt: String
    let button: String
    var cancel = "Cancel"
    /// For a field that opened because the user asked for it.
    var startsFocused = false
    /// The pieces the question is for. Opening one of them on the Mac or the
    /// iPad takes this page away, so the words are kept until it is back.
    /// Empty for a question that starts without pieces.
    var group: [UUID] = []
    /// Told whether there are unsaved words here.
    var onDraft: ((Bool) -> Void)? = nil
    var onCancel: (() -> Void)? = nil
    let onSave: (String) -> Void

    @State private var text = ""
    @FocusState private var isFocused: Bool
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private static var unsaved: [[UUID]: String] = [:]

    private var isEmpty: Bool { text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Spacing.sm) {
                input.frame(minWidth: 280, idealWidth: 280, maxWidth: 440)
                HStack(spacing: Spacing.sm) { buttons }.fixedSize()
            }
            VStack(alignment: .leading, spacing: Spacing.sm) {
                input
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: Spacing.sm) { buttons }
                    VStack(alignment: .leading, spacing: Spacing.sm) { buttons }
                }
            }
        }
        .onAppear {
            if text.isEmpty, let kept = Self.unsaved.removeValue(forKey: group) { text = kept }
            if !isEmpty { onDraft?(true) }
            if startsFocused { isFocused = true }
        }
        .onChange(of: isEmpty) { onDraft?(!isEmpty) }
        .onDisappear {
            if !isEmpty { Self.unsaved[group] = text }
            onDraft?(false)
        }
    }

    private var input: some View {
        // At the largest text sizes one line would cut the prompt off.
        TextField(prompt, text: $text, axis: dynamicTypeSize.isAccessibilitySize ? .vertical : .horizontal)
            .textFieldStyle(.plain)
            .font(.groveBody)
            .focused($isFocused)
            .padding(.horizontal, Spacing.md)
            .padding(.vertical, Spacing.sm)
            #if os(iOS)
            .frame(minHeight: LayoutDimensions.minTouchTarget)
            #endif
            .overlay {
                RoundedRectangle(cornerRadius: Radius.control).stroke(Color.borderInput, lineWidth: 1)
            }
            .onSubmit(save)
            // Escape puts away a field the user opened, unless it holds words.
            .onKeyPress(.escape) {
                guard startsFocused, isEmpty, let onCancel else { return .ignored }
                onCancel()
                return .handled
            }
    }

    @ViewBuilder
    private var buttons: some View {
        Button(button, action: save)
            .buttonStyle(.grove(.primary))
            .disabled(isEmpty)
        if let onCancel {
            Button(cancel) {
                // Turned down, so there is nothing to keep.
                text = ""
                onCancel()
            }
            .buttonStyle(.grove(.secondary))
        }
    }

    private func save() {
        guard !isEmpty else { return }
        let words = text
        text = ""
        onSave(words)
    }
}

/// Small pictures with a title and the time each piece takes.
struct PieceGrid: View {
    let items: [Item]
    let onOpenItem: (Item) -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        // One column on iPhone at the largest text sizes, where half the
        // screen holds a word or two on a line.
        let hasLargeText = dynamicTypeSize.isAccessibilitySize
        LazyVGrid(
            columns: [GridItem(
                .adaptive(minimum: hasLargeText ? 280 : 140, maximum: hasLargeText ? 380 : 220),
                spacing: Spacing.lg, alignment: .top
            )],
            alignment: .leading, spacing: Spacing.xl
        ) {
            ForEach(items) { item in
                Button { onOpenItem(item) } label: {
                    VStack(alignment: .leading, spacing: Spacing.xs) {
                        DeskPicture(item: item)
                            .aspectRatio(3 / 2, contentMode: .fit)
                            .padding(.bottom, Spacing.xs)
                        Text(item.title)
                            .font(.groveListTitle)
                            .foregroundStyle(Color.textPrimary)
                            .lineLimit(hasLargeText ? nil : 3)
                        if let detail = detail(item) {
                            Text(detail)
                                .font(.groveMeta)
                                .foregroundStyle(Color.textSecondary)
                        }
                    }
                    .multilineTextAlignment(.leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isButton)
            }
        }
    }

    private func detail(_ item: Item) -> String? {
        if item.type == .note { return "Note" }
        if item.finishedAt != nil { return "Read" }
        return ReadingDesk.minutesLeft(item).map { item.readingProgress > 0 ? "\($0) min left" : "\($0) min" }
    }
}

/// The pieces on an open question. First the ones that were marked, each with
/// the words under its picture; then the rest, smaller.
struct QuestionPieces: View {
    let board: Board
    let onOpenItem: (Item) -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    /// Pieces showing all their marks and not only the newest.
    @State private var expanded: Set<UUID> = []

    private struct Marked: Identifiable {
        let item: Item
        let passages: [ReflectionBlock]
        var id: UUID { item.id }
    }

    /// Newest mark first.
    private var marked: [Marked] {
        var order: [Item] = []
        var passages: [UUID: [ReflectionBlock]] = [:]
        for block in BoardThinking.passages(in: board) {
            guard let item = block.item else { continue }
            if passages[item.id] == nil { order.append(item) }
            passages[item.id, default: []].append(block)
        }
        return order.map { Marked(item: $0, passages: passages[$0.id] ?? []) }
    }

    var body: some View {
        let marked = self.marked
        let markedIDs = Set(marked.map(\.id))
        let others = Questions.pieces(of: board).filter { !markedIDs.contains($0.id) }

        VStack(alignment: .leading, spacing: 44) {
            if marked.isEmpty && others.isEmpty {
                Text("Add a link or a note, and it gathers here.")
                    .font(.groveBody)
                    .foregroundStyle(Color.textSecondary)
            }
            if !marked.isEmpty {
                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 220, maximum: 380), spacing: Spacing.xxxl, alignment: .top)],
                    alignment: .leading, spacing: 40
                ) {
                    ForEach(marked) { tile($0) }
                }
            }
            if !others.isEmpty {
                PieceGrid(items: others, onOpenItem: onOpenItem)
            }
        }
    }

    private func tile(_ marked: Marked) -> some View {
        let item = marked.item
        let isExpanded = expanded.contains(item.id)
        let hasPicture = item.thumbnail != nil
        let shown = isExpanded ? marked.passages : Array(marked.passages.prefix(1))
        // Without a picture the passage is the button, so it has to be spoken.
        let spoken = hasPicture ? "Open \(item.title)" : "\(largeWords(marked.passages[0])), from \(item.title)"
        let footer = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Spacing.md))

        return VStack(alignment: .leading, spacing: Spacing.md) {
            Button { onOpenItem(item) } label: {
                if hasPicture {
                    DeskPicture(item: item).aspectRatio(3 / 2, contentMode: .fit)
                } else {
                    Text(largeWords(marked.passages[0]))
                        .font(.groveItemTitle)
                        .foregroundStyle(Color.textPrimary)
                        .multilineTextAlignment(.leading)
                        .padding(Spacing.xl)
                        .frame(maxWidth: .infinity, minHeight: 160, alignment: .leading)
                        .background(Color.bgCard, in: RoundedRectangle(cornerRadius: Radius.control))
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(spoken)
            .accessibilityHint("Opens the piece")

            ForEach(shown) { block in
                if hasPicture || block.id != marked.passages[0].id {
                    PassageText(block: block)
                } else if let own = ownWords(block) {
                    // The passage itself already stands in the picture's place.
                    Text(own)
                        .font(.groveBody)
                        .foregroundStyle(Color.textPrimary)
                        .textSelection(.enabled)
                }
            }

            footer {
                Button { onOpenItem(item) } label: {
                    Text(item.title)
                        .multilineTextAlignment(.leading)
                        .touchHeight()
                }
                .buttonStyle(.plain)
                .accessibilityHint("Opens the piece")
                if marked.passages.count > 1 {
                    Button {
                        if isExpanded { expanded.remove(item.id) } else { expanded.insert(item.id) }
                    } label: {
                        // Inside the button, so its whole height answers a touch.
                        Text(isExpanded ? "Show less" : "\(marked.passages.count - 1) more")
                            .underline()
                            .fixedSize()
                            .touchHeight()
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(isExpanded ? "Show fewer marks" : "Show \(marked.passages.count - 1) more marks")
                }
            }
            .font(.groveMeta)
            .foregroundStyle(Color.textSecondary)
        }
    }

    private func largeWords(_ block: ReflectionBlock) -> String {
        if let highlight = block.highlight, !highlight.isEmpty { return highlight }
        return block.content
    }

    /// The user's words, when the box above shows the author's.
    private func ownWords(_ block: ReflectionBlock) -> String? {
        guard let highlight = block.highlight, !highlight.isEmpty, !block.content.isEmpty else { return nil }
        return block.content
    }
}

private extension View {
    /// 44 points to touch on iOS, the text's own height on the Mac.
    @ViewBuilder
    func touchHeight() -> some View {
        #if os(iOS)
        frame(minHeight: LayoutDimensions.minTouchTarget).contentShape(Rectangle())
        #else
        contentShape(Rectangle())
        #endif
    }
}
