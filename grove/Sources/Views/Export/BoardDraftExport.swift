import SwiftUI
import UniformTypeIdentifiers

/// "Export as Draft…" and "Copy Grove Link", for the menus of a board or a
/// question. Attach `exportsDraft(of:)` to the view that holds the menu.
struct BoardExportMenuItems: View {
    let board: Board
    let onExportDraft: () -> Void

    var body: some View {
        Button(action: onExportDraft) {
            Label("Export as Draft\u{2026}", systemImage: "square.and.arrow.up")
        }
        Button {
            BoardExportService.copyToClipboard(board.groveURL.absoluteString)
        } label: {
            Label("Copy Grove Link", systemImage: "link")
        }
    }
}

extension View {
    /// Asks where to save the draft of `board` once it is set, and clears it.
    func exportsDraft(of board: Binding<Board?>) -> some View {
        modifier(BoardDraftExporter(board: board))
    }
}

#if os(macOS)
private struct BoardDraftExporter: ViewModifier {
    @Binding var board: Board?

    func body(content: Content) -> some View {
        content.onChange(of: board?.id) {
            guard let chosen = board else { return }
            board = nil
            // Deferred a turn: the save panel runs its own event loop, which
            // must not start inside a view update.
            Task { @MainActor in save(chosen) }
        }
    }

    private func save(_ board: Board) {
        let draft = BoardExportService.draft(for: board)
        guard let url = ExportService.showSavePanel(filename: draft.fileName) else { return }
        do {
            try Data(draft.markdown().utf8).write(to: url, options: .atomic)
        } catch {
            ItemExportAction.presentFailure(message: error.localizedDescription)
        }
    }
}
#else
private struct BoardDraftExporter: ViewModifier {
    @Binding var board: Board?

    @State private var file: MarkdownFile?
    @State private var fileName = ""
    @State private var isExporting = false
    @State private var failure: String?

    func body(content: Content) -> some View {
        content
            .onChange(of: board?.id) {
                guard let chosen = board else { return }
                board = nil
                let draft = BoardExportService.draft(for: chosen)
                file = MarkdownFile(text: draft.markdown())
                fileName = draft.fileName
                isExporting = true
            }
            .fileExporter(
                isPresented: $isExporting,
                document: file,
                contentType: MarkdownFile.type,
                defaultFilename: fileName
            ) { result in
                if case .failure(let error) = result { failure = error.localizedDescription }
            }
            .alert(
                "Export Failed",
                isPresented: Binding(get: { failure != nil }, set: { if !$0 { failure = nil } })
            ) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(failure ?? "")
            }
    }
}

private struct MarkdownFile: FileDocument {
    static let type = UTType(filenameExtension: "md") ?? .plainText
    static let readableContentTypes: [UTType] = [type]

    let text: String

    init(text: String) {
        self.text = text
    }

    init(configuration: ReadConfiguration) throws {
        text = String(decoding: configuration.file.regularFileContents ?? Data(), as: UTF8.self)
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: Data(text.utf8))
    }
}
#endif
