import SwiftUI
import SwiftData

struct BoardListView: View {
    let items: [Item]
    var sections: [WeekSection]?
    let canReorder: Bool
    @Binding var selectedItem: Item?
    @Binding var openedItem: Item?
    var onOpenItem: ((Item) -> Void)? = nil
    var itemContextMenu: (Item) -> AnyView
    var onMove: (IndexSet, Int) -> Void

    var body: some View {
        if canReorder {
            reorderableList
        } else {
            staticList
        }
    }

    private var reorderableList: some View {
        List {
            ForEach(items) { item in
                listRow(item: item)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        openItem(item)
                    }
                    .selectedItemStyle(selectedItem?.id == item.id)
                    .contextMenu { itemContextMenu(item) }
            }
            .onMove(perform: onMove)
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
    }

    private var staticList: some View {
        ScrollView {
            if let sections {
                VStack(spacing: 0) {
                    ForEach(sections) { section in
                        WeekSectionHeaderView(title: section.title)
                            .padding(.horizontal, LayoutDimensions.contentPaddingH)

                        staticRows(section.items)
                    }
                }
                .animation(.easeInOut(duration: 0.2), value: items.map(\.id))
            } else {
                staticRows(items)
                    .animation(.easeInOut(duration: 0.2), value: items.map(\.id))
                    .padding(.vertical, Spacing.lg)
            }
        }
    }

    /// Lines on the page, as in the Library, with no box around them.
    private func staticRows(_ items: [Item]) -> some View {
        VStack(spacing: 0) {
            ForEach(items) { item in
                staticListRow(item: item)
                Divider()
                    .padding(.leading, 40)
                    .padding(.trailing, Spacing.md)
            }
        }
        // Rows have an inset of their own; together it is the page's.
        .padding(.horizontal, LayoutDimensions.contentPaddingH - Spacing.md)
    }

    private func staticListRow(item: Item) -> some View {
        listRow(item: item)
            .contentShape(Rectangle())
            .onTapGesture {
                openItem(item)
            }
            .selectedItemStyle(selectedItem?.id == item.id)
            .transition(.opacity.combined(with: .slide))
            .contextMenu { itemContextMenu(item) }
    }

    private func listRow(item: Item) -> some View {
        HStack(spacing: Spacing.sm) {
            Image(systemName: item.type.iconName)
                .font(.groveMeta)
                .foregroundStyle(Color.textMuted)
                .frame(width: 20)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.title)
                    .font(.groveBody)
                    .foregroundStyle(Color.textPrimary)
                    .lineLimit(2)
                if let url = item.sourceURL {
                    Text(domainFrom(url))
                        .font(.groveMeta)
                        .foregroundStyle(Color.textTertiary)
                        .lineLimit(1)
                }
                if !item.tags.isEmpty {
                    HStack(spacing: Spacing.xs) {
                        ForEach(item.tags.prefix(2)) { tag in
                            TagChip(tag: tag, mode: .capsule)
                        }
                        if item.tags.count > 2 {
                            Text("+\(item.tags.count - 2)")
                                .font(.groveBadge)
                                .foregroundStyle(Color.textTertiary)
                        }
                    }
                }
            }

            Spacer()

            let connectionCount = item.outgoingConnections.count + item.incomingConnections.count
            if connectionCount > 0 {
                Label("\(connectionCount)", systemImage: "link")
                    .font(.groveMeta)
                    .foregroundStyle(Color.textSecondary)
            }

            if item.reflections.count > 0 {
                Label("\(item.reflections.count)", systemImage: "text.alignleft")
                    .font(.groveMeta)
                    .foregroundStyle(Color.textSecondary)
            }
        }
        .padding(.horizontal, Spacing.md)
        .padding(.vertical, Spacing.xsm)
    }

    private func openItem(_ item: Item) {
        selectedItem = item
        if let onOpenItem {
            onOpenItem(item)
        } else {
            openedItem = item
        }
    }
}
