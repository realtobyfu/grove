import SwiftUI
import SwiftData

/// The desk: the piece being read, led by its cover, and a few others as
/// covers under it. Pictures first: the only text from the piece itself is
/// the line to carry on from. Shared by Today on every platform.
struct DeskSection: View {
    let items: [Item]
    let onOpen: (Item) -> Void

    @Environment(\.modelContext) private var modelContext
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var excerpt: ReadingExcerpt?

    private var isCompact: Bool { horizontalSizeClass == .compact }

    var body: some View {
        let placed = ReadingDesk.placed(in: items)
        let partRead = ReadingDesk.partRead(in: items, limit: ReadingDesk.comfortableSize - placed.count)
        let pieces = placed + partRead

        if let current = pieces.first {
            VStack(alignment: .leading, spacing: Spacing.xxl) {
                lead(current)
                if pieces.count > 1 {
                    LazyVGrid(
                        columns: [GridItem(.adaptive(minimum: 150, maximum: 260), spacing: Spacing.lg, alignment: .top)],
                        alignment: .leading,
                        spacing: Spacing.xl
                    ) {
                        ForEach(pieces.dropFirst()) { item in
                            Button { open(item) } label: { tile(item) }
                                .buttonStyle(.plain)
                                .contextMenu { DeskMenuItems(item: item) }
                        }
                    }
                }
            }
            .task(id: ExcerptKey(id: current.id, progress: current.readingProgress)) {
                await loadExcerpt(for: current)
            }
        } else {
            Text("What you start reading waits here.")
                .font(.groveBody)
                .foregroundStyle(Color.textSecondary)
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

    // MARK: - The piece being read

    private func lead(_ item: Item) -> some View {
        Group {
            if isCompact {
                VStack(alignment: .leading, spacing: Spacing.lg) {
                    DeskCover(item: item, height: 220, titleFont: .groveTitle)
                    leadText(item)
                }
            } else {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .center, spacing: Spacing.xxl) {
                        DeskCover(item: item, height: 260, titleFont: .groveTitle)
                            .frame(width: 380)
                        // ViewThatFits compares ideal widths, and a text's
                        // ideal width is its whole unwrapped line.
                        leadText(item)
                            .frame(minWidth: 240, idealWidth: 240, maxWidth: .infinity, alignment: .leading)
                    }
                    VStack(alignment: .leading, spacing: Spacing.lg) {
                        DeskCover(item: item, height: 220, titleFont: .groveTitle)
                        leadText(item)
                    }
                }
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { open(item) }
        .contextMenu { DeskMenuItems(item: item) }
    }

    private func leadText(_ item: Item) -> some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            if item.thumbnail != nil {
                Text(item.title)
                    .font(.groveTitle)
                    .foregroundStyle(Color.textPrimary)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if item.readingProgress > 0, let next = excerpt?.next {
                Text(next)
                    .font(.groveListTitle)
                    .fontWeight(.regular)
                    .foregroundStyle(Color.textSecondary)
                    .lineLimit(2)
                    .accessibilityLabel("You stopped at: \(next)")
            }
            HStack(spacing: Spacing.md) {
                Button(item.readingProgress > 0 ? "Carry on" : "Read") { open(item) }
                    .buttonStyle(.grove(.primary))
                    .accessibilityHint("Opens \(item.title)")
                Text(meta(for: item))
                    .font(.groveBodySecondary)
                    .foregroundStyle(Color.textSecondary)
                    .lineLimit(1)
            }
        }
        .multilineTextAlignment(.leading)
    }

    // MARK: - The others

    private func tile(_ item: Item) -> some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            DeskCover(item: item, height: 120, titleFont: .groveListTitle)
            if item.thumbnail != nil {
                Text(item.title)
                    .font(.groveListTitle)
                    .foregroundStyle(Color.textPrimary)
                    .lineLimit(2)
            }
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(item.title), \(meta(for: item))")
    }

    private func meta(for item: Item) -> String {
        if let minutes = ReadingDesk.minutesLeft(item) {
            return item.readingProgress > 0 ? "\(minutes) min left" : "\(minutes) min"
        }
        if let source = item.sourceURL, !source.isEmpty { return domainFrom(source) }
        return item.type.displayName
    }
}

/// A piece's picture with a line for how far it was read. A piece with no
/// picture gets a plain cover with its title set on it, so nobody has to
/// repeat the title beside it.
private struct DeskCover: View {
    let item: Item
    let height: CGFloat
    let titleFont: Font

    var body: some View {
        Group {
            if let data = item.thumbnail {
                CoverImageView(
                    imageData: data,
                    height: height,
                    showPlayOverlay: item.type == .video,
                    cornerRadius: Radius.card
                )
            } else {
                Text(item.title)
                    .font(titleFont)
                    .foregroundStyle(Color.textPrimary)
                    .multilineTextAlignment(.leading)
                    .lineLimit(5)
                    .minimumScaleFactor(0.8)
                    .padding(Spacing.lg)
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                    .frame(height: height, alignment: .topLeading)
                    .background(Color.bgInput)
                    .clipShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
            }
        }
        .overlay(alignment: .bottomLeading) {
            if item.readingProgress > 0 {
                GeometryReader { proxy in
                    Rectangle()
                        .fill(Color.textPrimary)
                        .frame(width: proxy.size.width * min(max(item.readingProgress, 0), 1), height: 4)
                }
                .frame(height: 4)
                .background(Color.bgPrimary)
                .accessibilityHidden(true)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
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
