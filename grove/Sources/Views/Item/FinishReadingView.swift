import SwiftUI
import SwiftData

/// The end of a read: say what it said, then see what sits close to it.
///
/// Marks start covered, because writing from memory is what makes a piece
/// stay. Finishing without a sentence is an equal choice, not a lesser one.
struct FinishReadingView: View {
    let item: Item
    /// Opens another piece. The host dismisses this sheet first.
    var onOpenItem: ((Item) -> Void)? = nil

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    @State private var sentence = ""
    @State private var showsMarks = false
    @State private var isFinished = false
    @State private var nearby: NearbyReading.Result?
    @FocusState private var isWriting: Bool

    /// Sentences begun and not finished, until the app quits. Escape means
    /// "not yet", which must not throw the words away.
    @MainActor private static var begun: [UUID: String] = [:]

    private var marks: [ReflectionBlock] {
        item.reflections
            .filter { !$0.content.isEmpty || !($0.highlight ?? "").isEmpty }
            .sorted { $0.position < $1.position }
    }

    private var hasSentence: Bool {
        !sentence.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.xl) {
                if isFinished {
                    finishedContent
                } else {
                    writingContent
                }
            }
            .padding(Spacing.xxxl)
            .frame(maxWidth: 620, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(Color.bgPrimary)
        #if os(macOS)
        .frame(width: 620, height: 560)
        #endif
        .onAppear {
            sentence = Self.begun[item.id] ?? ""
            isWriting = true
            #if os(macOS)
            if hasSentence { FieldCursor.moveToEnd() }
            #endif
        }
        .onChange(of: sentence) { Self.begun[item.id] = hasSentence ? sentence : nil }
    }

    // MARK: - Writing

    @ViewBuilder
    private var writingContent: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            Text("What did it say?")
                .font(.groveTitle)
                .foregroundStyle(Color.textPrimary)
                .accessibilityAddTraits(.isHeader)
            Text(item.title)
                .font(.groveBodySecondary)
                .foregroundStyle(Color.textSecondary)
        }

        TextField("In a sentence, in your own words", text: $sentence, axis: .vertical)
            .textFieldStyle(.plain)
            .font(.groveTitleLarge)
            .foregroundStyle(Color.textPrimary)
            .lineLimit(3...8)
            .focused($isWriting)
            .padding(.vertical, Spacing.md)
            .overlay(alignment: .bottom) {
                Rectangle().fill(Color.borderInput).frame(height: 1)
            }

        if !marks.isEmpty {
            if showsMarks {
                VStack(alignment: .leading, spacing: Spacing.lg) {
                    ForEach(marks) { PassageText(block: $0) }
                }
            } else {
                Button(marks.count == 1 ? "Show my mark" : "Show my \(marks.count) marks") {
                    showsMarks = true
                }
                .buttonStyle(.grove(.secondary, size: .compact))
            }
        }

        HStack(spacing: Spacing.md) {
            Button(hasSentence ? "Finish" : "Finish without a note") { finish() }
                .buttonStyle(.grove(.primary))
                .keyboardShortcut(.return, modifiers: .command)
            Button("Not yet") { dismiss() }
                .buttonStyle(.grove(.secondary))
                .keyboardShortcut(.cancelAction)
        }
    }

    private func finish() {
        ReadingDesk.finish(item, sentence: sentence, in: modelContext)
        Self.begun[item.id] = nil
        isFinished = true
        Task {
            let items: [Item] = modelContext.fetchAll()
            let found = await NearbyReading.find(near: item, among: items)
            nearby = found
            FeedPictures.want(found.unread, in: modelContext)
        }
    }

    // MARK: - Finished

    @ViewBuilder
    private var finishedContent: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            if hasSentence {
                Text(sentence.trimmingCharacters(in: .whitespacesAndNewlines))
                    .font(.groveTitle)
                    .foregroundStyle(Color.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text("Finished")
                    .font(.groveTitle)
                    .foregroundStyle(Color.textPrimary)
            }
            Text(item.title)
                .font(.groveBodySecondary)
                .foregroundStyle(Color.textSecondary)
        }

        if let nearby {
            if nearby.isEmpty {
                Text("Nothing in your library sits close to this.")
                    .font(.groveBody)
                    .foregroundStyle(Color.textTertiary)
            } else {
                nearbyGroup("You wrote about something close", items: nearby.written)
                nearbyGroup("Close, and not read yet", items: nearby.unread)
            }
        } else {
            ProgressView().controlSize(.small)
        }

        HStack(spacing: Spacing.md) {
            Button("Done") { dismiss() }
                .buttonStyle(.grove(.primary))
                .keyboardShortcut(.defaultAction)
                .background {
                    // Escape closes this page as it closed the one before.
                    Button("") { dismiss() }
                        .keyboardShortcut(.cancelAction)
                        .opacity(0)
                        .accessibilityHidden(true)
                }
            Button("Keep reading this") {
                ReadingDesk.reopen(item, in: modelContext)
                dismiss()
            }
            .buttonStyle(.grove(.secondary))
        }
    }

    @ViewBuilder
    private func nearbyGroup(_ title: String, items: [Item]) -> some View {
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                Text(title)
                    .font(.groveBodyMedium)
                    .foregroundStyle(Color.textPrimary)
                    .padding(.bottom, Spacing.sm)
                    .accessibilityAddTraits(.isHeader)
                ForEach(items) { match in
                    Divider()
                    Button {
                        onOpenItem?(match)
                    } label: {
                        nearbyRow(match)
                    }
                    .buttonStyle(.plain)
                    .disabled(onOpenItem == nil)
                }
            }
        }
    }

    /// The picture stands at the end, so titles line up whether or not a
    /// piece has one. At the largest text sizes it goes above the words.
    private func nearbyRow(_ match: Item) -> some View {
        let stacked = dynamicTypeSize.isAccessibilitySize
        let layout = stacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.sm))
            : AnyLayout(HStackLayout(alignment: .top, spacing: Spacing.lg))
        let isUnread = nearby?.unread.contains { $0.id == match.id } ?? false
        let isSmall = horizontalSizeClass == .compact
        return layout {
            if stacked, isUnread, match.thumbnail != nil {
                DeskPicture(item: match).frame(width: 108, height: 72)
            }
            nearbyText(match, isUnread: isUnread)
            if !stacked, isUnread, match.thumbnail != nil {
                DeskPicture(item: match)
                    .frame(width: isSmall ? 84 : 108, height: isSmall ? 56 : 72)
            }
        }
        .multilineTextAlignment(.leading)
        .padding(.vertical, Spacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }

    private func nearbyText(_ match: Item, isUnread: Bool) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(match.title)
                .font(.groveListTitle)
                .foregroundStyle(Color.textPrimary)
            if let words = ReadingDesk.lastWords(on: match) {
                Text(words)
                    .font(.groveBodySecondary)
                    .foregroundStyle(Color.textSecondary)
                    .lineLimit(3)
            } else if isUnread, let passage = nearby?.passages[match.id] {
                // Its author's words, in the serif like every quoted passage.
                Text("“\(passage)”")
                    .font(.groveListTitle)
                    .fontWeight(.regular)
                    .foregroundStyle(Color.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else if isUnread, let about = NearbyReading.about(match) {
                Text(about)
                    .font(.groveBodySecondary)
                    .foregroundStyle(Color.textSecondary)
                    .lineLimit(2)
            }
            let tags = NearbyReading.sharedTags(item, match).prefix(3)
            if !tags.isEmpty {
                Text("Both tagged \(tags.joined(separator: ", "))")
                    .font(.groveMeta)
                    .foregroundStyle(Color.textTertiary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A mark and what the user wrote on it. The source speaks in the serif, the
/// user in the sans, so the two voices are told apart without labels.
struct PassageText: View {
    let block: ReflectionBlock

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            if let highlight = block.highlight, !highlight.isEmpty {
                Text(highlight)
                    .font(.groveListTitle)
                    .fontWeight(.regular)
                    .foregroundStyle(Color.textPrimary)
            }
            if !block.content.isEmpty {
                Text(block.content)
                    .font(.groveBody)
                    .foregroundStyle(Color.textPrimary)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .textSelection(.enabled)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Presenting

extension View {
    /// The finish sheet, shown while `item` is set. Attach it to the view that
    /// holds the list, not to a row or a menu: a menu is gone by the time the
    /// sheet opens, and finishing can take the row away under it. A piece
    /// opened from the sheet opens after the sheet has gone, so the two
    /// presentations never compete.
    func finishReadingSheet(
        item: Binding<Item?>,
        onOpenItem: ((Item) -> Void)?
    ) -> some View {
        modifier(FinishReadingSheet(item: item, onOpenItem: onOpenItem))
    }
}

private struct FinishReadingSheet: ViewModifier {
    @Binding var item: Item?
    let onOpenItem: ((Item) -> Void)?
    @State private var itemToOpen: Item?

    func body(content: Content) -> some View {
        content.sheet(item: $item) {
            if let itemToOpen {
                self.itemToOpen = nil
                onOpenItem?(itemToOpen)
            }
        } content: { finishing in
            FinishReadingView(
                item: finishing,
                onOpenItem: onOpenItem == nil ? nil : { match in
                    itemToOpen = match
                    item = nil
                }
            )
        }
    }
}

/// Appears at the end of a piece, over the page.
struct FinishReadingButton: View {
    let action: () -> Void

    var body: some View {
        Button("Finish", action: action)
            .buttonStyle(.grove(.primary))
            .padding(.bottom, Spacing.xl)
            .transition(.opacity)
    }
}
