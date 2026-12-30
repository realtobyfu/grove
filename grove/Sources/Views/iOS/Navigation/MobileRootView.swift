import SwiftUI
import SwiftData

/// Where the person is, kept above the two roots: an iPad window that changes
/// width swaps one root for the other, and each starts empty. The root on
/// screen writes this down, and the next one opens the same place.
@MainActor
@Observable
final class MobileNavigationState {
    var section: iPadRootView.SidebarSelection = .home
    /// The piece open in each tab. The iPad has one at a time.
    var openPieces: [TabRootView.Tab: UUID] = [:]
    var openChatID: UUID?

    /// The piece to open again. The other tabs start at their first page in a
    /// new root, so what they had open is forgotten.
    func takeOpenPiece() -> UUID? {
        let tab = section.tab
        openPieces = openPieces.filter { $0.key == tab }
        return openPieces[tab]
    }
}

extension iPadRootView.SidebarSelection {
    /// The tab that holds this page in compact width.
    var tab: TabRootView.Tab {
        switch self {
        case .home: .home
        case .questions, .library, .board: .library
        case .newsletters: .newsletters
        case .chat: .chat
        }
    }
}

private struct OpenPieceMemory: ViewModifier {
    let id: UUID
    let tab: TabRootView.Tab
    @Environment(MobileNavigationState.self) private var navigation: MobileNavigationState?

    func body(content: Content) -> some View {
        content.onAppear { navigation?.openPieces[tab] = id }
    }
}

private struct PushedPieceMemory: ViewModifier {
    let id: UUID?
    let tab: TabRootView.Tab
    @Environment(MobileNavigationState.self) private var navigation: MobileNavigationState?

    func body(content: Content) -> some View {
        content.onChange(of: id) { _, id in navigation?.openPieces[tab] = id }
    }
}

extension View {
    /// On the page of a piece opened through a stack's path. The root forgets
    /// it when the path gets shorter.
    func remembersOpenPiece(_ id: UUID, in tab: TabRootView.Tab) -> some View {
        modifier(OpenPieceMemory(id: id, tab: tab))
    }

    /// On a page that pushes a piece through a binding.
    func remembersPushedPiece(_ id: UUID?, in tab: TabRootView.Tab) -> some View {
        modifier(PushedPieceMemory(id: id, tab: tab))
    }
}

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
    @State private var navigation = MobileNavigationState()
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
                    #if os(iOS)
                    .environment(\.horizontalSizeClass, .compact)
                    #endif
            } else if horizontalSizeClass == .regular {
                iPadRootView()
            } else {
                TabRootView()
            }
        }
        .environment(navigation)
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
