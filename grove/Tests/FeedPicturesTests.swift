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

    @Test func picturesAreStoredAFewAtATimeAndFailuresAreSilent() async throws {
        let context = try makeContext()
        let items = insert(8, in: context)
        items[0].thumbnail = Data("own".utf8)
        let requests = items.enumerated().map { index, item in
            FeedPictures.Request(itemID: item.id, address: index == 1 ? "missing" : "picture\(index)")
        } + [FeedPictures.Request(itemID: UUID(), address: "deleted")]
        let log = DownloadLog()

        await FeedPictures.load(requests, in: context, downloader: CountingDownloader(log: log))

        #expect(items[0].thumbnail == Data("own".utf8))
        #expect(items[1].thumbnail == nil)
        #expect(items[7].thumbnail == Data("picture7".utf8))
        #expect(await log.mostAtOnce <= 3)
        #expect(await log.addresses.count == 9)
    }

    @Test func oneRefreshLoadsALimitedNumber() async throws {
        let context = try makeContext()
        let requests = (0..<(FeedPictures.limit + 5)).map { _ in FeedPictures.Request(itemID: UUID(), address: "p") }
        let log = DownloadLog()
        await FeedPictures.load(requests, in: context, downloader: CountingDownloader(log: log))
        #expect(await log.addresses.count == FeedPictures.limit)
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
