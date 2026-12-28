#if os(macOS)
import AppKit
import UniformTypeIdentifiers
#endif
import SwiftUI

/// Settings view for general app preferences: appearance, onboarding, and feedback.
struct GeneralSettingsView: View {
    @Environment(OnboardingService.self) private var onboarding
    @Environment(\.openURL) private var openURL
    @State private var monochromeCoverImages = AppearanceSettings.monochromeCoverImages

    var body: some View {
        Form {
            Section("Cover Images") {
                Toggle("Black and white images", isOn: $monochromeCoverImages)
                    .onChange(of: monochromeCoverImages) { _, newValue in
                        AppearanceSettings.monochromeCoverImages = newValue
                    }

            }

            #if os(macOS)
            Section("Saving from a Browser") {
                BrowserBookmarkRow()
            }
            #endif

            Section("Onboarding") {
                Button("Replay setup") {
                    onboarding.presentReplay()
                }
                .tint(Color.textPrimary)
                .buttonStyle(.borderedProminent)

            }

            Section("Feedback") {
                Button("Send Feedback") {
                    let subject = "Grove Feedback"
                        .addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "Grove%20Feedback"
                    if let url = URL(string: "mailto:3tobiasfu@gmail.com?subject=\(subject)") {
                        #if os(macOS)
                        NSWorkspace.shared.open(url)
                        #else
                        openURL(url)
                        #endif
                    }
                }
                .tint(Color.textPrimary)
                .buttonStyle(.bordered)

                Text("Opens your email app.")
                    .font(.groveBodySmall)
                    .foregroundStyle(Color.textSecondary)
            }
        }
        .formStyle(.grouped)
        .frame(minWidth: 400)
    }
}

#if os(macOS)
/// The bookmark that sends a page and its selected text to the capture card.
private struct BrowserBookmarkRow: View {
    @State private var didCopy = false

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            HStack(spacing: Spacing.sm) {
                // Not a button: a button would take the drag for a click.
                Label(BrowserBookmark.name, systemImage: "bookmark")
                    .font(.groveBody)
                    .foregroundStyle(Color.textPrimary)
                    .padding(.horizontal, Spacing.md)
                    .padding(.vertical, Spacing.xsm)
                    .overlay(
                        RoundedRectangle(cornerRadius: Radius.control)
                            .stroke(Color.borderInput, lineWidth: 1)
                    )
                    .contentShape(Rectangle())
                    .onDrag { Self.dragProvider() }
                    .accessibilityHint("Drag to the bookmarks bar, or use Copy.")

                Button(didCopy ? "Copied" : "Copy") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(BrowserBookmark.address, forType: .string)
                    didCopy = true
                }
                .tint(Color.textPrimary)
                .buttonStyle(.bordered)
            }

            Text("Drag this to your browser\u{2019}s bookmarks bar. Or copy it, make a new bookmark and paste it as the address.")
            Text("Select some text on a page and click the bookmark. Grove opens with the page and the text, and saves nothing until you say so. Your browser may ask before it opens Grove.")
        }
        .font(.groveBodySmall)
        .foregroundStyle(Color.textSecondary)
    }

    /// The bookmark as a named link, the form browsers take in a bookmarks bar.
    /// Not tied to the main actor: the pasteboard asks for the data elsewhere.
    nonisolated private static func dragProvider() -> NSItemProvider {
        let provider = NSItemProvider()
        provider.suggestedName = BrowserBookmark.name
        let flavors = [
            (UTType.url.identifier, BrowserBookmark.address),
            ("public.url-name", BrowserBookmark.name),
            (UTType.utf8PlainText.identifier, BrowserBookmark.address),
        ]
        for (type, value) in flavors {
            provider.registerDataRepresentation(forTypeIdentifier: type, visibility: .all) { completion in
                completion(Data(value.utf8), nil)
                return nil
            }
        }
        return provider
    }
}
#endif
