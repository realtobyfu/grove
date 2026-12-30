import SwiftUI

/// One settings entry point shared by the mobile navigation roots.
private struct MobileSettingsToolbar: ViewModifier {
    @Environment(OnboardingService.self) private var onboarding
    @State private var showSettings = false
    @State private var replaysOnboarding = false

    func body(content: Content) -> some View {
        content
            .toolbar {
                #if os(iOS)
                ToolbarItem(placement: .topBarLeading) { settingsButton }
                #else
                ToolbarItem(placement: .navigation) { settingsButton }
                #endif
            }
            .sheet(isPresented: $showSettings, onDismiss: {
                guard replaysOnboarding else { return }
                replaysOnboarding = false
                onboarding.presentReplay()
            }) {
                NavigationStack {
                    MobileSettingsView {
                        replaysOnboarding = true
                        showSettings = false
                    }
                        .toolbar {
                            ToolbarItem(placement: .confirmationAction) {
                                Button("Done") { showSettings = false }
                            }
                        }
                }
            }
    }

    private var settingsButton: some View {
        Button { showSettings = true } label: {
            Image(systemName: "gearshape")
                .frame(minWidth: LayoutDimensions.minTouchTarget, minHeight: LayoutDimensions.minTouchTarget)
        }
        .accessibilityLabel("Settings")
        .keyboardShortcut(",", modifiers: .command)
    }
}

extension View {
    func mobileSettingsToolbar() -> some View {
        modifier(MobileSettingsToolbar())
    }
}
