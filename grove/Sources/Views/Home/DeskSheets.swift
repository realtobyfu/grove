import SwiftUI

/// The desk as sheets on a wall. Each piece is its picture, its title and the
/// text that is left to read, and the sheet is as long as the time that takes.
/// The words are the piece's own, starting where the reader stopped.
struct DeskSheets: View {
    let pieces: [Item]
    @Binding var finishing: Item?
    let onOpen: (Item) -> Void
    let spokenLabel: (Item) -> String

    var body: some View {
        SheetWall {
            ForEach(pieces) { item in
                DeskSheet(item: item, isLead: item.id == pieces.first?.id) { onOpen(item) }
                    .contextMenu { DeskMenuItems(item: item, isShownOnDesk: true) { finishing = item } }
                    .accessibilityElement(children: .ignore)
                    .accessibilityAddTraits(.isButton)
                    .accessibilityLabel(spokenLabel(item))
                    .accessibilityHint(item.readingProgress > 0 ? "Opens where you stopped" : "Opens it")
                    .accessibilityAction { onOpen(item) }
            }
        }
    }
}

private struct DeskSheet: View {
    let item: Item
    let isLead: Bool
    let onOpen: () -> Void

    /// Nil until it has been looked up.
    @State private var text: String?
    @State private var isHovering = false

    /// How far the text runs for one minute of reading.
    private static let pointsPerMinute: CGFloat = 26

    private var inset: CGFloat { isLead ? Spacing.xl : 14 }
    private var textSize: CGFloat { isLead ? 10 : 8 }

    /// Lines of small print. Long pieces stop at about a window's height.
    private var lineCount: Int {
        let minutes = CGFloat(ReadingDesk.minutesLeft(item) ?? 3)
        let height = min(max(minutes * Self.pointsPerMinute, 40), 460)
        return max(3, Int(height / (textSize * 1.4)))
    }

    var body: some View {
        Button(action: onOpen) {
            VStack(alignment: .leading, spacing: 10) {
                sheet
                Text(time)
                    .font(.groveMeta)
                    .foregroundStyle(Color.textSecondary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .task(id: item.id) { await loadText() }
    }

    private var sheet: some View {
        VStack(alignment: .leading, spacing: 0) {
            if item.thumbnail != nil {
                // Whole and in color: the sheet's length says what is left.
                DeskPicture(item: item, showsProgress: false, cornerRadius: 0)
                    .aspectRatio(3 / 2, contentMode: .fit)
            }
            VStack(alignment: .leading, spacing: isLead ? Spacing.sm : Spacing.xsm) {
                Text(item.title)
                    .font(isLead ? .groveTitleLarge : .groveListTitle)
                    .foregroundStyle(Color.textPrimary)
                    .lineLimit(4)
                    // Wraps in a narrow column instead of ending in dots.
                    .fixedSize(horizontal: false, vertical: true)
                if isLead, let about = ReadingDesk.about(item) {
                    Text(about)
                        .font(.groveBodySecondary)
                        .foregroundStyle(Color.textSecondary)
                        .lineLimit(3)
                        .fixedSize(horizontal: false, vertical: true)
                }
                // The space is kept whether or not the text is on this device,
                // so the length is always the time left and nothing moves.
                Text(" ")
                    .lineLimit(lineCount, reservesSpace: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    // Laid over the space at its full length and cut there, so
                    // it fades out and never ends in an ellipsis.
                    .overlay(alignment: .topLeading) {
                        Text(text ?? "")
                            .foregroundStyle(Color.textTertiary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .clipped()
                    .font(.custom("Newsreader-Regular", size: textSize))
                    .overlay { if text?.isEmpty == true { unknownLines } }
                    .mask { fade }
                    .padding(.top, Spacing.xs)
            }
            .multilineTextAlignment(.leading)
            .padding(inset)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.bgCard)
        .clipShape(RoundedRectangle(cornerRadius: Radius.control))
        .overlay {
            RoundedRectangle(cornerRadius: Radius.control)
                .stroke(isHovering ? Color.textTertiary : Color.borderPrimary, lineWidth: 1)
        }
    }

    /// Lines in place of words, for a piece whose text is not on this device.
    private var unknownLines: some View {
        VStack(spacing: textSize * 0.8) {
            ForEach(0..<max(1, lineCount * 3 / 4), id: \.self) { _ in
                Rectangle().fill(Color.borderPrimary).frame(height: 1)
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .clipped()
    }

    /// The text runs off the end of the sheet instead of stopping at a dot.
    private var fade: some View {
        VStack(spacing: 0) {
            Color.black
            LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom)
                .frame(height: 24)
        }
    }

    private var time: String {
        guard let minutes = ReadingDesk.minutesLeft(item) else {
            return item.type == .note ? "Note" : item.readingProgress > 0 ? "Started" : "Not started"
        }
        return item.readingProgress > 0 ? "\(minutes) min left" : "\(minutes) min"
    }

    private func loadText() async {
        let id = item.id
        let progress = item.readingProgress
        let written = item.ownText ?? ""
        let service = ArticleReaderService.shared
        text = await Task.detached(priority: .utility) {
            let full = service.cachedArticle(for: id)?.textContent ?? written
            return DeskSheetText.left(in: full, progress: progress)
        }.value
    }
}

/// The words a sheet shows: what comes after the place the reader stopped.
enum DeskSheetText {
    /// More than the longest sheet holds.
    static let limit = 5_000

    static func left(in text: String, progress: Double) -> String {
        let words = text.split(whereSeparator: \.isWhitespace)
        guard !words.isEmpty else { return "" }
        let share = min(max(progress, 0), 1)
        let start = min(Int(Double(words.count) * share), words.count - 1)
        var result = ""
        for word in words[start...] {
            if result.count > limit { break }
            if !result.isEmpty { result += " " }
            result += word
        }
        return result
    }
}

/// One wide column for the piece being read, and narrower ones beside it. Each
/// next sheet goes where the wall is shortest, so none is out of view sideways.
struct SheetWall: Layout {
    var spacing: CGFloat = 22
    var rowSpacing: CGFloat = 32
    var leadWidth: CGFloat = 300
    var minimumWidth: CGFloat = 180
    var maximumWidth: CGFloat = 230
    /// How much wider than planned the columns may get to fill the page.
    static let maximumStretch: CGFloat = 1.3

    struct Plan {
        var frames: [CGRect] = []
        var size: CGSize = .zero
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        plan(width: width(for: proposal), subviews: subviews).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let plan = plan(width: bounds.width, subviews: subviews)
        for (index, subview) in subviews.enumerated() {
            let frame = plan.frames[index]
            subview.place(
                at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                proposal: ProposedViewSize(width: frame.width, height: frame.height)
            )
        }
    }

    private func width(for proposal: ProposedViewSize) -> CGFloat {
        guard let width = proposal.width, width.isFinite else { return 900 }
        return max(width, minimumWidth)
    }

    private func plan(width: CGFloat, subviews: Subviews) -> Plan {
        let heights: (Int, CGFloat) -> CGFloat = { index, columnWidth in
            subviews[index].sizeThatFits(ProposedViewSize(width: columnWidth, height: nil)).height
        }
        return Self.plan(
            width: width, count: subviews.count, spacing: spacing, rowSpacing: rowSpacing,
            leadWidth: leadWidth, minimumWidth: minimumWidth, maximumWidth: maximumWidth, height: heights
        )
    }

    static func plan(
        width: CGFloat, count: Int, spacing: CGFloat, rowSpacing: CGFloat,
        leadWidth: CGFloat, minimumWidth: CGFloat, maximumWidth: CGFloat,
        height: (Int, CGFloat) -> CGFloat
    ) -> Plan {
        guard count > 0 else { return Plan() }
        var lead = min(leadWidth, width)
        let room = width - lead
        // No column is kept free for a sheet that is not there.
        var narrowCount = min(count - 1, max(0, Int(room / (minimumWidth + spacing))))
        var narrowWidth: CGFloat = 0
        if narrowCount > 0 {
            narrowWidth = min(maximumWidth, room / CGFloat(narrowCount) - spacing)
            // The wall ends where the page does, not somewhere before it.
            let gaps = CGFloat(narrowCount) * spacing
            let planned = lead + CGFloat(narrowCount) * narrowWidth
            let stretch = min(maximumStretch, max(1, (width - gaps) / planned))
            lead *= stretch
            narrowWidth *= stretch
        } else if count > 1, width - spacing - minimumWidth >= leadWidth * 0.8 {
            // Beside an open panel: both columns give a little, so the page is
            // not one column with an empty strip next to it.
            narrowCount = 1
            narrowWidth = max(minimumWidth, (width - spacing) * 0.42)
            lead = width - spacing - narrowWidth
        } else {
            lead = min(width, leadWidth * maximumStretch)
        }

        // Each column: where it starts, how wide it is, how far it is filled.
        var columns: [(x: CGFloat, width: CGFloat, bottom: CGFloat)] = [(x: 0, width: lead, bottom: 0)]
        for index in 0..<narrowCount {
            let x = lead + spacing + CGFloat(index) * (narrowWidth + spacing)
            columns.append((x: x, width: narrowWidth, bottom: 0))
        }

        var frames: [CGRect] = []
        for index in 0..<count {
            var column = 0
            if index > 0 {
                for candidate in columns.indices where columns[candidate].bottom < columns[column].bottom {
                    column = candidate
                }
            }
            let target = columns[column]
            let y = target.bottom > 0 ? target.bottom + rowSpacing : 0
            let itemHeight = height(index, target.width)
            frames.append(CGRect(x: target.x, y: y, width: target.width, height: itemHeight))
            columns[column].bottom = y + itemHeight
        }
        let bottom = columns.map { $0.bottom }.max() ?? 0
        return Plan(frames: frames, size: CGSize(width: width, height: bottom))
    }
}
