import Foundation

/// Finds typed words in a PDF page. Page text breaks lines, splits words and
/// joins letters ("ﬁ") as the layout did, so both sides are first brought to
/// plain lowercase text with single spaces.
enum PDFFind {
    /// What the reader is looking for. `step` goes up for the next match and
    /// down for the one before.
    struct Request: Equatable, Sendable {
        var query = ""
        var step = 0
    }

    struct Page: Sendable {
        fileprivate var units: [UInt16] = []
        /// Where each unit came from, in the page's UTF-16 offsets, which is
        /// what PDFKit selects by.
        fileprivate var starts: [Int] = []
        fileprivate var ends: [Int] = []
        /// Units that follow a hyphen left out at the end of a line. The word
        /// may be spelled with it ("well-known") or without ("attention").
        fileprivate var joins: Set<Int> = []

        init(_ text: String) {
            let scalars = Array(text.unicodeScalars)
            var offset = 0
            var index = 0
            while index < scalars.count {
                let scalar = scalars[index]
                let start = offset
                offset += scalar.utf16.count
                index += 1

                if scalar.value == 0xAD { continue }
                if PDFFind.isHyphen(scalar), let next = PDFFind.startOfNextLine(in: scalars, from: index) {
                    while index < next {
                        offset += scalars[index].utf16.count
                        index += 1
                    }
                    joins.insert(units.count)
                    continue
                }
                if scalar.properties.isWhitespace {
                    if units.last != 0x20 { append([0x20], from: start, to: offset) }
                    continue
                }
                append(PDFFind.plain(scalar), from: start, to: offset)
            }
        }

        private mutating func append(_ new: [UInt16], from start: Int, to end: Int) {
            for unit in new {
                units.append(unit)
                starts.append(start)
                ends.append(end)
            }
        }
    }

    static func ranges(of query: String, in page: Page) -> [NSRange] {
        let needle = Page(query.trimmingCharacters(in: .whitespacesAndNewlines)).units
        guard !needle.isEmpty else { return [] }
        var found: [NSRange] = []
        var start = 0
        while start < page.units.count {
            if let end = end(of: needle, at: start, in: page) {
                let location = page.starts[start]
                found.append(NSRange(location: location, length: page.ends[end - 1] - location))
                start = end
            } else {
                start += 1
            }
        }
        return found
    }

    /// Where a match that starts at `start` ends, or nil when there is none.
    private static func end(of needle: [UInt16], at start: Int, in page: Page) -> Int? {
        var index = start
        for unit in needle {
            if index < page.units.count, page.units[index] == unit {
                index += 1
            } else if unit != 0x2D || index == start || !page.joins.contains(index) {
                return nil
            }
        }
        return index
    }

    /// The match to show after `step` moves, going round at both ends.
    static func index(_ current: Int, movedBy step: Int, of count: Int) -> Int {
        guard count > 0 else { return 0 }
        return ((current + step) % count + count) % count
    }

    private static func isHyphen(_ scalar: Unicode.Scalar) -> Bool {
        scalar.value == 0x2D || scalar.value == 0x2010
    }

    /// Set when a hyphen ends its line and a lowercase letter goes on below.
    private static func startOfNextLine(in scalars: [Unicode.Scalar], from index: Int) -> Int? {
        var next = index
        var crossesLine = false
        while next < scalars.count, scalars[next].properties.isWhitespace {
            if scalars[next].value == 0x0A || scalars[next].value == 0x0D { crossesLine = true }
            next += 1
        }
        guard crossesLine, next < scalars.count, scalars[next].properties.isLowercase else { return nil }
        return next
    }

    private static func plain(_ scalar: Unicode.Scalar) -> [UInt16] {
        if scalar.isASCII {
            let value = UInt16(scalar.value)
            return [(0x41...0x5A).contains(value) ? value + 0x20 : value]
        }
        switch scalar.value {
        case 0x2010, 0x2011: return [0x2D]
        case 0x2018, 0x2019: return [0x27]
        case 0x201C, 0x201D: return [0x22]
        default: break
        }
        let letters = String(scalar).decomposedStringWithCompatibilityMapping
            .unicodeScalars
            .filter { $0.properties.generalCategory != .nonspacingMark }
        return Array(String(String.UnicodeScalarView(letters)).lowercased().utf16)
    }
}
