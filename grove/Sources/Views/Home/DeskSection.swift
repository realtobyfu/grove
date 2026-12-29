import SwiftUI
import SwiftData

/// The desk. Where there is room, sheets as long as what is left to read
/// (`DeskSheets`). On iPhone and at the largest text sizes, the piece being
/// read and then the others in a list with the minutes left. Shared by Today
/// on every platform.
struct DeskSection: View {
    let items: [Item]
    /// The piece whose finish sheet is up. The page presents the sheet, since
    /// this section leaves the page when the last piece on it is finished.
    @Binding var finishing: Item?
    let onOpen: (Item) -> Void

    @Environment(\.modelContext) private var modelContext
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var isCompact: Bool { horizontalSizeClass == .compact }

    var body: some View {
        let placed = ReadingDesk.placed(in: items)
        let partRead = ReadingDesk.partRead(in: items, limit: ReadingDesk.comfortableSize - placed.count)
        let pieces = placed + partRead

        if let current = pieces.first {
            let others = pieces.dropFirst()
            if !isCompact, !dynamicTypeSize.isAccessibilitySize {
                DeskSheets(pieces: pieces, finishing: $finishing, onOpen: open, spokenLabel: spokenLabel)
                    .frame(maxWidth: 1240, alignment: .leading)
            } else {
                VStack(alignment: .leading, spacing: isCompact ? 32 : 40) {
                    lead(current)
                    list("Also reading", others.filter { $0.readingProgress > 0 })
                    list("Not started", others.filter { $0.readingProgress <= 0 })
                }
                .frame(maxWidth: 860, alignment: .leading)
            }
        }
    }

    private func open(_ item: Item) {
        ReadingDesk.bringToFront(item, in: modelContext)
        onOpen(item)
    }

    // MARK: - The piece being read

    private func lead(_ item: Item) -> some View {
        Button { open(item) } label: {
            if isCompact || dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: Spacing.lg) {
                    DeskPicture(item: item)
                        .frame(maxWidth: .infinity)
                        .frame(height: 200)
                    leadText(item)
                }
            } else {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .top, spacing: Spacing.xxxl) {
                        DeskPicture(item: item)
                            .frame(width: 332, height: 221)
                        // ViewThatFits compares ideal widths, and a text's
                        // ideal width is its whole unwrapped line.
                        leadText(item)
                            .frame(minWidth: 240, idealWidth: 240, maxWidth: .infinity, alignment: .leading)
                    }
                    VStack(alignment: .leading, spacing: Spacing.lg) {
                        DeskPicture(item: item)
                            .frame(maxWidth: 440)
                            .frame(height: 221)
                        leadText(item)
                    }
                }
            }
        }
        .buttonStyle(.plain)
        .contextMenu { DeskMenuItems(item: item, isShownOnDesk: true) { finishing = item } }
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(spokenLabel(item))
        .accessibilityHint(item.readingProgress > 0 ? "Opens where you stopped" : "Opens it")
    }

    private func leadText(_ item: Item) -> some View {
        // At the largest text sizes the board gets its own line, and the
        // limits rise, because a line holds only a few words.
        let hasLargeText = dynamicTypeSize.isAccessibilitySize
        let timeAndBoard = hasLargeText
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.md))
            : AnyLayout(HStackLayout(spacing: Spacing.lg))
        return VStack(alignment: .leading, spacing: Spacing.md) {
            Text(item.title)
                .font(.groveTitle)
                .foregroundStyle(Color.textPrimary)
                .lineLimit(hasLargeText ? nil : 4)
            if let about = ReadingDesk.about(item) {
                Text(about)
                    .font(.groveBody)
                    .foregroundStyle(Color.textPrimary)
                    // Never without a limit: it may be the piece's whole text.
                    .lineLimit(hasLargeText ? 10 : 3)
            }
            if let words = ReadingDesk.lastWords(on: item) {
                Text("“\(words)”")
                    .font(.groveGhostText)
                    .foregroundStyle(Color.textSecondary)
                    .lineLimit(hasLargeText ? 6 : 2)
            }
            // The whole block opens the piece; the open book says that it does,
            // and the time beside it says what the book is for.
            timeAndBoard {
                Label(time(item) ?? "Read", systemImage: "book")
                    .labelStyle(.titleAndIcon)
                    .font(.groveBody)
                    .foregroundStyle(Color.textPrimary)
                    .padding(.horizontal, Spacing.md)
                    .padding(.vertical, Spacing.xsm)
                    .overlay {
                        RoundedRectangle(cornerRadius: Radius.control).stroke(Color.textPrimary, lineWidth: 1)
                    }
                    .fixedSize()
                if let board = item.boards.first {
                    Text(board.title)
                        .font(.groveMeta)
                        .foregroundStyle(Color.textSecondary)
                        .lineLimit(hasLargeText ? nil : 2)
                }
            }
            .padding(.top, Spacing.xs)
        }
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
        .contentShape(Rectangle())
    }

    // MARK: - The others

    @ViewBuilder
    private func list(_ heading: String, _ pieces: [Item]) -> some View {
        if !pieces.isEmpty {
            VStack(alignment: .leading, spacing: Spacing.sm) {
                DeskHeading(title: heading, count: pieces.count)
                ForEach(pieces) { item in
                    Button { open(item) } label: {
                        if isCompact { titleRow(item) } else { row(item) }
                    }
                        .buttonStyle(.plain)
                        .contextMenu { DeskMenuItems(item: item, isShownOnDesk: true) { finishing = item } }
                        .accessibilityElement(children: .ignore)
                        .accessibilityAddTraits(.isButton)
                        .accessibilityLabel(spokenLabel(item))
                }
            }
        }
    }

    /// iPhone: the title and how long is left.
    private func titleRow(_ item: Item) -> some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.xs))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Spacing.lg))
        return layout {
            Text(item.title)
                .font(.groveItemTitle)
                .foregroundStyle(Color.textPrimary)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let time = time(item) {
                Text(time)
                    .font(.groveMeta)
                    .foregroundStyle(Color.textSecondary)
                    .fixedSize()
            }
        }
        .multilineTextAlignment(.leading)
        .padding(.vertical, Spacing.sm)
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }

    private func row(_ item: Item) -> some View {
        let stacked = dynamicTypeSize.isAccessibilitySize
        return HStack(alignment: stacked ? .top : .center, spacing: stacked ? 14 : Spacing.xl) {
            DeskPicture(item: item)
                .frame(width: stacked ? 84 : 108, height: stacked ? 56 : 72)

            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text(item.title)
                    .font(.groveItemTitle)
                    .foregroundStyle(Color.textPrimary)
                    .lineLimit(stacked ? nil : 2)
                if let about = ReadingDesk.about(item) {
                    Text(about)
                        .font(.groveBodySecondary)
                        .foregroundStyle(Color.textSecondary)
                        .lineLimit(stacked ? 5 : 1)
                }
                if stacked, !details(item).isEmpty {
                    Text(details(item).joined(separator: " · "))
                        .font(.groveMeta)
                        .foregroundStyle(Color.textSecondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if !stacked {
                VStack(alignment: .trailing, spacing: 2) {
                    ForEach(details(item), id: \.self) { Text($0).lineLimit(1) }
                }
                .font(.groveMeta)
                .foregroundStyle(Color.textSecondary)
                .frame(maxWidth: 180, alignment: .trailing)
                .fixedSize(horizontal: true, vertical: false)
            }
        }
        .multilineTextAlignment(.leading)
        .padding(.vertical, Spacing.sm)
        .contentShape(Rectangle())
    }

    // MARK: - Words

    /// The time left, and the board it is kept for.
    private func details(_ item: Item) -> [String] {
        [time(item), item.boards.first?.title].compactMap { $0 }
    }

    private func time(_ item: Item) -> String? {
        ReadingDesk.minutesLeft(item).map { item.readingProgress > 0 ? "\($0) min left" : "\($0) min" }
    }

    /// Color alone never carries how far a piece was read.
    private func spokenLabel(_ item: Item) -> String {
        var parts = [item.title]
        if let about = ReadingDesk.about(item) { parts.append(String(about.prefix(200))) }
        if item.readingProgress > 0 {
            parts.append("\(Int((min(item.readingProgress, 1) * 100).rounded())) percent read")
        }
        return (parts + details(item)).joined(separator: ", ")
    }
}

/// "ALSO READING 3", in the app's section-heading type.
struct DeskHeading: View {
    let title: String
    let count: Int

    var body: some View {
        HStack(spacing: Spacing.sm) {
            Text(title)
            Text("\(count)").foregroundStyle(Color.textPrimary)
        }
        .sectionHeaderStyle()
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// A cover in color as far as the piece was read and in pale grey after it.
/// Without a cover, the piece's own opening words.
struct DeskPicture: View {
    let item: Item
    /// Off where something else says how far the piece was read.
    var showsProgress = true
    var cornerRadius: CGFloat = Radius.control

    var body: some View {
        let progress = showsProgress ? item.shownProgress : 1
        GeometryReader { proxy in
            let size = proxy.size
            if let image = Self.image(for: item) {
                ZStack(alignment: .topLeading) {
                    Color.bgInput
                    fill(image, size).saturation(0).opacity(0.42)
                    fill(image, size)
                        .mask(alignment: .leading) { Rectangle().frame(width: size.width * progress) }
                }
            } else {
                // Its opening words, set small like a page seen from afar.
                Text(words)
                    .font(.custom("Newsreader-Regular", size: size.width > 160 ? 12 : 9))
                    .foregroundStyle(progress > 0 ? Color.textSecondary : Color.textMuted)
                    .multilineTextAlignment(.leading)
                    .padding(min(Spacing.md, size.width * 0.1))
                    .frame(width: size.width, height: size.height, alignment: .topLeading)
                    .background(Color.bgCard)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
        .accessibilityHidden(true)
    }

    private var words: String {
        String((item.previewText ?? ReadingDesk.about(item) ?? item.title).prefix(600))
    }

    private func fill(_ image: Image, _ size: CGSize) -> some View {
        image
            .resizable()
            .interpolation(.high)
            .scaledToFill()
            .frame(width: size.width, height: size.height)
            .clipped()
    }

    // The Questions page shows many of these, so each is decoded once.
    #if os(macOS)
    private static let cache = NSCache<NSString, NSImage>()
    #else
    private static let cache = NSCache<NSString, UIImage>()
    #endif

    private static func image(for item: Item) -> Image? {
        guard let data = item.thumbnail else { return nil }
        let key = "\(item.id)-\(data.count)" as NSString
        #if os(macOS)
        guard let image = cache.object(forKey: key) ?? NSImage(data: data) else { return nil }
        cache.setObject(image, forKey: key)
        return Image(nsImage: image)
        #else
        guard let image = cache.object(forKey: key) ?? UIImage(data: data) else { return nil }
        cache.setObject(image, forKey: key)
        return Image(uiImage: image)
        #endif
    }
}

/// Put on or take off the desk, and finish, for any item's menu.
struct DeskMenuItems: View {
    let item: Item
    /// For the desk's own menus: whatever stands there can be taken off.
    var isShownOnDesk = false
    /// Opens the finish sheet, which the view around the menu presents with
    /// `finishReadingSheet`. Without it the menu does not offer to finish.
    var onFinish: (() -> Void)? = nil
    @Environment(\.modelContext) private var modelContext

    /// Started here and left, so the desk offers it without being asked. It
    /// can be kept there or taken off, like a piece the user put there.
    private var isOffered: Bool {
        item.deskedAt == nil && (isShownOnDesk || ReadingDesk.isOffered(item))
    }

    var body: some View {
        if item.deskedAt == nil {
            Button {
                ReadingDesk.place(item, in: modelContext)
            } label: {
                Label(isOffered ? "Keep on Desk" : "Put on Desk", systemImage: "book")
            }
        }
        if item.deskedAt != nil || isOffered {
            Button {
                ReadingDesk.putBack(item, in: modelContext)
            } label: {
                Label("Take off Desk", systemImage: "book.closed")
            }
        }
        if let onFinish, let title = Self.finishTitle(for: item) {
            Button(action: onFinish) {
                Label(title, systemImage: "checkmark")
            }
        }
        #if os(macOS)
        Button {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(item.groveURL.absoluteString, forType: .string)
        } label: {
            Label("Copy Grove Link", systemImage: "link")
        }
        #endif
    }

    /// True wherever it was read: here, on paper or in another app. Nil when
    /// there is nothing to finish.
    static func finishTitle(for item: Item) -> String? {
        guard item.finishedAt == nil else { return nil }
        switch item.type {
        case .note: return nil
        case .video, .courseLecture: return "I\u{2019}ve Watched This\u{2026}"
        case .article, .codebase: return "I\u{2019}ve Read This\u{2026}"
        }
    }
}
