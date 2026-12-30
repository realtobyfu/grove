import SwiftUI

/// First-launch welcome adapted for mobile — full-screen presentation.
/// One page: what Grove is, then straight into the app. (The coach-mark
/// guide is macOS-only, so mobile ends with a capture prompt instead.)
struct MobileOnboardingView: View {
    @Environment(OnboardingService.self) private var onboarding

    var body: some View {
        VStack(spacing: 0) {
            // Get Started is the only way out of the cover, so at large
            // Dynamic Type the welcome scrolls rather than pushing it off screen.
            ViewThatFits(in: .vertical) {
                welcomeContent
                ScrollView { welcomeContent }
            }
            .frame(maxHeight: .infinity)

            VStack(spacing: Spacing.md) {
                Text("Start on Today: paste a link or type a note.")
                    .font(.groveMeta)
                    .foregroundStyle(Color.textTertiary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, Spacing.xl)

                Button {
                    onboarding.complete()
                } label: {
                    Text("Get Started")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.grove(.primary))
                .padding(.horizontal, Spacing.xl)
            }
            .padding(.bottom, Spacing.xl)
        }
        .frame(maxWidth: 520)
        .padding(.top, Spacing.xl)
        .frame(maxWidth: .infinity)
        .background(Color.bgPrimary)
    }

    // MARK: - Welcome

    private var welcomeContent: some View {
        VStack(spacing: Spacing.xl) {
            Image(systemName: "leaf")
                .font(.system(size: 60, weight: .medium))
                .foregroundStyle(Color.textPrimary)
                .accessibilityHidden(true)

            VStack(spacing: Spacing.md) {
                Text("Welcome to Grove")
                    .font(.groveTitle)
                    .foregroundStyle(Color.textPrimary)
                    .accessibilityAddTraits(.isHeader)

                Text("A thinking space for ideas that grow.")
                    .font(.groveBody)
                    .foregroundStyle(Color.textSecondary)
                    .multilineTextAlignment(.center)
            }

            VStack(alignment: .leading, spacing: Spacing.md) {
                featureRow(icon: "square.and.arrow.down", text: "Capture on Today, or share from any app")
                featureRow(icon: "tray.2", text: "Swipe inbox items left to keep or file, right to drop")
                featureRow(icon: "square.grid.2x2", text: "Group what you keep into boards by project or topic")
                featureRow(icon: "highlighter", text: "Highlight as you read, and reflect in your own words")
                featureRow(icon: "bubble.left.and.bubble.right", text: "Think it through in Chat with Grove")
            }
            .padding(.horizontal, Spacing.xl)
        }
        .padding(.horizontal, Spacing.lg)
    }

    private func featureRow(icon: String, text: String) -> some View {
        HStack(spacing: Spacing.md) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(Color.textTertiary)
                .frame(width: 28)
                .accessibilityHidden(true)
            Text(text)
                .font(.groveBody)
                .foregroundStyle(Color.textSecondary)
        }
    }
}
