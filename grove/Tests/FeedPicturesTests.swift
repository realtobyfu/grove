import Foundation
import SwiftData
import Testing
@testable import grove

/// Counts how many downloads run at once.
private actor DownloadLog {
    private var running = 0
    private(set) var mostAtOnce = 0
    private(set) var addresses: [String] = []

    func begin(_ address: String) {
        running += 1
        mostAtOnce = max(mostAtOnce, running)
        addresses.append(address)
    }

    func end() { running -= 1 }
}

private struct CountingDownloader: ImageDownloadServiceProtocol {
    let log: DownloadLog

    func downloadAndCompress(urlString: String) async -> Data? {
        await log.begin(urlString)
        try? await Task.sleep(for: .milliseconds(5))
        await log.end()
        return urlString.contains("missing") ? nil : Data(urlString.utf8)
    }

    func compressImageData(_ data: Data) -> Data? { data }
}

@MainActor
struct FeedPicturesTests {
    private func makeContext() throws -> ModelContext {
        let configuration = ModelConfiguration(
            "FeedPicturesTests",
            schema: SharedModelContainer.schema,
            isStoredInMemoryOnly: true,
            cloudKitDatabase: .none
        )
        return ModelContext(try ModelContainer(for: SharedModelContainer.schema, configurations: [configuration]))
    }

    private func insert(_ count: Int, in context: ModelContext) -> [Item] {
        (0..<count).map { index in
            let item = Item(title: "Piece \(index)", type: .article)
            context.insert(item)
            return item
        }
    }

    @Test func onlyWebAddressesAreKept() {
        let article = "https://a.example/posts/one"
        #expect(FeedPictures.address("https://b.example/p.jpg", of: article) == "https://b.example/p.jpg")
        #expect(FeedPictures.address("/p.jpg", of: article) == "https://a.example/p.jpg")
        #expect(FeedPictures.address("//b.example/p.jpg", of: article) == "https://b.example/p.jpg")
        #expect(FeedPictures.address("file:///etc/hosts", of: article) == nil)
        #expect(FeedPictures.address("data:image/png;base64,AAAA", of: article) == nil)
        #expect(FeedPictures.address(" ", of: article) == nil)
        #expect(FeedPictures.address(nil, of: article) == nil)
    }

    @Test func onlyPiecesWithAnAddressAndNoPictureAreAskedFor() throws {
        let context = try makeContext()
        let items = insert(3, in: context)
        items[0].thumbnailURL = "https://a.example/0.jpg"
        items[1].thumbnailURL = "https://a.example/1.jpg"
        items[1].thumbnail = Data("own".utf8)
        #expect(FeedPictures.requests(for: items) == [
            FeedPictures.Request(itemID: items[0].id, address: "https://a.example/0.jpg"),
        ])
    }

    @Test func picturesAreStoredAFewAtATimeAndFailuresAreSilent() async throws {
        let context = try makeContext()
        let items = insert(8, in: context)
        items[0].thumbnail = Data("own".utf8)
        let run = UUID().uuidString
        let requests = items.enumerated().map { index, item in
            FeedPictures.Request(itemID: item.id, address: index == 1 ? "missing-\(run)" : "picture\(index)-\(run)")
        } + [FeedPictures.Request(itemID: UUID(), address: "deleted-\(run)")]
        let log = DownloadLog()

        await FeedPictures.load(requests, in: context, downloader: CountingDownloader(log: log))

        #expect(items[0].thumbnail == Data("own".utf8))
        #expect(items[1].thumbnail == nil)
        #expect(items[7].thumbnail == Data("picture7-\(run)".utf8))
        #expect(await log.mostAtOnce <= 3)
        // Not for the piece that has a picture, nor for the one that is gone.
        #expect(await log.addresses.count == 7)
    }

    @Test func anAddressIsAskedOnceWhetherItWorksOrFails() async throws {
        let context = try makeContext()
        let items = insert(4, in: context)
        let run = UUID().uuidString
        let requests = items.enumerated().map { index, item in
            FeedPictures.Request(itemID: item.id, address: index < 2 ? "shared-\(run)" : "missing-\(run)")
        }
        let log = DownloadLog()
        let downloader = CountingDownloader(log: log)

        await FeedPictures.load(requests, in: context, downloader: downloader)
        await FeedPictures.load(requests, in: context, downloader: downloader)

        #expect(items[0].thumbnail != nil)
        #expect(items[1].thumbnail == items[0].thumbnail)
        #expect(items[2].thumbnail == nil)
        #expect(await log.addresses.count == 2)
    }

    @Test func aSoundFileIsNotAPicture() {
        func picture(_ element: String) -> String? {
            let feed = "<rss><channel><item><title>T</title><link>https://a.example/1</link>\(element)</item></channel></rss>"
            return FeedParserService.parse(data: Data(feed.utf8)).first?.imageURL
        }
        #expect(picture(#"<enclosure url="https://a.example/a.mp3" type="audio/mpeg" length="1"/>"#) == nil)
        #expect(picture(#"<media:content url="https://a.example/a.mp4" medium="video"/>"#) == nil)
        #expect(picture(#"<enclosure url="https://a.example/a.mp3"/>"#) == nil)
        #expect(picture(#"<enclosure url="https://a.example/a.jpg" type="image/jpeg" length="0"/>"#) == "https://a.example/a.jpg")
        #expect(picture(#"<media:content url="https://a.example/a"/>"#) == "https://a.example/a")
    }

    @Test func tinyAndHugeImagesAreLeftOut() {
        #expect(!ImageDownloadService.isUsable(width: 1, height: 1))
        #expect(!ImageDownloadService.isUsable(width: 19_000, height: 19_000))
        #expect(ImageDownloadService.isUsable(width: 1200, height: 630))
        // Not readable as an image here: the decoder decides.
        #expect(ImageDownloadService.hasUsableSize(Data("text".utf8)))
    }
}
