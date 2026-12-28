import SwiftUI

/// A passage about to be saved and where it comes from. Shared by the Mac
/// capture card and the iOS capture sheet.
struct PassagePreview: View {
    let passage: String
    let address: String
    /// The title of the item the passage will join, when the page is already
    /// in the library.
    var existingTitle: String?

    @State private var showsAll = false

    /// Short passages are always shown whole.
    private var isLong: Bool {
        passage.count > 400 || passage.filter { $0 == "\n" }.count > 6
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            quote

            if isLong {
                Button(showsAll ? "Show less" : "Show all") { showsAll.toggle() }
                    .buttonStyle(.plain)
                    .font(.groveBodySmall)
                    .foregroundStyle(Color.textSecondary)
                    .underline()
                    #if os(iOS)
                    .frame(minWidth: LayoutDimensions.minTouchTarget,
                           minHeight: LayoutDimensions.minTouchTarget,
                           alignment: .leading)
                    #endif
                    .contentShape(Rectangle())
            }

            Text(address)
                .font(.groveMeta)
                .foregroundStyle(Color.textTertiary)
                .lineLimit(1)
                .truncationMode(.tail)

            if CaptureLink.isCut(passage) {
                note("Only the first \(CaptureLink.maxPassageLength) characters are kept.")
            }
            if let existingTitle {
                note("Already in your library: \(existingTitle). The passage will be added to it.")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var quote: some View {
        #if os(macOS)
        if isLong, showsAll {
            // The card floats over the window, so it scrolls inside itself.
            ScrollView { quoteText }
                .frame(height: 280)
        } else {
            quoteText.lineLimit(isLong ? 6 : nil)
        }
        #else
        quoteText.lineLimit(isLong && !showsAll ? 6 : nil)
        #endif
    }

    private var quoteText: some View {
        Text(passage)
            .font(.groveListTitle)
            .fontWeight(.regular)
            .foregroundStyle(Color.textPrimary)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(.groveBodySmall)
            .foregroundStyle(Color.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}
