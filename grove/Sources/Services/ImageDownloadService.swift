import Foundation
import ImageIO
#if os(macOS)
import AppKit
#else
import UIKit
#endif

protocol ImageDownloadServiceProtocol: Sendable {
    func downloadAndCompress(urlString: String) async -> Data?
    func compressImageData(_ data: Data) -> Data?
}

/// Downloads OG images from URLs, resizes to fit 600×315 max, and compresses to JPEG.
final class ImageDownloadService: ImageDownloadServiceProtocol, Sendable {

    static let shared = ImageDownloadService()

    private init() {}

    /// Download an image URL, resize to fit within 600×315 (never upscales), and compress to JPEG 0.7.
    /// Returns nil on any failure, and for anything over the limits below:
    /// the address comes from a page or a feed and is not trusted.
    func downloadAndCompress(urlString: String) async -> Data? {
        guard let address = CaptureLink.webAddress(urlString), let url = URL(string: address) else { return nil }

        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        request.setValue(
            "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15",
            forHTTPHeaderField: "User-Agent"
        )

        do {
            let (bytes, response) = try await Self.session.bytes(for: request)
            guard let httpResponse = response as? HTTPURLResponse,
                  (200...299).contains(httpResponse.statusCode),
                  httpResponse.expectedContentLength <= Int64(Self.maxBytes) else {
                bytes.task.cancel()
                return nil
            }
            var buffer: [UInt8] = []
            buffer.reserveCapacity(256 * 1024)
            for try await byte in bytes {
                buffer.append(byte)
                if buffer.count > Self.maxBytes {
                    bytes.task.cancel()
                    return nil
                }
            }
            let data = Data(buffer)
            guard Self.hasUsableSize(data) else { return nil }
            return compressImageData(data)
        } catch {
            return nil
        }
    }

    private static let maxBytes = 10 * 1024 * 1024

    /// The request's own timeout only counts silence, so a slow server could
    /// hold it open. This one counts the whole download.
    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.default
        configuration.timeoutIntervalForResource = 45
        return URLSession(configuration: configuration)
    }()

    /// Reads the size without decoding the picture. Leaves out the tiny
    /// images that only count readers, and ones that would fill the memory.
    /// A format whose size cannot be read is left to the decoder.
    static func hasUsableSize(_ data: Data) -> Bool {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int else { return true }
        return isUsable(width: width, height: height)
    }

    static func isUsable(width: Int, height: Int) -> Bool {
        guard width >= 32, height >= 32, width <= 20_000, height <= 20_000 else { return false }
        return width * height <= 60_000_000
    }

    /// Compress raw image data (e.g. from LPMetadataProvider) using the same resize/JPEG pipeline.
    func compressImageData(_ data: Data) -> Data? {
        let maxWidth: CGFloat = 600
        let maxHeight: CGFloat = 315

        #if os(macOS)
        guard let image = NSImage(data: data) else { return nil }
        let originalSize = image.size
        guard originalSize.width > 0 && originalSize.height > 0 else { return nil }

        var targetSize = originalSize
        if originalSize.width > maxWidth || originalSize.height > maxHeight {
            let widthRatio = maxWidth / originalSize.width
            let heightRatio = maxHeight / originalSize.height
            let scale = min(widthRatio, heightRatio)
            targetSize = NSSize(
                width: floor(originalSize.width * scale),
                height: floor(originalSize.height * scale)
            )
        }

        let resized = NSImage(size: targetSize)
        resized.lockFocus()
        NSGraphicsContext.current?.imageInterpolation = .high
        image.draw(
            in: NSRect(origin: .zero, size: targetSize),
            from: NSRect(origin: .zero, size: originalSize),
            operation: .copy,
            fraction: 1.0
        )
        resized.unlockFocus()

        guard let tiffData = resized.tiffRepresentation,
              let bitmap = NSBitmapImageRep(data: tiffData),
              let jpegData = bitmap.representation(using: .jpeg, properties: [.compressionFactor: 0.7]) else {
            return nil
        }
        return jpegData
        #else
        guard let image = UIImage(data: data) else { return nil }
        let originalSize = image.size
        guard originalSize.width > 0 && originalSize.height > 0 else { return nil }

        var targetSize = originalSize
        if originalSize.width > maxWidth || originalSize.height > maxHeight {
            let widthRatio = maxWidth / originalSize.width
            let heightRatio = maxHeight / originalSize.height
            let scale = min(widthRatio, heightRatio)
            targetSize = CGSize(
                width: floor(originalSize.width * scale),
                height: floor(originalSize.height * scale)
            )
        }

        let renderer = UIGraphicsImageRenderer(size: targetSize)
        let resizedData = renderer.jpegData(withCompressionQuality: 0.7) { context in
            image.draw(in: CGRect(origin: .zero, size: targetSize))
        }
        return resizedData
        #endif
    }
}
