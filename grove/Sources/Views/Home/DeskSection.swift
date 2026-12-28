import SwiftUI
import SwiftData

/// The desk: the piece being read, open at the line where it was left, and a
/// few others beside it. Shared by Today on every platform.
struct DeskSection: View {
    let items: [Item]
    let onOpen: (Item) -> Void

    @Environment(\.modelContext) private var modelContext
    @State private var excerpt: ReadingExcerpt?

    private var placed: [Item] { ReadingDesk.placed(in: items) }

    var body: some View {
        let placed = placed
        let partRead = ReadingDesk.partRead(in: items, limit: ReadingDesk.comfortableSize - placed.count)
        let sheets = placed + partRead

        if let current = sheets.first {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: Spacing.xxl) {
                    currentSheet(current)
                        // ViewThatFits compares ideal widths, and a text's
                        // ideal width is its whole unwrapped line.
                        .frame(minWidth: 440, idealWidth: 440, maxWidth: .infinity)
                    otherSheets(Array(sheets.dropFirst()))
                        .frame(width: 260)
                }
                VStack(alignment: .leading, spacing: Spacing.lg) {
                    currentSheet(current)
                    otherSheets(Array(sheets.dropFirst()))
                }
            }
            .task(id: ExcerptKey(id: current.id, progress: current.readingProgress)) {
                await loadExcerpt(for: current)
            }
        } else {
            Text("Nothing on the desk. Start reading something, and it waits here at the line where you stopped.")
                .font(.groveBody)
                .foregroundStyle(Color.textSecondary)
                .frame(maxWidth: 440, alignment: .leading)
        }
    }

    private struct ExcerptKey: Hashable {
        let id: UUID
        let progress: Double
    }

    private func loadExcerpt(for item: Item) async {
        excerpt = nil
        let id = item.id
        let progress = item.readingProgress
        let service = ArticleReaderService.shared
        let loaded = await Task.detached(priority: .userInitiated) {
            service.cachedArticle(for: id).flatMap {
                ReadingExcerpt.make(html: $0.contentHTML, progress: progress)
            }
        }.value
        guard !Task.isCancelled else { return }
        excerpt = loaded
    }

    private func open(_ item: Item) {
        ReadingDesk.bringToFront(item, in: modelContext)
        onOpen(item)
    }

    // MARK: - Current piece

    private func currentSheet(_ item: Item) -> some View {
        VStack(alignment: .leading, spacing: Spacing.lg) {
            VStack(alignment: .leading, spacing: Spacing.sm) {
                Text(item.title)
                    .font(.groveTitle)
                    .foregroundStyle(Color.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                Text(meta(for: item))
                    .font(.groveBodySecondary)
                    .foregroundStyle(Color.textSecondary)
            }

            if let excerpt {
                excerptText(excerpt)
            } else if let preview = item.summary ?? item.previewText {
                Text(preview)
                    .font(.groveListTitle)
                    .fontWeight(.regular)
                    .foregroundStyle(Color.textSecondary)
                    .lineLimit(5)
            }

            Button(item.readingProgress > 0 ? "Carry on" : "Read") { open(item) }
                .buttonStyle(.grove(.primary))
                .accessibilityHint("Opens \(item.title)")
        }
        .padding(Spacing.xxl)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardStyle(cornerRadius: Radius.card)
        .contentShape(Rectangle())
        .onTapGesture { open(item) }
        .contextMenu { DeskMenuItems(item: item) }
    }

    private func excerptText(_ excerpt: ReadingExcerpt) -> some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            if !excerpt.before.isEmpty {
                Text(excerpt.before)
                    .foregroundStyle(Color.textTertiary)
                    .lineLimit(3)
                HStack(spacing: Spacing.sm) {
                    Text("You stopped here")
                        .font(.groveBodySmall)
                        .foregroundStyle(Color.textSecondary)
                    Rectangle().fill(Color.borderPrimary).frame(height: 1)
                }
            }
            Text(excerpt.next)
                .foregroundStyle(Color.textPrimary)
                .lineLimit(9)
        }
        .font(.groveListTitle)
        .fontWeight(.regular)
        .lineSpacing(5)
        .multilineTextAlignment(.leading)
    }

    // MARK: - The others

    private func otherSheets(_ items: [Item]) -> some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            ForEach(items) { item in
                Button { open(item) } label: { smallSheet(item) }
                    .buttonStyle(.plain)
                    .contextMenu { DeskMenuItems(item: item) }
            }
            if placed.count > ReadingDesk.comfortableSize {
                Text("\(placed.count) pieces on the desk. Five are easier to finish.")
                    .font(.groveBodySmall)
                    .foregroundStyle(Color.textSecondary)
            }
        }
    }

    private func smallSheet(_ item: Item) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(item.title)
                .font(.groveListTitle)
                .foregroundStyle(Color.textPrimary)
                .lineLimit(3)
            Text(meta(for: item))
                .font(.groveBodySmall)
                .foregroundStyle(Color.textSecondary)
            if let words = ReadingDesk.lastWords(on: item) {
                Divider().padding(.vertical, Spacing.xs)
                Text(words)
                    .font(.groveBodySecondary)
                    .foregroundStyle(Color.textSecondary)
                    .lineLimit(3)
            }
        }
        .multilineTextAlignment(.leading)
        .padding(Spacing.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardStyle(cornerRadius: Radius.card)
        .contentShape(Rectangle())
    }

    private func meta(for item: Item) -> String {
        var parts: [String] = []
        if let source = item.sourceURL, !source.isEmpty { parts.append(domainFrom(source)) }
        if let minutes = ReadingDesk.minutesLeft(item) {
            parts.append(item.readingProgress > 0 ? "\(minutes) min left" : "\(minutes) min")
        }
        return parts.isEmpty ? item.type.displayName : parts.joined(separator: ", ")
    }
}

/// Put on or take off the desk, for any item's menu.
struct DeskMenuItems: View {
    let item: Item
    @Environment(\.modelContext) private var modelContext

    var body: some View {
        if item.deskedAt == nil {
            Button {
                ReadingDesk.place(item, in: modelContext)
            } label: {
                Label("Put on Desk", systemImage: "book")
            }
        } else {
            Button {
                ReadingDesk.putBack(item, in: modelContext)
            } label: {
                Label("Take off Desk", systemImage: "book.closed")
            }
        }
    }
}
