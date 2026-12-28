import Foundation
import SwiftData

/// Gets the pictures of pieces that just arrived from followed feeds and
/// stores them as saved links store theirs. A picture that fails is left out
/// without a word. Its address stays on the piece, and the Mac reader tries it
/// again when the piece is opened.
@MainActor
enum FeedPictures {
    struct Request: Sendable, Equatable {
        let itemID: UUID
        let address: String
    }

    /// Pictures loaded at the same time.
    private static let batchSize = 3
    /// Pictures loaded after one refresh. The rest keep only the address.
    static let limit = 60

    /// The picture's address when it leads to a web page's file: http or https
    /// with a host. Addresses written relative to the piece are completed.
    nonisolated static func address(_ raw: String?, of articleURL: String) -> String? {
        guard let raw = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else { return nil }
        let complete = URL(string: raw, relativeTo: URL(string: articleURL))?.absoluteString
        return CaptureLink.webAddress(complete)
    }

    static func load(
        _ requests: [Request],
        in context: ModelContext,
        downloader: any ImageDownloadServiceProtocol = ImageDownloadService.shared
    ) async {
        var waiting = Array(requests.prefix(limit))
        while !waiting.isEmpty {
            let batch = Array(waiting.prefix(batchSize))
            waiting.removeFirst(batch.count)

            let pictures = await withTaskGroup(of: (UUID, Data?).self, returning: [UUID: Data].self) { group in
                for request in batch {
                    group.addTask {
                        (request.itemID, await downloader.downloadAndCompress(urlString: request.address))
                    }
                }
                var loaded: [UUID: Data] = [:]
                for await (id, data) in group {
                    if let data { loaded[id] = data }
                }
                return loaded
            }

            // The piece may have been deleted, or kept and given a picture
            // from its page, while this one loaded.
            for (id, picture) in pictures {
                let descriptor = FetchDescriptor<Item>(predicate: #Predicate { $0.id == id })
                guard let item = try? context.fetch(descriptor).first, item.thumbnail == nil else { continue }
                item.thumbnail = picture
            }
            if !pictures.isEmpty { try? context.save() }
        }
    }
}
