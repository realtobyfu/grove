import SwiftUI
import SwiftData

/// Top-level iOS entry point.
/// iPad (regular width): 3-column NavigationSplitView via iPadRootView.
/// iPhone, and iPad in compact width: Tab-based navigation via TabRootView.
struct MobileRootView: View {
    /// The large iPhones report regular width in landscape. They keep the tabs:
    /// changing root on rotation would close whatever is open.
    @MainActor
    private enum Device {
        #if os(iOS)
        static let isPhone = UIDevice.current.userInterfaceIdiom == .phone
        #else
        static let isPhone = false
        #endif
    }

    @Environment(\.modelContext) private var modelContext
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.scenePhase) private var scenePhase
    @Environment(OnboardingService.self) private var onboarding
    @State private var showOnboarding = false
    @State private var readLaterScheduler: ReadLaterRestoreScheduler?

    init() {
        #if os(iOS) && !SHARE_EXTENSION
        // Before the first bar is built, so titles and the badge never flash
        // in system type or red.
        MobileChromeAppearance.apply()
        #endif
    }

    var body: some View {
        Group {
            if Device.isPhone {
                TabRootView()
                    .environment(\.horizontalSizeClass, .compact)
            } else if horizontalSizeClass == .regular {
                iPadRootView()
            } else {
                TabRootView()
            }
        }
        #if os(iOS)
        .fullScreenCover(isPresented: $showOnboarding) {
            MobileOnboardingView()
        }
        #endif
        // A piece shared from Safari while Grove waits in the background is
        // filled in on coming back, not at the next launch.
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active, !TestHost.isActive else { return }
            ExtensionItemProcessor.processIfNeeded(context: modelContext)
        }
        .onChange(of: onboarding.isPresented) { _, isPresented in
            showOnboarding = isPresented
        }
        .onAppear {
            evaluateOnboarding()
            showOnboarding = onboarding.isPresented
            if readLaterScheduler == nil {
                let scheduler = ReadLaterRestoreScheduler(modelContext: modelContext)
                scheduler.start()
                readLaterScheduler = scheduler
            }
        }
    }

    /// One-shot count rather than `@Query`: the service only evaluates once per
    /// launch, so the root view needn't re-render on every library change. A
    /// failed fetch leaves the welcome hidden instead of showing it over content.
    private func evaluateOnboarding() {
        guard let itemCount = try? modelContext.fetchCount(FetchDescriptor<Item>()),
              let boardCount = try? modelContext.fetchCount(FetchDescriptor<Board>()) else { return }
        onboarding.evaluateAutoPresentation(itemCount: itemCount, boardCount: boardCount)
    }
}
