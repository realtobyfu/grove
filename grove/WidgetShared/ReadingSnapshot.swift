import Foundation

/// The one piece the widget shows. The app writes it and the widget reads it,
/// so the widget never opens the library. This folder is compiled into the
/// widget too: Foundation only, and no other type of the app.
struct ReadingSnapshot: Codable, Equatable, Sendable {
    var id: UUID
    var title: String
    /// One line on what it is about.
    var about: String?
    var minutesLeft: Int?
    /// From 0 to 1.
    var progress: Double = 0
    /// A small copy of the cover, JPEG or PNG.
    var picture: Data?
    /// Size in bytes of the cover the copy was made from. While it is the
    /// same, the copy is kept instead of being made again.
    var pictureSourceSize: Int?

    static let widgetKind = "GroveReadingWidget"

    /// "8 min left", or "8 min" for a piece not started. Nil without an estimate.
    var time: String? {
        minutesLeft.map { progress > 0 ? "\($0) min left" : "\($0) min" }
    }

    var url: URL? { URL(string: "grove://item/\(id.uuidString)") }
}

extension ReadingSnapshot {
    /// The app and the widget may be of different versions for a while. Only
    /// the piece and its title are needed; anything else that is missing or
    /// unreadable is left out.
    init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(UUID.self, forKey: .id)
        title = try values.decode(String.self, forKey: .title)
        about = try? values.decode(String.self, forKey: .about)
        minutesLeft = try? values.decode(Int.self, forKey: .minutesLeft)
        let stored = (try? values.decode(Double.self, forKey: .progress)) ?? 0
        progress = min(max(stored, 0), 1)
        picture = try? values.decode(Data.self, forKey: .picture)
        pictureSourceSize = try? values.decode(Int.self, forKey: .pictureSourceSize)
    }
}

/// Where the snapshot is kept: one small file in the App Group container, on
/// iOS only. One file, so that a title never stands beside another piece's
/// picture.
struct ReadingSnapshotFile: Sendable {
    let url: URL

    #if os(iOS)
    /// Nil when the App Group container is unavailable.
    static var shared: ReadingSnapshotFile? {
        FileManager.default
            .containerURL(forSecurityApplicationGroupIdentifier: "group.dev.tuist.grove")
            .map { ReadingSnapshotFile(url: $0.appendingPathComponent("reading-widget.json")) }
    }
    #endif

    /// Nil when there is no file, or none that can be read.
    func read() -> ReadingSnapshot? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(ReadingSnapshot.self, from: data)
    }

    func write(_ snapshot: ReadingSnapshot) throws {
        let data = try JSONEncoder().encode(snapshot)
        #if os(iOS)
        // A Lock Screen widget is drawn while the phone is locked, so the
        // file must be readable then. Before the first unlock after a restart
        // it stays closed.
        try data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        #else
        try data.write(to: url, options: .atomic)
        #endif
    }

    /// False when there was nothing to clear.
    @discardableResult
    func clear() throws -> Bool {
        guard FileManager.default.fileExists(atPath: url.path) else { return false }
        try FileManager.default.removeItem(at: url)
        return true
    }
}
