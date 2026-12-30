import SwiftUI
import SwiftData

/// Individual chat message bubble with role-based styling.
/// User messages right-aligned (dark bg), assistant left-aligned (light bg).
/// Assistant messages are rendered as Markdown, like the Mac's.
/// Long-press on assistant messages shows action sheet (Save as Reflection, Note, Copy).
struct MobileChatBubble: View {
    let message: ChatMessage
    var onSaveAsReflection: (() -> Void)?
    var onSaveAsNote: (() -> Void)?

    var body: some View {
        HStack {
            if message.role == .user {
                Spacer(minLength: 60)
            }

            VStack(alignment: message.role == .user ? .trailing : .leading, spacing: Spacing.xs) {
                messageText
                    .foregroundStyle(message.role == .user ? Color.textInverse : Color.textPrimary)
                    .textSelection(.enabled)

                Text(message.createdAt, style: .time)
                    .font(.groveMeta)
                    .foregroundStyle(message.role == .user ? Color.textInverse.opacity(0.7) : Color.textMuted)
            }
            .padding(.horizontal, Spacing.md)
            .padding(.vertical, Spacing.sm)
            .background(message.role == .user ? Color.textPrimary : Color.bgCard)
            .clipShape(RoundedRectangle(cornerRadius: Radius.card))
            .overlay {
                if message.role == .assistant {
                    RoundedRectangle(cornerRadius: Radius.card)
                        .stroke(Color.borderPrimary, lineWidth: 1)
                }
            }
            .contextMenu {
                if message.role == .assistant {
                    if let onSaveAsReflection {
                        Button {
                            onSaveAsReflection()
                        } label: {
                            Label("Save as Reflection", systemImage: "text.bubble")
                        }
                    }
                    if let onSaveAsNote {
                        Button {
                            onSaveAsNote()
                        } label: {
                            Label("Save as Note", systemImage: "note.text")
                        }
                    }
                    Button {
                        #if os(iOS)
                        UIPasteboard.general.string = message.content
                        #endif
                    } label: {
                        Label("Copy", systemImage: "doc.on.doc")
                    }
                }
            }

            if message.role == .assistant {
                Spacer(minLength: 60)
            }
        }
    }

    /// Replies are Markdown. What the user typed is shown as typed.
    @ViewBuilder
    private var messageText: some View {
        if message.role == .assistant {
            MarkdownTextView(markdown: message.content)
        } else {
            Text(message.content)
                .font(.groveBody)
        }
    }
}
