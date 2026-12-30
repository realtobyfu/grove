import SwiftUI
import SwiftData

struct ItemReaderHeaderView: View {
    @Bindable var vm: ItemReaderViewModel
    /// Runs the export directly — there is no interstitial sheet.
    var onExport: () -> Void
    /// Opens the finish sheet, which the reader presents.
    var onFinish: () -> Void

    @Environment(\.windowChrome) private var chrome

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            PageTitle(title: vm.item.title) {
                HStack(spacing: Spacing.sm) {
                    if vm.isEditingContent, vm.canEditContent {
                        Button("Done") { vm.toggleContentEditing() }
                            .buttonStyle(.grove(.secondary, size: .compact))
                    }
                    pageMenu
                }
            }

            if vm.item.hasLLMOverview || vm.item.isSummaryGeneratedByAI {
                AIMetaLabel(text: "AI-assisted")
            }

            // One-line summary display/edit
            if let summary = vm.item.summary, !summary.isEmpty {
                ItemReaderSummaryField(vm: vm, summary: summary)
            }

            if let sourceURL = vm.item.sourceURL, !sourceURL.isEmpty {
                sourceURLView(sourceURL: sourceURL)
            }

            Text(facts)
                .font(.groveMeta)
                .foregroundStyle(Color.textTertiary)

            if let overview = vm.item.overview, !overview.isEmpty {
                ItemCollapsibleTextBlock(
                    label: "AI Overview",
                    text: overview,
                    onSelectText: { vm.webSelectedText = $0 }
                )
                .id(vm.item.id)
            }

            // Only on an item whose edited content kept the overview's place;
            // this is what that content replaced.
            if vm.item.hasLLMOverview, let original = vm.item.originalDescription, !original.isEmpty {
                ItemCollapsibleTextBlock(
                    label: "Original Description",
                    systemImage: nil,
                    text: original,
                    startsExpanded: false,
                    onSelectText: { vm.webSelectedText = $0 }
                )
                .id(vm.item.id)
            }
        }
        .padding()
    }

    /// The day it was saved and how long it takes, in one line.
    private var facts: String {
        var parts = [vm.item.createdAt.formatted(date: .abbreviated, time: .omitted)]
        if let minutes = vm.item.readTimeMinutes { parts.append("\(minutes) min") }
        return parts.joined(separator: ", ")
    }

    private var pageMenu: some View {
        PageMenu {
            DeskMenuItems(item: vm.item, onFinish: onFinish)
            Section {
                if vm.canEditContent, !vm.isEditingContent {
                    Button("Edit", systemImage: "pencil") { vm.toggleContentEditing() }
                }
                #if os(macOS)
                // Export runs through NSSavePanel, which iPad does not have.
                Button("Export\u{2026}", systemImage: "square.and.arrow.up", action: onExport)
                #endif
                if let chrome {
                    Button("Details", systemImage: "info.circle", action: chrome.toggleDetails)
                }
            }
        }
    }

    // MARK: - Source URL View

    /// The site's name. The whole address is in the details.
    private func shortAddress(_ address: String) -> String {
        URL(string: address)?.host() ?? address
    }

    @ViewBuilder
    private func sourceURLView(sourceURL: String) -> some View {
        if vm.item.isVideoLocalFile, let path = vm.item.originalPath {
            HStack(spacing: Spacing.xs) {
                Image(systemName: "folder")
                    .font(.groveMeta)
                Text(path)
                    .font(.groveMeta)
                    .lineLimit(1)
                    .truncationMode(.head)
            }
            .foregroundStyle(Color.textSecondary)
        } else if vm.isPDFItem {
            // The document opens in the PDF pane, never the browser — this is
            // the way back in once the reader has stepped out to the overview.
            Button {
                withAnimation(.easeOut(duration: 0.2)) { vm.showPDFReader = true }
            } label: {
                HStack(spacing: Spacing.xs) {
                    Image(systemName: "doc.richtext")
                        .font(.groveMeta)
                    Text(shortAddress(sourceURL))
                        .font(.groveMeta)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                .foregroundStyle(Color.textSecondary)
                .touchTarget()
            }
            .buttonStyle(.plain)
            .help("Read in App")
            .accessibilityHint("Opens it here")
        } else if vm.readerWebURL != nil {
            // Article URL (or a remote video's embed) -- clicking opens the
            // in-app WebView reader
            Button {
                withAnimation(.easeOut(duration: 0.2)) { vm.showArticleWebView = true }
            } label: {
                HStack(spacing: Spacing.xs) {
                    Image(systemName: "doc.text.magnifyingglass")
                        .font(.groveMeta)
                    Text(shortAddress(sourceURL))
                        .font(.groveMeta)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                .foregroundStyle(Color.textSecondary)
                .touchTarget()
            }
            .buttonStyle(.plain)
            .help("Read in App")
            .accessibilityHint("Opens it here")
        } else {
            Link(destination: URL(string: sourceURL) ?? URL(string: "about:blank")!) {
                HStack(spacing: Spacing.xs) {
                    Image(systemName: "link")
                        .font(.groveMeta)
                    Text(shortAddress(sourceURL))
                        .font(.groveMeta)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                .foregroundStyle(Color.textSecondary)
                .touchTarget()
            }
        }
    }
}

private extension View {
    /// 44 points to touch on iOS, the label's own size on the Mac.
    @ViewBuilder
    func touchTarget() -> some View {
        #if os(iOS)
        frame(minWidth: LayoutDimensions.minTouchTarget, minHeight: LayoutDimensions.minTouchTarget, alignment: .leading)
            .contentShape(Rectangle())
        #else
        self
        #endif
    }
}

// MARK: - AI Meta Label

/// Bare mono-caps status line — no capsule, no fill. Hierarchy comes from the
/// mono face and tracking, like the header's other meta rows.
struct AIMetaLabel: View {
    let text: String
    var systemImage: String? = "sparkles"

    var body: some View {
        HStack(spacing: Spacing.xs) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(.system(size: 9))
            }
            Text(text.uppercased())
                .font(.groveBadge)
                .tracking(0.6)
        }
        .foregroundStyle(Color.textSecondary)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(text)
    }
}

// MARK: - Collapsible Text Block

/// Text that sits beside an item's content rather than in it, under a meta
/// label that collapses it. Whether it is open lives here and nowhere else.
struct ItemCollapsibleTextBlock: View {
    let label: String
    let systemImage: String?
    let text: String
    let onSelectText: ((String?) -> Void)?

    @State private var isExpanded: Bool

    init(
        label: String,
        systemImage: String? = "sparkles",
        text: String,
        startsExpanded: Bool = true,
        onSelectText: ((String?) -> Void)? = nil
    ) {
        self.label = label
        self.systemImage = systemImage
        self.text = text
        self.onSelectText = onSelectText
        _isExpanded = State(initialValue: startsExpanded)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            Button {
                withAnimation(.easeOut(duration: 0.2)) { isExpanded.toggle() }
            } label: {
                HStack(spacing: Spacing.sm) {
                    AIMetaLabel(text: label, systemImage: systemImage)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 9, weight: .medium))
                        .foregroundStyle(Color.textTertiary)
                        .rotationEffect(.degrees(isExpanded ? 90 : 0))
                    Spacer(minLength: 0)
                }
                .frame(minHeight: minimumRowHeight)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(label)
            .accessibilityValue(isExpanded ? "Expanded" : "Collapsed")

            if isExpanded {
                SelectableMarkdownView(markdown: text, onSelectText: onSelectText)
            }
        }
        .padding(.top, Spacing.xs)
    }

    /// Touch needs the full target; a pointer doesn't.
    private var minimumRowHeight: CGFloat {
        #if os(iOS)
        LayoutDimensions.minTouchTarget
        #else
        0
        #endif
    }
}

// MARK: - Summary Field

struct ItemReaderSummaryField: View {
    @Bindable var vm: ItemReaderViewModel
    let summary: String

    var body: some View {
        Group {
            if vm.isEditingSummary {
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    HStack(spacing: Spacing.xsm) {
                        Image(systemName: "text.quote")
                            .font(.system(size: 10))
                            .foregroundStyle(Color.textTertiary)
                        TextField("One-line summary", text: Binding(
                            get: { vm.editableSummary },
                            set: { vm.editableSummary = $0 }
                        ))
                        .font(.groveBodySecondary)
                        .textFieldStyle(.plain)
                    }
                    HStack {
                        Text("\(vm.editableSummary.count)/120")
                            .font(.groveMeta)
                            .foregroundStyle(vm.editableSummary.count > 120 ? Color.textPrimary : Color.textTertiary)
                        Spacer()
                        Button("Done") {
                            vm.finishEditingSummary()
                        }
                        .buttonStyle(.grove(.secondary, size: .compact))
                    }
                }
            } else {
                HStack(spacing: Spacing.xsm) {
                    Image(systemName: "text.quote")
                        .font(.system(size: 10))
                        .foregroundStyle(Color.textTertiary)
                    Text(summary)
                        .font(.groveBodySecondary)
                        .foregroundStyle(Color.textSecondary)
                        .lineLimit(2)
                    Spacer()
                    Button {
                        vm.beginEditingSummary(currentSummary: summary)
                    } label: {
                        Image(systemName: "pencil")
                            .font(.system(size: 10))
                            .foregroundStyle(Color.textMuted)
                            .touchTarget()
                    }
                    .buttonStyle(.plain)
                    .help("Edit summary")
                    .accessibilityLabel("Edit summary")
                }
            }
        }
    }
}
