import SwiftUI
import SwiftData

/// ⌘F: a line at the top of the page. The page stays in view until there are
/// words to look for; then the results take its place.
struct SearchOverlayView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Binding var isPresented: Bool
    /// Whether the results cover the page.
    @Binding var isShowingResults: Bool
    @State private var viewModel: SearchViewModel?
    @State private var selectedIndex = 0
    @State private var hoveredIndex: Int?
    /// The pieces of the tag that was chosen, until the words change.
    @State private var tagSection: SearchResultSection?
    @FocusState private var isQueryFieldFocused: Bool

    /// What to search for at once, from a grove://search link.
    var initialQuery: String?

    /// Optional board scope for board-context search
    var scopeBoard: Board?

    /// Called when a result is selected — navigates to item or board
    var onSelectItem: ((Item) -> Void)?
    var onSelectBoard: ((Board) -> Void)?

    /// Every row in display order — exact-match sections, then "Related by
    /// meaning". Keyboard selection indexes into this.
    private var flatResults: [SearchResult] {
        guard let vm = viewModel, hasQuery else { return [] }
        return resultSections(vm: vm).flatMap(\.results)
    }

    /// Display sections with each one's first global row index, computed up
    /// front so row indices match `flatResults` regardless of view evaluation order.
    private func resultSections(vm: SearchViewModel) -> [SearchResultSection] {
        if let tagSection { return [tagSection] }
        var sections: [SearchResultSection] = []
        var startIndex = 0
        for type in vm.orderedSections {
            guard let sectionResults = vm.results[type], !sectionResults.isEmpty else { continue }
            sections.append(SearchResultSection(
                id: type.rawValue,
                title: type.rawValue,
                startIndex: startIndex,
                results: sectionResults
            ))
            startIndex += sectionResults.count
        }
        if !vm.semanticResults.isEmpty {
            sections.append(SearchResultSection(
                id: "semantic",
                title: "Related by meaning",
                startIndex: startIndex,
                results: vm.semanticResults
            ))
        }
        return sections
    }

    private var queryPlaceholder: String {
        if let scopeBoard {
            return "Search in \(scopeBoard.title)"
        }
        return "Search titles, notes and highlights"
    }

    var body: some View {
        VStack(spacing: 0) {
            queryField
            if hasQuery {
                overlayContent
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    .background(Color.bgPrimary)
            }
        }
        .onChange(of: hasQuery) { _, shows in isShowingResults = shows }
        .onDisappear { isShowingResults = false }
        .onAppear {
            let vm = SearchViewModel(modelContext: modelContext)
            vm.scopeBoard = scopeBoard
            viewModel = vm
            if let initialQuery, !initialQuery.isEmpty { vm.updateQuery(initialQuery) }
        }
        .onChange(of: flatResults.count) { _, newCount in
            if newCount == 0 {
                selectedIndex = 0
            } else if selectedIndex >= newCount {
                selectedIndex = max(0, newCount - 1)
            }
        }
        .onKeyPress(.upArrow) {
            if selectedIndex > 0 {
                selectedIndex -= 1
            }
            return .handled
        }
        .onKeyPress(.downArrow) {
            if selectedIndex < flatResults.count - 1 {
                selectedIndex += 1
            }
            return .handled
        }
        .onKeyPress(.return) {
            viewModel?.flushPendingSearch()
            selectCurrentResult()
            return .handled
        }
        .onKeyPress(.escape) {
            isPresented = false
            return .handled
        }
    }

    // MARK: - Query Field

    private var hasQuery: Bool {
        !(viewModel?.query ?? "").isEmpty
    }

    private var queryField: some View {
        PageLine(
            prompt: queryPlaceholder,
            text: queryBinding,
            isFocused: $isQueryFieldFocused,
            onSubmit: {
                viewModel?.flushPendingSearch()
                selectCurrentResult()
            },
            onClose: { isPresented = false },
            // A click elsewhere puts an empty line away.
            onLeave: { if !hasQuery { isPresented = false } }
        ) {
            if let vm = viewModel, vm.isSearching {
                ProgressView()
                    .controlSize(.small)
                    .tint(Color.textMuted)
            }
        }
    }

    private var queryBinding: Binding<String> {
        Binding(
            get: { viewModel?.query ?? "" },
            set: { newValue in
                // The field also reports its words when they did not change.
                guard newValue != viewModel?.query else { return }
                tagSection = nil
                viewModel?.updateQuery(newValue)
                selectedIndex = 0
            }
        )
    }

    // MARK: - Content

    @ViewBuilder
    private var overlayContent: some View {
        if let vm = viewModel {
            if !vm.hasAnyResults {
                quietLine(vm.isSearching ? "Searching…" : noMatchesLine(query: vm.query))
            } else {
                resultsList(vm: vm)
            }
        } else {
            quietLine("Searching…")
        }
    }

    private func noMatchesLine(query: String) -> String {
        "Nothing matches \u{201C}\(query)\u{201D}."
    }

    private func quietLine(_ text: String) -> some View {
        Text(text)
            .font(.groveGhostText)
            .foregroundStyle(Color.textMuted)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, LayoutDimensions.contentPaddingH)
            .padding(.vertical, Spacing.lg)
    }

    // MARK: - Results List

    private func resultsList(vm: SearchViewModel) -> some View {
        let sections = resultSections(vm: vm)
        return ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    // Only "Related by meaning" has rows: say so before it.
                    if vm.totalResultCount == 0 && !vm.isSearching {
                        Text(noMatchesLine(query: vm.query))
                            .font(.groveGhostText)
                            .foregroundStyle(Color.textMuted)
                            .padding(.horizontal, Spacing.md)
                            .padding(.bottom, Spacing.sm)
                    }

                    ForEach(sections) { section in
                        sectionHeader(title: section.title, count: section.results.count)

                        ForEach(Array(section.results.enumerated()), id: \.element.id) { offset, result in
                            let globalIndex = section.startIndex + offset
                            Button {
                                selectedIndex = globalIndex
                                navigateTo(result: result)
                            } label: {
                                resultRow(
                                    result: result,
                                    isSelected: globalIndex == selectedIndex,
                                    isHovered: globalIndex == hoveredIndex
                                )
                            }
                            .buttonStyle(.plain)
                            .onHover { hovering in
                                if hovering {
                                    hoveredIndex = globalIndex
                                } else if hoveredIndex == globalIndex {
                                    hoveredIndex = nil
                                }
                            }
                            .id(globalIndex)
                        }
                    }
                }
                // Rows are inset by `md`, so their words start with the query's.
                .padding(.horizontal, LayoutDimensions.contentPaddingH - Spacing.md)
                .padding(.vertical, Spacing.md)
            }
            .scrollIndicators(.hidden)
            .onChange(of: selectedIndex) { _, newValue in
                if reduceMotion {
                    proxy.scrollTo(newValue, anchor: .center)
                } else {
                    withAnimation(.easeInOut(duration: 0.12)) {
                        proxy.scrollTo(newValue, anchor: .center)
                    }
                }
            }
        }
    }

    /// Section header set like a table-of-contents entry: tracked mono label,
    /// dotted leader, result count as the page number.
    private func sectionHeader(title: String, count: Int) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
            Text(title)
                .sectionHeaderStyle()
                .lineLimit(1)
                .layoutPriority(1)

            SearchTOCLeader()
                .frame(minWidth: Spacing.sm)

            Text("\(count)")
                .font(.groveMeta)
                .foregroundStyle(Color.textTertiary)
                .monospacedDigit()
                .fixedSize()
        }
        .padding(.horizontal, Spacing.md)
        .padding(.top, Spacing.md)
        .padding(.bottom, Spacing.xs)
        .accessibilityElement(children: .combine)
    }

    private func resultRow(result: SearchResult, isSelected: Bool, isHovered: Bool) -> some View {
        let isLit = isSelected || isHovered
        return HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
            Image(systemName: symbolName(for: result))
                .font(.groveMeta)
                .foregroundStyle(Color.textMuted)
                .frame(width: Spacing.lg)

            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text(result.title)
                    .font(.groveListTitle)
                    .foregroundStyle(isLit ? Color.textPrimary : Color.textSecondary)
                    .lineLimit(1)

                if let subtitle = result.subtitle {
                    Text(subtitle)
                        .font(.groveMeta)
                        .foregroundStyle(Color.textTertiary)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, Spacing.md)
        .padding(.vertical, Spacing.sm)
        .frame(maxWidth: .infinity, alignment: .leading)
        // Hover only darkens the ink. The rule and wash mark the one row that
        // return will open, so the pointer can never show a second selection.
        .background(isSelected ? Color.textPrimary.opacity(0.045) : Color.clear)
        .overlay(alignment: .leading) {
            if isSelected {
                Rectangle()
                    .fill(Color.textPrimary)
                    .frame(width: 2)
            }
        }
        .clipShape(.rect(cornerRadius: Radius.control))
        .contentShape(.rect)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.12), value: isLit)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func symbolName(for result: SearchResult) -> String {
        switch result.type {
        case .item:
            result.item?.type.iconName ?? "doc"
        case .reflection:
            "text.alignleft"
        case .tag:
            result.tag?.category.iconName ?? "tag"
        case .board:
            // The sidebar's sign for questions.
            result.board?.isQuestion == true ? "questionmark.circle" : result.board?.icon ?? "folder"
        }
    }

    // MARK: - Navigation

    private func selectCurrentResult() {
        let flat = flatResults
        guard selectedIndex >= 0 && selectedIndex < flat.count else { return }
        navigateTo(result: flat[selectedIndex])
    }

    private func navigateTo(result: SearchResult) {
        // A tag has no page of its own, so its pieces are listed here.
        if let tag = result.tag {
            showPieces(of: tag)
            return
        }

        isPresented = false

        switch result.type {
        case .item:
            if let item = result.item {
                onSelectItem?(item)
            }
        case .reflection:
            // Navigate to the reflection's parent item
            if let item = result.item {
                onSelectItem?(item)
            }
        case .tag:
            break
        case .board:
            if let board = result.board {
                onSelectBoard?(board)
            }
        }
    }

    private func showPieces(of tag: Tag) {
        let pieces = tag.items
            .filter { item in
                guard item.status != .archived, item.status != .dismissed else { return false }
                guard let scopeBoard else { return true }
                return item.boards.contains { $0.id == scopeBoard.id }
            }
            .sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
        tagSection = SearchResultSection(
            id: "tag-\(tag.id)",
            title: tag.name,
            startIndex: 0,
            results: pieces.map {
                SearchResult(
                    type: .item,
                    title: $0.title,
                    subtitle: $0.type.displayName,
                    score: 1,
                    item: $0,
                    board: nil,
                    tag: nil,
                    reflection: nil
                )
            }
        )
        selectedIndex = 0
    }
}

private struct SearchResultSection: Identifiable {
    let id: String
    let title: String
    /// Global index of this section's first row in the overlay's flat result list.
    let startIndex: Int
    let results: [SearchResult]
}

/// Dotted leader between a section label and its count, as in SidebarView.
private struct SearchTOCLeader: View {
    var body: some View {
        LeaderLine()
            .stroke(style: StrokeStyle(lineWidth: 1, dash: [1, 3]))
            .foregroundStyle(Color.borderTagDashed)
            .frame(height: 1)
            .accessibilityHidden(true)
    }

    private struct LeaderLine: Shape {
        func path(in rect: CGRect) -> Path {
            var path = Path()
            path.move(to: CGPoint(x: 0, y: rect.midY))
            path.addLine(to: CGPoint(x: rect.width, y: rect.midY))
            return path
        }
    }
}
