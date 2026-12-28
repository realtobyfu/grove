import Foundation
import SwiftData

/// Pictures of pieces that came from followed feeds. A new piece only records
/// its picture's address. The picture itself is stored once the piece is kept,
/// put on the desk or on a board, or shown on a page of pictures, because
/// every stored picture also syncs. A picture that fails is left out without
/// a word.
@MainActor
enum FeedPictures {
    struct Request: Sendable, Equatable {
        let itemID: UUID
        let address: String
    }

    /// Pictures loaded at the same time.
    private static let batchSize = 3

    /// Addresses that gave no picture. Not asked again until the app restarts.
    private static var failed: Set<String> = []

    /// The last load. Each one waits for the one before it, so the limit
    /// above holds however many pages ask.
    private static var current: Task<Void, Never>?

    /// The picture's address when it leads to a web page's file: http or https
    /// with a host. Addresses written relative to the piece are completed.
    nonisolated static func address(_ raw: String?, of articleURL: String) -> String? {
        guard let raw = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else { return nil }
        let complete = URL(string: raw, relativeTo: URL(string: articleURL))?.absoluteString
        return CaptureLink.webAddress(complete)
    }

    /// Call after a user action has kept these pieces, or when they are shown
    /// with pictures. Returns at once; pieces that have a picture, or no
    /// address for one, are passed over.
    static func want(_ items: [Item], in context: ModelContext) {
        want(requests(for: items), in: context)
    }

    static func want(_ requests: [Request], in context: ModelContext) {
        guard !requests.isEmpty, !TestHost.isActive else { return }
        let previous = current
        current = Task {
            await previous?.value
            await load(requests, in: context)
        }
    }

    static func requests(for items: [Item]) -> [Request] {
        items.compactMap { item in
            guard item.thumbnail == nil, let address = item.thumbnailURL, !address.isEmpty else { return nil }
            return Request(itemID: item.id, address: address)
        }
    }

    static func load(
        _ requests: [Request],
        in context: ModelContext,
        downloader: any ImageDownloadServiceProtocol = ImageDownloadService.shared
    ) async {
        // An earlier load may have filled some of these, and a piece may be
        // gone. Pieces that share an address share one download.
        var waiting: [String] = []
        var piecesByAddress: [String: [UUID]] = [:]
        for request in requests where !failed.contains(request.address) {
            guard let item = piece(request.itemID, in: context), item.thumbnail == nil else { continue }
            if piecesByAddress[request.address] == nil { waiting.append(request.address) }
            piecesByAddress[request.address, default: []].append(request.itemID)
        }

        while !waiting.isEmpty {
            let batch = Array(waiting.prefix(batchSize))
            waiting.removeFirst(batch.count)

            let pictures = await withTaskGroup(of: (String, Data?).self, returning: [String: Data].self) { group in
                for address in batch {
                    group.addTask { (address, await downloader.downloadAndCompress(urlString: address)) }
                }
                var loaded: [String: Data] = [:]
                for await (address, data) in group {
                    if let data { loaded[address] = data }
                }
                return loaded
            }

            for address in batch {
                guard let picture = pictures[address] else {
                    failed.insert(address)
                    continue
                }
                // Looked up again: the piece may have been deleted, or given a
                // picture from its page, while this one loaded.
                for id in piecesByAddress[address] ?? [] {
                    guard let item = piece(id, in: context), item.thumbnail == nil else { continue }
                    item.thumbnail = picture
                }
            }
            if !pictures.isEmpty { try? context.save() }
        }
    }

    private static func piece(_ id: UUID, in context: ModelContext) -> Item? {
        let descriptor = FetchDescriptor<Item>(predicate: #Predicate { $0.id == id })
        return try? context.fetch(descriptor).first
    }
}
