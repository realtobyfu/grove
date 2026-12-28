import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers
#if os(iOS) && !SHARE_EXTENSION
import WidgetKit
#endif

/// The app's side of the iOS widget: which piece it shows, and the small file
/// it reads. Changes nothing in the library.
@MainActor
enum ReadingWidget {
    /// Writes the file when what it shows has changed. Does nothing on the
    /// Mac, in the share extension, in a test or demo run, or in a build
    /// without the widget (see `Project.swift`).
    static func refresh(from items: [Item]) {
        #if os(iOS) && !SHARE_EXTENSION
        guard !TestHost.isActive, isInstalled, let file = ReadingSnapshotFile.shared else { return }
        let previous = file.read()
        let current = snapshot(of: items, previous: previous)
        do {
            if let current {
                guard current != previous else { return }
                try file.write(current)
            } else {
                // Also when the old file could not be read.
                guard try file.clear() else { return }
            }
        } catch {
            return
        }
        WidgetCenter.shared.reloadTimelines(ofKind: ReadingSnapshot.widgetKind)
        #endif
    }

    #if os(iOS) && !SHARE_EXTENSION
    /// Whether this build carries the widget. Without it, no title is copied
    /// out of the library.
    private static let isInstalled: Bool = {
        guard let folder = Bundle.main.builtInPlugInsURL else { return false }
        return FileManager.default.fileExists(atPath: folder.appendingPathComponent("GroveWidget.appex").path)
    }()
    #endif

    /// The first piece on the desk, or nil when the desk is empty.
    static func snapshot(of items: [Item], previous: ReadingSnapshot? = nil, now: Date = .now) -> ReadingSnapshot? {
        guard let item = ReadingDesk.lead(in: items, now: now) else { return nil }
        var snapshot = ReadingSnapshot(
            id: item.id,
            title: oneLine(item.title),
            about: ReadingDesk.about(item).map(oneLine),
            minutesLeft: ReadingDesk.minutesLeft(item),
            progress: min(max(item.readingProgress, 0), 1)
        )
        if let cover = item.thumbnail {
            snapshot.pictureSourceSize = cover.count
            if let previous, previous.id == item.id, previous.pictureSourceSize == cover.count {
                snapshot.picture = previous.picture
            } else {
                snapshot.picture = smallPicture(from: cover)
            }
        }
        return snapshot
    }

    nonisolated private static func oneLine(_ text: String) -> String {
        // The text can be a whole article; only its start is looked at.
        text.prefix(400)
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
            .prefix(200)
            .description
    }

    /// At most 480 pixels on its longer side, for a picture about 100 points wide.
    nonisolated static func smallPicture(from data: Data) -> Data? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 480,
        ]
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        else { return nil }

        // JPEG has no transparency and would show it as black.
        let isOpaque = [CGImageAlphaInfo.none, .noneSkipFirst, .noneSkipLast].contains(image.alphaInfo)
        let type = isOpaque ? UTType.jpeg : UTType.png
        let result = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(result, type.identifier as CFString, 1, nil)
        else { return nil }
        let quality: [CFString: Any] = [kCGImageDestinationLossyCompressionQuality: 0.75]
        CGImageDestinationAddImage(destination, image, quality as CFDictionary)
        return CGImageDestinationFinalize(destination) ? result as Data : nil
    }
}
