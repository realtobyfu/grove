import Foundation

/// Helper to create grove:// deep link URLs for drag-and-drop support on iPad.
extension Item {
    /// A link that opens this item in Grove, for keeping in other apps.
    var groveURL: URL { URL(string: "grove://item/\(id.uuidString)")! }

    /// Deep link URL for this item, usable as a drag-and-drop payload.
    var dragURL: URL {
        if let urlString = sourceURL, let url = URL(string: urlString) {
            return url
        }
        return groveURL
    }
}

extension Board {
    /// A link that opens this board or question in Grove, for keeping in other apps.
    var groveURL: URL { URL(string: "grove://board/\(id.uuidString)")! }
}
