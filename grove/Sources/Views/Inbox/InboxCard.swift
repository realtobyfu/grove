import SwiftUI
import SwiftData

struct InboxCard: View {
    let item: Item
    let isSelected: Bool
    /// Boards offered as one-click "keep + file" chips, recommended first.
    var suggestedBoards: [Board] = []
    let onKeep: () -> Void
    let onDrop: () -> Void
    var onQueue: ((ReadLaterPreset) -> Void)?
    var onConfirmTag: ((Tag) -> Void)?
    var onDismissTag: ((Tag) -> Void)?
    /// Keep the item and file it into this board in a single gesture.
    var onFileToBoard: ((Board) -> Void)?
    /// Open the full board picker for this item.
    var onMoreBoards: (() -> Void)?

    private var isFetchingMetadata: Bool {
        item.isAwaitingMetadata()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            // Cover image
            if let thumbnailData = item.thumbnail {
                CoverImageView(
                    imageData: thumbnailData,
                    height: 140,
                    showPlayOverlay: item.type == .video,
                    cornerRadius: Radius.control
                )
            }

            HStack(alignment: .top, spacing: 0) {
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    if isFetchingMetadata {
                        // URL title not yet resolved — show raw URL in mono
                        Text(item.title)
                            .font(.groveMeta)
                            .foregroundStyle(Color.textSecondary)
                            .lineLimit(2)
                        HStack(spacing: Spacing.xs) {
                            ProgressView()
                                .controlSize(.small)
                            Text("Fetching title…")
                                .font(.groveMeta)
                                .foregroundStyle(Color.textTertiary)
                        }
                    } else {
                        Text(item.title)
                            .font(.groveItemTitle)
                            .foregroundStyle(Color.textPrimary)
                            .lineLimit(3)
                    }

                    // Source domain and capture date
                    HStack(spacing: Spacing.sm) {
                        if let url = item.sourceURL, !url.isEmpty {
                            Text(domainFrom(url))
                                .font(.groveMeta)
                                .foregroundStyle(Color.textSecondary)
                                .lineLimit(1)
                        } else {
                            Text(item.type.displayName)
                                .font(.groveMeta)
                                .foregroundStyle(Color.textSecondary)
                        }

                        Text(item.createdAt.formatted(.relative(presentation: .named)))
                            .font(.groveMeta)
                            .foregroundStyle(Color.textTertiary)
                    }
                }

                Spacer()
            }

            // One-line summary if available
            if let summary = item.summary, !summary.isEmpty {
                Text(summary)
                    .font(.groveBodySecondary)
                    .foregroundStyle(Color.textSecondary)
                    .lineLimit(3)
            } else if let preview = item.previewText {
                // Fall back to content preview
                Text(preview)
                    .font(.groveBodySecondary)
                    .foregroundStyle(Color.textSecondary)
                    .lineLimit(3)
            }

            // Auto-tags with confirm/dismiss actions
            if !item.tags.isEmpty {
                FlowLayout(spacing: Spacing.xs) {
                    ForEach(item.tags.prefix(5)) { tag in
                        TagChip(tag: tag, mode: .autoTag(
                            onConfirm: { onConfirmTag?(tag) },
                            onDismiss: { onDismissTag?(tag) }
                        ))
                    }
                    if item.tags.count > 5 {
                        Text("+\(item.tags.count - 5)")
                            .font(.groveTag)
                            .foregroundStyle(Color.textTertiary)
                    }
                }
            }

            // One-gesture filing: keep + assign, no modal.
            if !suggestedBoards.isEmpty, onFileToBoard != nil {
                boardChipsRow
            }

            // Action buttons
            HStack(spacing: Spacing.sm) {
                Button {
                    onKeep()
                } label: {
                    Text("Keep")
                }
                .buttonStyle(.grove(.primary, size: .compact))
                .help("Keep in the library")

                // With boards suggested, "More…" stands beside them.
                if suggestedBoards.isEmpty, let onMoreBoards {
                    Button("File to\u{2026}", action: onMoreBoards)
                        .buttonStyle(.grove(.secondary, size: .compact))
                        .help("Keep and choose a board")
                }

                Menu {
                    ForEach(ReadLaterPreset.allCases) { preset in
                        Button {
                            onQueue?(preset)
                        } label: {
                            Text(preset.label)
                        }
                    }
                } label: {
                    Text("Later")
                }
                .menuStyle(.button)
                .menuIndicator(.hidden)
                .buttonStyle(.grove(.secondary, size: .compact))
                .disabled(onQueue == nil)
                .help("Take it out of the inbox until a time you choose")

                Button {
                    onDrop()
                } label: {
                    Text("Drop")
                }
                .buttonStyle(.grove(.secondary, size: .compact))
                .help("Remove from the inbox without keeping it")
            }
        }
        .padding(Spacing.lg)
        .background(Color.bgCard)
        // Before the corners are cut, so a selected card keeps its shape.
        .selectedItemStyle(isSelected)
        .clipShape(RoundedRectangle(cornerRadius: Radius.card))
        .contentShape(Rectangle())
    }

    // MARK: - Board Chips

    /// Recommended board first, then up to two alternates, then "More…".
    /// Tapping a chip keeps and files the item in one action.
    private var boardChipsRow: some View {
        HStack(alignment: .center, spacing: Spacing.sm) {
            Text("File to")
                .sectionHeaderStyle()
                .fixedSize()

            chipFlow
        }
    }

    private var chipFlow: some View {
        FlowLayout(spacing: Spacing.xsm) {
            ForEach(Array(suggestedBoards.prefix(3).enumerated()), id: \.element.id) { index, board in
                BoardFilingChip(
                    title: board.title,
                    isRecommended: index == 0,
                    action: { onFileToBoard?(board) }
                )
                .help("Keep and file to \(board.title)")
            }

            if let onMoreBoards {
                BoardFilingChip(
                    title: "More\u{2026}",
                    isRecommended: false,
                    action: onMoreBoards
                )
                .help("Choose a board")
            }
        }
    }
}

// MARK: - Filing Chip

/// Quiet monochrome chip. The recommended board reads in full ink with a
/// solid hairline; alternates sit back in secondary ink.
private struct BoardFilingChip: View {
    let title: String
    let isRecommended: Bool
    let action: () -> Void

    @State private var isHovering = false

    private static let verticalPadding: CGFloat = 3

    private var ink: Color {
        if isHovering { return Color.textPrimary }
        return isRecommended ? Color.textPrimary : Color.textSecondary
    }

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.groveBodySmall)
                .foregroundStyle(ink)
                .lineLimit(1)
                .padding(.horizontal, Spacing.sm)
                .padding(.vertical, Self.verticalPadding)
                #if os(iOS)
                .frame(minHeight: LayoutDimensions.minTouchTarget)
                #endif
                .overlay(
                    RoundedRectangle(cornerRadius: Radius.tag)
                        .stroke(
                            isRecommended || isHovering ? Color.borderPrimary : Color.borderTag,
                            lineWidth: 1
                        )
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
    }
}
