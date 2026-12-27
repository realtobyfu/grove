import Foundation

/// Finds a saved highlight again in a PDF page. A page's text breaks lines and
/// words wherever the layout did, so both sides are compared without white
/// space and hyphens.
enum PDFTextMatch {
    /// A page's text reduced for comparison, with the way back to its original
    /// UTF-16 offsets, which is what PDFKit selects by.
    struct Page: Sendable {
        fileprivate let units: [UInt16]
        fileprivate let offsets: [Int]

        init(_ text: String) {
            var units: [UInt16] = []
            var offsets: [Int] = []
            for (offset, unit) in text.utf16.enumerated() where !PDFTextMatch.isIgnored(unit) {
                units.append(unit)
                offsets.append(offset)
            }
            self.units = units
            self.offsets = offsets
        }
    }

    static func range(of quote: String, in page: Page) -> NSRange? {
        let needle = Array(quote.utf16.filter { !isIgnored($0) })
        guard !needle.isEmpty, needle.count <= page.units.count else { return nil }
        for start in 0...(page.units.count - needle.count)
        where page.units[start] == needle[0] {
            if page.units[start..<(start + needle.count)].elementsEqual(needle) {
                let first = page.offsets[start]
                let last = page.offsets[start + needle.count - 1]
                return NSRange(location: first, length: last - first + 1)
            }
        }
        return nil
    }

    /// A selection as one line of prose: a word split over two lines is put
    /// back together, and other line breaks become spaces.
    static func cleaned(_ selection: String) -> String {
        selection
            .replacingOccurrences(
                of: "(\\p{Ll})[-\u{2010}\u{00AD}]\\s*\\n\\s*(\\p{Ll})",
                with: "$1$2",
                options: .regularExpression
            )
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
    }

    fileprivate static func isIgnored(_ unit: UInt16) -> Bool {
        switch unit {
        case 0x09...0x0D, 0x20, 0x2D, 0xA0, 0xAD, 0x2010, 0x2011, 0x2028, 0x2029: true
        default: false
        }
    }
}
