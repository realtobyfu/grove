import SwiftUI
import SwiftData

/// Inline follow input for the Following surface: paste a newspaper, blog,
/// or site URL and Grove discovers its feed, subscribes, and fetches the
/// first posts immediately. On the Mac it is a plain line to type in, like Add
/// and Search; iPhone and iPad keep the field.
struct FollowFeedBar: View {
    @Environment(\.modelContext) private var modelContext

    /// Opens the curated newsletter directory; the trailing shortcut is
    /// hidden when nil (e.g. compact placements).
    var onBrowseDirectory: (() -> Void)? = nil

    @State private var urlText = ""
    @State private var isValidating = false
    @State private var errorText: String?
    @State private var confirmationText: String?
    @State private var confirmationDismissTask: Task<Void, Never>?
    @FocusState private var isFocused: Bool

    private var trimmedURL: String {
        urlText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            HStack(spacing: Spacing.md) {
                inputField

                if let onBrowseDirectory {
                    Button {
                        onBrowseDirectory()
                    } label: {
                        HStack(spacing: Spacing.xs) {
                            Image(systemName: "newspaper")
                                .font(.groveMeta)
                            Text("Directory")
                                .font(.groveBodySmall)
                        }
                        .foregroundStyle(Color.textSecondary)
                        .padding(.horizontal, Spacing.md)
                        .padding(.vertical, Spacing.sm)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .overlay(
                        RoundedRectangle(cornerRadius: Radius.control)
                            .stroke(Color.borderPrimary, lineWidth: 1)
                    )
                    #if os(iOS)
                    .frame(minHeight: LayoutDimensions.minTouchTarget)
                    #endif
                    .help("Browse newsletters")
                    .accessibilityLabel("Browse directory")
                }
            }

            if let errorText {
                Label(errorText, systemImage: "exclamationmark.triangle")
                    .font(.groveBodySmall)
                    .foregroundStyle(Color.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .transition(.opacity)
            }

            #if os(macOS)
            if errorText == nil, let confirmationText {
                Text(confirmationText)
                    .font(.groveBodySmall)
                    .foregroundStyle(Color.textSecondary)
                    .transition(.opacity)
            }
            #endif
        }
        .animation(.easeOut(duration: 0.15), value: errorText)
    }

    // MARK: - Input Field

    #if os(macOS)
    private var inputField: some View {
        HStack(spacing: Spacing.md) {
            TextField("", text: $urlText, prompt:
                Text("Paste a site or feed URL").foregroundStyle(Color.textMuted)
            )
            .textFieldStyle(.plain)
            .font(.groveBodyLarge)
            .foregroundStyle(Color.textPrimary)
            .focused($isFocused)
            .onSubmit { follow() }
            .onChange(of: urlText) { _, _ in
                errorText = nil
            }
            .accessibilityLabel("Paste a site or feed URL")

            if isValidating {
                ProgressView()
                    .controlSize(.small)
                Text("Finding feed")
                    .font(.groveMeta)
                    .foregroundStyle(Color.textTertiary)
            } else if !trimmedURL.isEmpty {
                Button("Follow") { follow() }
                    .buttonStyle(.grove(.primary, size: .compact))
            }
        }
        // One height with and without the button, so nothing below moves.
        .frame(height: 36)
        .contentShape(Rectangle())
        .onTapGesture { isFocused = true }
        .overlay(alignment: .bottom) {
            Rectangle().fill(Color.borderPrimary).frame(height: 1)
        }
    }
    #else
    private var inputField: some View {
        HStack(spacing: Spacing.sm) {
            Image(systemName: "link")
                .font(.groveMeta)
                .foregroundStyle(Color.textMuted)
                .frame(width: 16)

            TextField("", text: $urlText, prompt:
                Text("Paste a site or feed URL")
                    .font(.groveGhostText)
                    .foregroundStyle(Color.textMuted)
            )
            .textFieldStyle(.plain)
            .font(.groveBody)
            .foregroundStyle(Color.textPrimary)
            .focused($isFocused)
            #if os(iOS)
            .keyboardType(.URL)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            #endif
            .onSubmit { follow() }
            .onChange(of: urlText) { _, _ in
                errorText = nil
            }

            if isValidating {
                HStack(spacing: Spacing.xs) {
                    ProgressView()
                        .controlSize(.small)
                    Text("Finding feed")
                        .font(.groveMeta)
                        .foregroundStyle(Color.textTertiary)
                }
            } else if !trimmedURL.isEmpty {
                Button {
                    follow()
                } label: {
                    Image(systemName: "arrow.right.circle.fill")
                        .font(.groveBody)
                        .foregroundStyle(Color.textSecondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Follow this site")
                .accessibilityHint("Finds the site's feed and subscribes.")
            }

            Text("⏎")
                .font(.groveShortcut)
                .foregroundStyle(Color.textTertiary)
        }
        .padding(.horizontal, Spacing.lg)
        .padding(.vertical, Spacing.sm)
        .background(Color.bgInput)
        .clipShape(RoundedRectangle(cornerRadius: Radius.control))
        .overlay(
            RoundedRectangle(cornerRadius: Radius.control)
                .stroke(isFocused ? Color.borderPrimary : Color.borderInput, lineWidth: 1)
        )
        .overlay {
            if let confirmationText {
                HStack(spacing: Spacing.xs) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.groveMeta)
                        .foregroundStyle(Color.textSecondary)
                    Text(confirmationText)
                        .font(.groveMeta)
                        .foregroundStyle(Color.textSecondary)
                        .lineLimit(1)
                }
                .padding(.horizontal, Spacing.md)
                .padding(.vertical, Spacing.xs)
                .background(Color.bgCard)
                .clipShape(RoundedRectangle(cornerRadius: Radius.control))
                .transition(.opacity.combined(with: .scale(scale: 0.9)))
            }
        }
    }
    #endif

    // MARK: - Follow

    private func follow() {
        let trimmed = trimmedURL
        guard !trimmed.isEmpty, !isValidating else { return }

        isValidating = true
        errorText = nil

        Task {
            defer { isValidating = false }
            switch await FeedSubscriptionService.validateAndAdd(urlString: trimmed, in: modelContext) {
            case .success(let source):
                urlText = ""
                showConfirmation("Following \(source.title ?? source.domain)")
                // Fetch right away so the first posts appear without waiting
                // for the next background refresh cycle.
                await FeedFetchService.shared.fetchNow(source, in: modelContext)
            case .failure(let error):
                errorText = error.errorDescription
            }
        }
    }

    private func showConfirmation(_ message: String) {
        confirmationDismissTask?.cancel()
        withAnimation(.easeIn(duration: 0.15)) {
            confirmationText = message
        }
        confirmationDismissTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(2.5))
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.3)) {
                confirmationText = nil
            }
        }
    }
}
