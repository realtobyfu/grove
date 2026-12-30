import Foundation
#if os(macOS)
import AppKit
#endif

// MARK: - Export Service

/// Protocol for export service.
@MainActor
protocol ExportServiceProtocol {
    static func exportItem(_ item: Item) -> Data?
    static func markdownForItem(_ item: Item) -> String
}

@MainActor
final class ExportService: ExportServiceProtocol {

    // MARK: - Item Export

    static func exportItem(_ item: Item) -> Data? {
        return markdownForItem(item).data(using: .utf8)
    }

    // MARK: - Save Panel

    #if os(macOS)
    static func showSavePanel(filename: String) -> URL? {
        let panel = NSSavePanel()
        panel.title = "Export as Markdown"
        panel.nameFieldStringValue = sanitizeFilename(filename) + ".md"
        panel.allowedContentTypes = [.init(filenameExtension: "md") ?? .data]
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK else { return nil }
        return panel.url
    }
    #endif

    // MARK: - Markdown Generation

    static func markdownForItem(_ item: Item) -> String {
        var md = "# \(item.title)\n\n"

        // Metadata
        md += "**Type:** \(item.type.displayName)  \n"
        md += "**Status:** \(item.status.rawValue.capitalized)  \n"
        md += "**Created:** \(item.createdAt.formatted(date: .long, time: .shortened))  \n"
        md += "**Updated:** \(item.updatedAt.formatted(date: .long, time: .shortened))  \n"

        if let url = item.sourceURL, !url.isEmpty {
            md += "**Source:** [\(url)](\(url))  \n"
        }

        // Tags
        if !item.tags.isEmpty {
            md += "**Tags:** \(item.tags.map { "#\($0.name)" }.joined(separator: ", "))  \n"
        }

        // Boards
        if !item.boards.isEmpty {
            md += "**Boards:** \(item.boards.map(\.title).joined(separator: ", "))  \n"
        }

        md += "\n"

        // Content
        if let content = item.content, !content.isEmpty {
            md += "## Content\n\n"
            md += content + "\n\n"
        }

        if let overview = item.overview, !overview.isEmpty {
            md += "## AI Overview\n\n"
            md += overview + "\n\n"
        }

        // Reflections
        if !item.reflections.isEmpty {
            md += "## Reflections\n\n"
            for block in item.reflections.sorted(by: { $0.position < $1.position }) {
                md += "### \(block.blockType.displayName) — \(block.createdAt.formatted(date: .abbreviated, time: .shortened))\n\n"
                if let ts = block.videoTimestamp {
                    md += "*Timestamp: \(Double(ts).formattedTimestamp)*\n\n"
                }
                if let highlight = block.highlight, !highlight.isEmpty {
                    md += quoted(highlight) + "\n\n"
                }
                md += block.content + "\n\n"
            }
        }

        // Connections
        let allConnections = item.outgoingConnections + item.incomingConnections
        if !allConnections.isEmpty {
            md += "## Connections\n\n"
            for conn in allConnections {
                let isOutgoing = conn.sourceItem?.id == item.id
                let linkedItem = isOutgoing ? conn.targetItem : conn.sourceItem
                let direction = isOutgoing ? "→" : "←"
                md += "- \(direction) **\(conn.type.displayLabel(isOutgoing: isOutgoing))**: \(linkedItem?.title ?? "Unknown")\n"
            }
            md += "\n"
        }

        return md
    }

    // MARK: - Helpers

    /// A passage as a quote. Every line needs the sign, or a later paragraph
    /// of it would read as the user's own words.
    static func quoted(_ passage: String) -> String {
        passage.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
            .map { $0.allSatisfy(\.isWhitespace) ? ">" : "> \($0)" }
            .joined(separator: "\n")
    }

    /// One line, not hidden, and short enough for the disk, which takes 255
    /// bytes. A note's title can be a whole paragraph.
    static func sanitizeFilename(_ name: String) -> String {
        let invalidChars = CharacterSet(charactersIn: "/\\:*?\"<>|")
        var result = name.split(whereSeparator: \.isWhitespace).joined(separator: " ")
            .components(separatedBy: invalidChars).joined(separator: "_")
        while result.utf8.count > 200 { result.removeLast() }
        result = String(result.drop { $0 == "." || $0 == " " })
        return result.isEmpty ? "Untitled" : result
    }
}
