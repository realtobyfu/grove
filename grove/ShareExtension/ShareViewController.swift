import UIKit
import SwiftUI
import SwiftData
import UniformTypeIdentifiers

/// Share Extension entry point.
///
/// Extracts a URL, plain text or both from the share sheet, then presents
/// ShareExtensionView — a SwiftUI form with title/domain preview,
/// board picker, and optional note — for the user to review before saving.
final class ShareViewController: UIViewController {

    private var modelContainer: ModelContainer?

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(named: "bgPrimary") ?? UIColor(Color.bgPrimary)

        do {
            modelContainer = try SharedModelContainer.makeForExtension()
        } catch {
            completeExtension()
            return
        }

        Task { @MainActor in
            await self.extractAndPresent()
        }
    }

    // MARK: - Content Extraction

    /// Walks through shared NSExtensionItems, collects the first URL and text,
    /// then presents the SwiftUI share view for user confirmation.
    private func extractAndPresent() async {
        guard let extensionItems = extensionContext?.inputItems as? [NSExtensionItem] else {
            completeExtension()
            return
        }

        // A share can carry a link and a text side by side, in either order,
        // so look at everything before deciding what it is.
        var url: String?
        var text: String?
        var contentText: String?

        for extensionItem in extensionItems {
            if contentText == nil {
                contentText = extensionItem.attributedContentText?.string
            }

            for provider in extensionItem.attachments ?? [] {
                if url == nil, provider.hasItemConformingToTypeIdentifier(UTType.url.identifier),
                   let result = try? await provider.loadItem(forTypeIdentifier: UTType.url.identifier) {
                    if let shared = result as? URL {
                        url = shared.absoluteString
                    } else if let shared = result as? String {
                        url = shared
                    }
                    if url != nil { continue }
                }

                if text == nil, provider.hasItemConformingToTypeIdentifier(UTType.plainText.identifier),
                   let result = try? await provider.loadItem(forTypeIdentifier: UTType.plainText.identifier) {
                    text = result as? String
                }
            }
        }

        let content = SharedContent(url: url, text: text, contentText: contentText)
        guard content.pageURL != nil || content.text != nil else {
            completeExtension()
            return
        }
        presentShareView(content)
    }

    // MARK: - Present SwiftUI View

    @MainActor
    private func presentShareView(_ content: SharedContent) {
        guard let container = modelContainer else {
            completeExtension()
            return
        }

        let shareView = ShareExtensionView(
            content: content,
            onComplete: { [weak self] in
                self?.completeExtension()
            }
        )
        .modelContainer(container)

        let hostingController = UIHostingController(rootView: shareView)
        addChild(hostingController)
        hostingController.view.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(hostingController.view)

        NSLayoutConstraint.activate([
            hostingController.view.topAnchor.constraint(equalTo: view.topAnchor),
            hostingController.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            hostingController.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            hostingController.view.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])

        hostingController.didMove(toParent: self)
    }

    // MARK: - Dismiss

    private func completeExtension() {
        extensionContext?.completeRequest(returningItems: nil)
    }
}
