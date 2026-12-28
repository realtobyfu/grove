import SwiftUI

/// The inbox on Today: one line until it is asked for.
struct HomeInboxSection: View {
    @Binding var selectedItem: Item?
    @Binding var openedItem: Item?
    let inboxCount: Int
    @Binding var isExpanded: Bool

    var body: some View {
        if inboxCount > 0 {
            VStack(alignment: .leading, spacing: Spacing.md) {
                InboxLine(count: inboxCount, isExpanded: $isExpanded)
                if isExpanded {
                    InboxTriageView(selectedItem: $selectedItem, openedItem: $openedItem, isEmbedded: true)
                }
            }
        }
    }
}

/// "6 in the inbox", which opens and closes the inbox under it.
struct InboxLine: View {
    let count: Int
    @Binding var isExpanded: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button {
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) { isExpanded.toggle() }
        } label: {
            HStack(spacing: Spacing.sm) {
                Text("\(count) in the inbox")
                    .font(.groveBody)
                Image(systemName: "chevron.down")
                    .font(.system(size: 11, weight: .medium))
                    .rotationEffect(.degrees(isExpanded ? 180 : 0))
            }
            .foregroundStyle(Color.textSecondary)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityValue(isExpanded ? "Open" : "Closed")
    }
}
