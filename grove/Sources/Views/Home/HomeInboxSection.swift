import SwiftUI

/// The last line of Today on the Mac: what waits in the inbox, and a way to
/// add to it. The field itself is the floating Capture card (⌘N).
struct HomeInboxSection: View {
    @Binding var selectedItem: Item?
    @Binding var openedItem: Item?
    let inboxCount: Int
    @Binding var isExpanded: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            HStack(spacing: Spacing.xxl) {
                if inboxCount > 0 {
                    InboxLine(count: inboxCount, isExpanded: $isExpanded)
                    Spacer(minLength: 0)
                }
                Button {
                    NotificationCenter.default.post(name: .groveCaptureBar, object: nil)
                } label: {
                    Text("Add")
                        .font(.groveBody)
                        .foregroundStyle(Color.textSecondary)
                        .frame(minWidth: 44, minHeight: 44, alignment: inboxCount > 0 ? .trailing : .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Add a link or note (⌘N)")
                .accessibilityLabel("Add a link or note")
            }
            if isExpanded, inboxCount > 0 {
                InboxTriageView(selectedItem: $selectedItem, openedItem: $openedItem, isEmbedded: true)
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
