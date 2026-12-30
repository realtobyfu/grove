import SwiftUI

/// First-launch welcome adapted for mobile — full-screen presentation.
/// One page: what Grove is, then straight into the app. (The coach-mark
/// guide is macOS-only, so mobile ends with a hint where to start.)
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

                Text("Read, mark, and write down what you think.")
                    .font(.groveBody)
                    .foregroundStyle(Color.textSecondary)
                    .multilineTextAlignment(.center)
            }

            VStack(alignment: .leading, spacing: Spacing.md) {
                featureRow(icon: "link", text: "Save links, notes and ideas, or share from any app")
                featureRow(icon: "book", text: "Read them here, and mark what matters")
                featureRow(icon: "checkmark", text: "Finish a piece with one sentence of your own")
                featureRow(icon: "questionmark.circle", text: "Gather what you read under a question or a board")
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
