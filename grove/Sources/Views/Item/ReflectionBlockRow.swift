import SwiftUI
import SwiftData

struct ReflectionBlockRow: View {
    let block: ReflectionBlock
    var onEdit: (ReflectionBlock) -> Void
    var onDelete: (ReflectionBlock) -> Void
    var onNavigateToItemByTitle: (String) -> Void
    /// Jump to the highlighted passage in the source (nil when the item has
    /// no web-readable source to scroll).
    var onHighlightTap: ((String) -> Void)? = nil
    var modelContext: ModelContext

    @State private var isHovered = false

    /// Hover reveals delete on the Mac; a touch screen has no hover to reveal it.
    private var deleteOpacity: Double {
        #if os(iOS)
        1
        #else
        isHovered ? 1 : 0
        #endif
    }

    /// The 44pt targets sit edge to edge on iOS, where the header is tightest.
    private var headerActionSpacing: CGFloat {
        #if os(iOS)
        0
        #else
        6
        #endif
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            // Header: type label + actions
            HStack(spacing: headerActionSpacing) {
                Text(block.blockType.displayName)
                    .font(.groveBadge)
                    .tracking(0.5)
                    .foregroundStyle(Color.textTertiary)

                Spacer()

                // Before the date on the Mac: hidden at the end of the line,
                // it left a gap at the edge.
                #if os(macOS)
                deleteButton
                #endif

                Text(block.createdAt.formatted(date: .abbreviated, time: .shortened))
                    .font(.groveMeta)
                    .foregroundStyle(Color.textMuted)
                    .lineLimit(1)

                // Type menu
                Menu {
                    typeOptions
                } label: {
                    headerActionIcon(block.blockType.systemImage, color: Color.textSecondary)
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                #if os(macOS)
                .frame(width: 20)
                #endif
                .accessibilityLabel("Change type")
                .help("Change type")

                #if os(iOS)
                deleteButton
                #endif
            }

            // Highlight (linked source text)
            if let highlight = block.highlight, !highlight.isEmpty {
                HighlightQuoteChip(
                    quote: highlight,
                    onJump: onHighlightTap.map { tap in { tap(highlight) } }
                )
            }

            // Content
            if block.content.isEmpty {
                Text("Add your own words")
                    .font(.groveGhostText)
                    .foregroundStyle(Color.textTertiary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                MarkdownTextView(markdown: block.content, scale: .prose, onWikiLinkTap: onNavigateToItemByTitle)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.horizontal, Spacing.lg)
        .padding(.vertical, Spacing.md)
        // The whole row is the edit target — buttons, menus, and links inside
        // still win their own taps, but padding and header whitespace no
        // longer swallow the click.
        .contentShape(Rectangle())
        .onTapGesture { onEdit(block) }
        .contextMenu {
            Menu("Change Type") {
                typeOptions
            }
            Button(role: .destructive) {
                onDelete(block)
            } label: {
                Label("Delete", systemImage: "trash")
            }
        }
        // Hover marks the row the way the rest of the app does: a left rule
        // in ink, not a filled card floating off the page.
        .overlay(alignment: .leading) {
            Rectangle()
                .fill(Color.textPrimary)
                .frame(width: 2)
                .opacity(isHovered ? 1 : 0)
                .animation(.easeInOut(duration: 0.15), value: isHovered)
        }
        .onHover { isHovered = $0 }
        // Not a pushed cursor: a click takes the row away under the pointer,
        // and the hand then stayed.
        #if os(macOS)
        .pointerStyle(.link)
        #endif
    }

    /// Hover on the Mac, always visible on touch.
    private var deleteButton: some View {
        Button {
            onDelete(block)
        } label: {
            headerActionIcon("trash", color: Color.textMuted)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Delete reflection")
        .help("Delete")
        .opacity(deleteOpacity)
        .animation(.easeInOut(duration: 0.15), value: isHovered)
    }

    private var typeOptions: some View {
        ForEach(ReflectionBlockType.allCases, id: \.self) { type in
            Button {
                block.blockType = type
                try? modelContext.save()
            } label: {
                Label(type.displayName, systemImage: type.systemImage)
            }
        }
    }

    /// Header glyph. On iOS the 44pt frame and hit shape live inside the
    /// control's label: a plain button only hit-tests what its label draws.
    private func headerActionIcon(_ systemImage: String, color: Color) -> some View {
        Image(systemName: systemImage)
            .font(.groveMeta)
            .foregroundStyle(color)
            #if os(iOS)
            .frame(width: LayoutDimensions.minTouchTarget, height: LayoutDimensions.minTouchTarget)
            .contentShape(Rectangle())
            #endif
    }
}
