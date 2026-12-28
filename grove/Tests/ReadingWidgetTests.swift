import CoreGraphics
import Foundation
import ImageIO
import SwiftData
import Testing
@testable import grove

@MainActor
struct ReadingWidgetTests {
    private func makeContext() throws -> ModelContext {
        let configuration = ModelConfiguration(
            "ReadingWidgetTests",
            schema: SharedModelContainer.schema,
            isStoredInMemoryOnly: true,
            cloudKitDatabase: .none
        )
        return ModelContext(try ModelContainer(for: SharedModelContainer.schema, configurations: [configuration]))
    }

    private func makeItem(_ title: String, progress: Double = 0, in context: ModelContext) -> Item {
        let item = Item(title: title, type: .article)
        item.status = .active
        item.readingProgress = progress
        context.insert(item)
        return item
    }

    // MARK: - Which piece

    @Test func aPlacedPieceComesBeforeAPartReadOne() throws {
        let context = try makeContext()
        let partRead = makeItem("Part-read", progress: 0.4, in: context)
        let placed = makeItem("Placed", in: context)
        #expect(ReadingWidget.snapshot(of: [partRead, placed])?.id == partRead.id)

        ReadingDesk.place(placed, in: context)
        #expect(ReadingWidget.snapshot(of: [partRead, placed])?.id == placed.id)
    }

    @Test func anEmptyDeskHasNoSnapshot() throws {
        let context = try makeContext()
        let unread = makeItem("Unread", in: context)
        let finished = makeItem("Finished", progress: 0.5, in: context)
        ReadingDesk.finish(finished, sentence: "", in: context)
        #expect(ReadingWidget.snapshot(of: []) == nil)
        #expect(ReadingWidget.snapshot(of: [unread, finished]) == nil)
    }

    @Test func itSaysWhatThePieceIsAboutAndTheTimeLeft() throws {
        let context = try makeContext()
        let item = makeItem("A title", progress: 0.5, in: context)
        item.readTimeMinutes = 16
        item.content = "How it starts,\n\n  over  two lines."
        let metadata = item.metadata

        let started = try #require(ReadingWidget.snapshot(of: [item]))
        #expect(started.title == "A title")
        #expect(started.about == "How it starts, over two lines.")
        #expect(started.time == "8 min left")
        #expect(started.picture == nil)
        #expect(started.url == item.groveURL)
        #expect(item.metadata == metadata)

        item.summary = "One line."
        #expect(ReadingWidget.snapshot(of: [item])?.about == "One line.")
    }

    // MARK: - The picture

    @Test func theCoverIsMadeSmallOnceAndKept() throws {
        let context = try makeContext()
        let item = makeItem("With a cover", progress: 0.5, in: context)
        let cover = try makeCover(width: 1500, height: 1000)
        item.thumbnail = cover

        var first = try #require(ReadingWidget.snapshot(of: [item]))
        let small = try #require(first.picture)
        let source = try #require(CGImageSourceCreateWithData(small as CFData, nil))
        let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
        #expect(image.width == 480)
        #expect(image.height == 320)

        // Same cover: the earlier copy is used as it is.
        first.picture = Data([1, 2, 3])
        #expect(ReadingWidget.snapshot(of: [item], previous: first)?.picture == Data([1, 2, 3]))

        // Another piece: made again.
        first.id = UUID()
        #expect(ReadingWidget.snapshot(of: [item], previous: first)?.picture != Data([1, 2, 3]))

        item.thumbnail = nil
        #expect(ReadingWidget.snapshot(of: [item], previous: first)?.picture == nil)
    }

    private func makeCover(width: Int, height: Int) throws -> Data {
        let context = try #require(CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ))
        context.setFillColor(red: 0.8, green: 0.4, blue: 0.2, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let image = try #require(context.makeImage())
        let data = NSMutableData()
        let destination = try #require(CGImageDestinationCreateWithData(data, "public.png" as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, nil)
        #expect(CGImageDestinationFinalize(destination))
        return data as Data
    }
}

/// The file itself: Foundation only, so these also run without the app.
struct ReadingSnapshotTests {
    private let full = ReadingSnapshot(
        id: UUID(), title: "A title", about: "One line.", minutesLeft: 8, progress: 0.4,
        picture: Data([1, 2, 3]), pictureSourceSize: 900
    )

    private func decode(_ json: String) throws -> ReadingSnapshot {
        try JSONDecoder().decode(ReadingSnapshot.self, from: Data(json.utf8))
    }

    @Test func itComesBackAsWritten() throws {
        let data = try JSONEncoder().encode(full)
        #expect(try JSONDecoder().decode(ReadingSnapshot.self, from: data) == full)
    }

    @Test func anOlderOrNewerFileStillShowsThePiece() throws {
        let id = UUID()
        let bare = try decode(#"{"id":"\#(id.uuidString)","title":"A title"}"#)
        #expect(bare == ReadingSnapshot(id: id, title: "A title"))
        #expect(bare.time == nil)

        let odd = try decode(
            #"{"id":"\#(id.uuidString)","title":"A title","minutesLeft":"8","progress":7,"about":null,"later":true}"#
        )
        #expect(odd.minutesLeft == nil)
        #expect(odd.about == nil)
        #expect(odd.progress == 1)
    }

    @Test func withoutAPieceThereIsNothingToShow() {
        #expect(throws: (any Error).self) { try decode(#"{"title":"A title"}"#) }
        #expect(throws: (any Error).self) { try decode(#"{"id":"not an id","title":"A title"}"#) }
    }

    @Test func timeSaysLeftOnlyOnceStarted() {
        var snapshot = full
        #expect(snapshot.time == "8 min left")
        snapshot.progress = 0
        #expect(snapshot.time == "8 min")
        snapshot.minutesLeft = nil
        #expect(snapshot.time == nil)
        #expect(snapshot.url?.absoluteString == "grove://item/\(snapshot.id.uuidString)")
    }

    @Test func theFileIsWrittenReplacedAndCleared() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = ReadingSnapshotFile(url: folder.appendingPathComponent("reading-widget.json"))

        #expect(file.read() == nil)
        #expect(try file.clear() == false)
        try file.write(full)
        #expect(file.read() == full)
        let other = ReadingSnapshot(id: UUID(), title: "Another")
        try file.write(other)
        #expect(file.read() == other)
        #expect(try file.clear())
        #expect(file.read() == nil)

        try Data("not json".utf8).write(to: file.url)
        #expect(file.read() == nil)
    }
}
