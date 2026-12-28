import SwiftUI
import SwiftData

/// The desk: one picture for the piece being read, then the others as plain
/// titles. What has been read is in color, or in black for a title; the rest
/// is grey. So nothing has to say where reading stopped. Shared by Today on
/// every platform.
struct DeskSection: View {
    let items: [Item]
    let onOpen: (Item) -> Void

    @Environment(\.modelContext) private var modelContext
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @ScaledMetric(relativeTo: .title) private var plainTitleSize: CGFloat = 52
    @ScaledMetric(relativeTo: .title2) private var rowTitleSize: CGFloat = 21

    private var isCompact: Bool { horizontalSizeClass == .compact }

    var body: some View {
        let placed = ReadingDesk.placed(in: items)
        let partRead = ReadingDesk.partRead(in: items, limit: ReadingDesk.comfortableSize - placed.count)
        let pieces = placed + partRead

        if let current = pieces.first {
            VStack(alignment: .leading, spacing: isCompact ? 32 : 56) {
                lead(current)
                if pieces.count > 1 {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(pieces.dropFirst()) { item in
                            Button { open(item) } label: { row(item) }
                                .buttonStyle(.plain)
                                .contextMenu { DeskMenuItems(item: item) }
                        }
                    }
                }
            }
        } else {
            Text("What you start reading waits here.")
                .font(.groveBody)
                .foregroundStyle(Color.textSecondary)
        }
    }

    private func open(_ item: Item) {
        ReadingDesk.bringToFront(item, in: modelContext)
        onOpen(item)
    }

    // MARK: - The piece being read

    private func lead(_ item: Item) -> some View {
        Button { open(item) } label: {
            if let picture = item.thumbnail.flatMap(ReadingPicture.image(from:)) {
                if isCompact {
                    VStack(alignment: .leading, spacing: Spacing.xl) {
                        ReadingPicture(image: picture, progress: item.readingProgress)
                            .frame(maxWidth: .infinity)
                            .frame(height: 230)
                        leadText(item)
                    }
                } else {
                    ViewThatFits(in: .horizontal) {
                        HStack(alignment: .center, spacing: 44) {
                            ReadingPicture(image: picture, progress: item.readingProgress)
                                .frame(width: 440, height: 293)
                            // ViewThatFits compares ideal widths, and a text's
                            // ideal width is its whole unwrapped line.
                            leadText(item)
                                .frame(minWidth: 240, idealWidth: 240, maxWidth: .infinity, alignment: .leading)
                        }
                        VStack(alignment: .leading, spacing: Spacing.xl) {
                            ReadingPicture(image: picture, progress: item.readingProgress)
                                .frame(maxWidth: 440)
                                .frame(height: 260)
                            leadText(item)
                        }
                    }
                }
            } else {
                VStack(alignment: .leading, spacing: Spacing.xxl) {
                    Text(ReadingDesk.shadedTitle(item))
                        .font(.custom("Newsreader-Medium", fixedSize: plainTitleSize))
                        .lineLimit(4)
                        .minimumScaleFactor(0.6)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: Spacing.lg) {
                        CarryOnMark()
                        time(item)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .buttonStyle(.plain)
        .multilineTextAlignment(.leading)
        .contentShape(Rectangle())
        .contextMenu { DeskMenuItems(item: item) }
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(spokenLabel(item))
        .accessibilityHint(item.readingProgress > 0 ? "Carries on where you stopped" : "Opens it")
    }

    private func leadText(_ item: Item) -> some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            Text(item.title)
                .font(.groveTitle)
                .foregroundStyle(Color.textPrimary)
                .lineLimit(4)
                .fixedSize(horizontal: false, vertical: true)
            time(item)
        }
    }

    // MARK: - The others

    private func row(_ item: Item) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.xxl) {
            Text(ReadingDesk.shadedTitle(item))
                .font(.custom("Newsreader-Medium", fixedSize: rowTitleSize))
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
            time(item)
        }
        .multilineTextAlignment(.leading)
        .padding(.vertical, Spacing.sm)
        .frame(minHeight: 44)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spokenLabel(item))
    }

    @ViewBuilder
    private func time(_ item: Item) -> some View {
        if let text = timeText(item) {
            Text(text)
                .font(.groveBodySecondary)
                .foregroundStyle(Color.textSecondary)
                .lineLimit(1)
                .fixedSize()
        }
    }

    private func timeText(_ item: Item) -> String? {
        ReadingDesk.minutesLeft(item).map { item.readingProgress > 0 ? "\($0) min left" : "\($0) min" }
    }

    /// Color alone never carries how far a piece was read.
    private func spokenLabel(_ item: Item) -> String {
        var parts = [item.title]
        if item.readingProgress > 0 {
            parts.append("\(Int((min(item.readingProgress, 1) * 100).rounded())) percent read")
        }
        if let time = timeText(item) { parts.append(time) }
        return parts.joined(separator: ", ")
    }
}

/// A cover in color as far as the piece was read and in pale grey after it,
/// with the way back in on the line between them.
private struct ReadingPicture: View {
    let image: Image
    let progress: Double

    private static let markInset: CGFloat = 36

    static func image(from data: Data) -> Image? {
        #if os(macOS)
        NSImage(data: data).map(Image.init(nsImage:))
        #else
        UIImage(data: data).map(Image.init(uiImage:))
        #endif
    }

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let edge = size.width * min(max(progress, 0), 1)
            ZStack(alignment: .topLeading) {
                Color.bgInput
                fill(size).saturation(0).opacity(0.42)
                fill(size)
                    .mask(alignment: .leading) { Rectangle().frame(width: edge) }
                CarryOnMark()
                    .position(
                        x: min(max(edge, Self.markInset), max(size.width - Self.markInset, Self.markInset)),
                        y: size.height - Self.markInset - Spacing.sm
                    )
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        .accessibilityHidden(true)
    }

    private func fill(_ size: CGSize) -> some View {
        image
            .resizable()
            .interpolation(.high)
            .scaledToFill()
            .frame(width: size.width, height: size.height)
            .clipped()
    }
}

private struct CarryOnMark: View {
    var body: some View {
        Image(systemName: "arrow.right")
            .font(.system(size: 18, weight: .medium))
            .foregroundStyle(Color.textInverse)
            .frame(width: 48, height: 48)
            .background(Color.textPrimary, in: Circle())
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
