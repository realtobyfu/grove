#if DEBUG
import CoreGraphics
import Foundation
import ImageIO
import SwiftData
import UniformTypeIdentifiers

/// Invented content for `-GroveDemoLibrary`. See `TestHost.isDemo`.
@MainActor
enum DemoLibrary {
    static func fill(_ context: ModelContext) {
        let agents = Board(title: "What should an agent decide on its own?", icon: "point.3.connected.trianglepath.dotted")
        let swift = Board(title: "Clearer Swift", icon: "swift")
        context.insert(agents)
        context.insert(swift)

        let loop = article(
            "Keep the Loop Small", host: "fieldnotes.example", minutes: 9, progress: 0.4, daysAgo: 1,
            paragraphs: [
                "Most of the trouble with coding agents starts before the model writes a line. It starts when we hand over a task that takes forty steps and then look only at the end.",
                "The most useful habit is also the plainest. After each step, run a check that does not depend on the model’s opinion: a build, a test, a file that must exist.",
                "If the test suite takes ten minutes, the agent will take ten steps between runs, and each step will build on the mistakes of the one before it.",
                "A long tool call is a gap in what the agent knows. State it read before the call may have changed by the time the call returns. Files move, another process writes, a person edits the same line.",
                "The remedy is dull and it works: read again after every wait. Load the value, compare it with what you expected, and only then write.",
                "Every line carried forward has to be read again at the next step. Keep the goal, the last result and the next step. Put the rest in a file.",
            ],
            board: agents, in: context
        )
        mark(loop, "The most useful habit is also the plainest.", "A check beats a better prompt.", in: context)
        loop.thumbnail = cover(rings: true)
        ReadingDesk.place(loop, in: context)

        let reversible = article(
            "Reversible by Default", host: "systems.example", minutes: 6, progress: 0.2, daysAgo: 4,
            paragraphs: [
                "Trust is the wrong unit. The useful question about any step is what it costs to take back.",
                "Work that can be undone needs no permission. Work that cannot be undone needs a person, once, before it starts.",
            ],
            board: agents, in: context
        )
        mark(
            reversible, "Trust is the wrong unit. The useful question about any step is what it costs to take back.",
            "This is the turn for me. It moves the question off the model and onto the action.", in: context
        )

        reversible.thumbnail = cover(rings: false)

        // No picture on this one, to show the plain cover.
        let owner = article(
            "One Owner for Every Value", host: "swiftnotes.example", minutes: 5, progress: 0.5, daysAgo: 6,
            paragraphs: [
                "When two places hold the same state, one of them is wrong and you do not know which.",
                "Give every value one owner and pass it down. Most view bugs are two owners disagreeing.",
            ],
            board: swift, in: context
        )
        mark(owner, "When two places hold the same state, one of them is wrong.", "", in: context)

        let ask = article(
            "Ask Early, Ask Once", host: "systems.example", minutes: 4, progress: 1, daysAgo: 12,
            paragraphs: ["An interruption at step nine costs more than the same question at step one."],
            board: agents, in: context
        )
        ReadingDesk.finish(ask, sentence: "Put every question before the work, not in the middle of it.", in: context)

        for (title, host) in [("What a Dry Run Leaves Out", "journal.example"), ("Reading Old Code Slowly", "fieldnotes.example")] {
            let item = article(title, host: host, minutes: 7, progress: 0, daysAgo: 2, paragraphs: [title + "."], in: context)
            item.status = .inbox
            if host == "journal.example" { item.thumbnail = cover(rings: false) }
        }

        BoardThinking.record(
            "Whatever it can undo. It acts alone where a step is cheap to reverse, and asks before anything leaves the machine.",
            as: .position, for: agents, in: context
        )
        BoardThinking.record("Moved the approval step in my build script to the start.", as: .use, for: agents, in: context)
        try? context.save()
    }

    private static func article(
        _ title: String, host: String, minutes: Int, progress: Double, daysAgo: Int,
        paragraphs: [String], board: Board? = nil, in context: ModelContext
    ) -> Item {
        let item = Item(title: title, type: .article)
        let slug = title.lowercased().replacingOccurrences(of: " ", with: "-")
        item.sourceURL = "https://\(host)/\(slug)"
        item.status = .active
        item.createdAt = .now.addingTimeInterval(Double(-daysAgo) * 86_400)
        item.updatedAt = item.createdAt
        item.readTimeMinutes = minutes
        item.readingProgress = progress
        item.summary = paragraphs.first
        context.insert(item)
        if let board { item.boards.append(board) }

        let text = paragraphs.joined(separator: "\n\n")
        ArticleReaderService.shared.saveArticle(
            ReadableArticle(
                title: title,
                byline: "Sample Author",
                contentHTML: paragraphs.map { "<p>\($0)</p>" }.joined(),
                textContent: text,
                length: text.count,
                excerpt: paragraphs.first,
                sourceURLString: item.sourceURL,
                extractedAt: .now,
                wordCount: minutes * 230
            ),
            for: item.id
        )
        return item
    }

    /// A drawn stand-in for a web page's cover image.
    private static func cover(rings: Bool) -> Data? {
        let width = 1200, height = 800
        guard let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        context.setFillColor(CGColor(red: 0.16, green: 0.2, blue: 0.19, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.setStrokeColor(CGColor(red: 0.86, green: 0.87, blue: 0.82, alpha: 1))
        context.setLineWidth(10)
        for step in 1...14 {
            let offset = CGFloat(step) * 48
            if rings {
                context.strokeEllipse(in: CGRect(x: 760 - offset, y: 330 - offset, width: offset * 2, height: offset * 2))
            } else {
                context.move(to: CGPoint(x: 0, y: offset))
                context.addCurve(
                    to: CGPoint(x: CGFloat(width), y: offset + 60),
                    control1: CGPoint(x: 400, y: offset + 320),
                    control2: CGPoint(x: 760, y: offset - 260)
                )
                context.strokePath()
            }
        }
        let data = NSMutableData()
        guard let image = context.makeImage(),
              let destination = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil)
        else { return nil }
        CGImageDestinationAddImage(destination, image, nil)
        return CGImageDestinationFinalize(destination) ? data as Data : nil
    }

    private static func mark(_ item: Item, _ quote: String, _ words: String, in context: ModelContext) {
        let block = ReflectionBlock(
            item: item, blockType: .keyInsight, content: words, highlight: quote, position: item.reflections.count
        )
        context.insert(block)
        item.reflections.append(block)
    }
}
#endif
