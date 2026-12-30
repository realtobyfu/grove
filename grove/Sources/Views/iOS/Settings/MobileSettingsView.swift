import SwiftData
import SwiftUI

/// iOS Settings screen — List-based with sections for AI, Sync, Appearance,
/// and About. Wired into the "More" tab.
struct MobileSettingsView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.openURL) private var openURL
    @Environment(OnboardingService.self) private var onboarding
    @Environment(\.dismiss) private var dismiss
    @State private var syncEnabled = SyncSettings.syncEnabled
    @State private var monochromeCoverImages = AppearanceSettings.monochromeCoverImages
    /// The welcome covers the whole app, so it waits until this sheet is gone.
    @State private var replaysOnboarding = false

    var body: some View {
        List {
            // Grouped rows read as cards on the paper page.
            Group {
                aiSection
                newslettersSection
                syncSection
                appearanceSection
                aboutSection
            }
            .listRowBackground(Color.bgCard)
        }
        .scrollContentBackground(.hidden)
        .background(Color.bgPrimary)
        .navigationTitle("Settings")
        .onAppear {
            syncEnabled = SyncSettings.syncEnabled
        }
        .onDisappear {
            guard replaysOnboarding else { return }
            replaysOnboarding = false
            onboarding.presentReplay()
        }
    }

    // MARK: - Newsletters

    private var newslettersSection: some View {
        Section("Following") {
            NavigationLink {
                SubscriptionsSettingsView()
            } label: {
                Label("Subscriptions", systemImage: "newspaper")
            }
        }
    }

    // MARK: - AI Provider

    private var aiSection: some View {
        Section("Intelligence") {
            NavigationLink {
                MobileAISettingsView()
            } label: {
                Label("AI Settings", systemImage: "brain")
            }
        }
    }

    // MARK: - Sync

    private var syncSection: some View {
        Section("Sync") {
            NavigationLink {
                SyncSettingsView()
                    .navigationTitle("Sync")
            } label: {
                HStack {
                    Label("iCloud Sync", systemImage: "icloud")
                    Spacer()
                    Text(syncStatusLabel)
                        .font(.groveMeta)
                        .foregroundStyle(Color.textTertiary)
                }
            }
        }
    }

    private var syncStatusLabel: String {
        syncEnabled ? "On" : "Off"
    }

    // MARK: - Appearance

    private var appearanceSection: some View {
        Section("Appearance") {
            Toggle(isOn: $monochromeCoverImages) {
                Label("Monochrome Images", systemImage: "circle.lefthalf.filled")
            }
            .onChange(of: monochromeCoverImages) { _, newValue in
                AppearanceSettings.monochromeCoverImages = newValue
            }

            Button {
                replaysOnboarding = true
                dismiss()
            } label: {
                Label("Replay Onboarding", systemImage: "arrow.counterclockwise")
            }
        }
    }

    // MARK: - About

    private var aboutSection: some View {
        Section("About") {
            HStack {
                Text("Version")
                Spacer()
                Text(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0")
                    .font(.groveMeta)
                    .foregroundStyle(Color.textTertiary)
            }

            Button {
                if let url = URL(string: "mailto:3tobiasfu@gmail.com?subject=Grove%20Feedback") {
                    #if os(iOS)
                    openURL(url)
                    #endif
                }
            } label: {
                Label("Send Feedback", systemImage: "envelope")
            }

            Button {
                if let url = AppConstants.URLs.privacyPolicy {
                    #if os(iOS)
                    openURL(url)
                    #endif
                }
            } label: {
                Label("Privacy Policy", systemImage: "lock.shield")
            }

            Button {
                if let url = AppConstants.URLs.support {
                    #if os(iOS)
                    openURL(url)
                    #endif
                }
            } label: {
                Label("Support", systemImage: "questionmark.circle")
            }
        }
    }
}
