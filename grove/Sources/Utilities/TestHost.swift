import Foundation
import SwiftData

/// The app doubles as the unit tests' host. While it is one, it must not open
/// the person's real library, sync, migrate, index or reach the network: the
/// tests bring their own in-memory stores, and the host only has to launch.
///
/// Debug builds only. A Release build is never a test host.
enum TestHost {
    static var isActive: Bool {
        #if DEBUG
        isDemo
            || ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
            || NSClassFromString("XCTestCase") != nil
        #else
        false
        #endif
    }

    /// Launched with `-GroveDemoLibrary`: the app runs on an in-memory sample
    /// library, for trying a build or taking screenshots. The real library is
    /// not opened, synced or indexed. App settings are still the shared ones.
    static var isDemo: Bool {
        #if DEBUG
        ProcessInfo.processInfo.arguments.contains("-GroveDemoLibrary")
        #else
        false
        #endif
    }

    /// Where caches go. A test or demo run gets a temporary folder, so it
    /// cannot overwrite or prune what belongs to the real library.
    static let supportDirectory: URL = {
        let temporary = FileManager.default.temporaryDirectory
        if isActive {
            return temporary.appendingPathComponent("GroveTestHost-\(UUID().uuidString)", isDirectory: true)
        }
        return FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first ?? temporary
    }()

    /// An in-memory library with no CloudKit, for the host to hold. Empty,
    /// unless the app was launched as a demo.
    @MainActor static func makeContainer() throws -> ModelContainer {
        let configuration = ModelConfiguration(
            schema: SharedModelContainer.schema,
            isStoredInMemoryOnly: true,
            cloudKitDatabase: .none
        )
        let container = try ModelContainer(for: SharedModelContainer.schema, configurations: [configuration])
        #if DEBUG
        if isDemo { DemoLibrary.fill(container.mainContext) }
        #endif
        return container
    }
}
