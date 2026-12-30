import SwiftUI
import SwiftData

/// The input area at the bottom of a dialectics chat conversation.
struct ChatInputArea: View {
    @Binding var inputText: String
    let conversation: Conversation
    let isGenerating: Bool
    let seeds: [Item]
    var onSend: () -> Void
    var onNavigateToItem: ((Item) -> Void)?

    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(spacing: Spacing.sm) {
            if !seeds.isEmpty {
                seedItemPills
            }

            HStack(alignment: .bottom, spacing: Spacing.sm) {
                TextField("Ask, challenge, or reflect...", text: $inputText, axis: .vertical)
                    .textFieldStyle(.plain)
                    .font(.groveBody)
                    .lineLimit(1...5)
                    .padding(Spacing.sm)
                    .background(Color.bgInput)
                    .clipShape(RoundedRectangle(cornerRadius: Radius.card))
                    .overlay(
                        RoundedRectangle(cornerRadius: Radius.card)
                            .stroke(Color.borderInput, lineWidth: 1)
                    )
                    .focused($isFocused)
                    .onSubmit {
                        // Words sent during an answer would be lost.
                        if !isGenerating { onSend() }
                    }
                    #if os(macOS)
                    // A conversation is opened to write in.
                    .onAppear { isFocused = true }
                    #endif

                Button {
                    onSend()
                } label: {
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.system(size: 24))
                        .foregroundStyle(
                            inputText.trimmingCharacters(in: .whitespaces).isEmpty
                                ? Color.textMuted : Color.textPrimary
                        )
                }
                .buttonStyle(.plain)
                .disabled(inputText.trimmingCharacters(in: .whitespaces).isEmpty || isGenerating)
                .accessibilityLabel("Send message")
                .accessibilityHint("Sends your message to Chat.")
            }
        }
        .padding(Spacing.md)
    }

    // MARK: - Seed Item Pills

    private var seedItemPills: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Spacing.xs) {
                Text("Context:")
                    .font(.groveBadge)
                    .foregroundStyle(Color.textMuted)
                ForEach(seeds, id: \.id) { item in
                    Button {
                        onNavigateToItem?(item)
                    } label: {
                        Text(item.title)
                            .font(.groveBadge)
                            .foregroundStyle(Color.textPrimary)
                            .padding(.horizontal, Spacing.sm)
                            .padding(.vertical, 3)
                            .background(Color.accentBadge)
                            .clipShape(RoundedRectangle(cornerRadius: Radius.control))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}
