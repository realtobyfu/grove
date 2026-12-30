#if os(macOS)
import AppKit

/// Where the cursor stands in a field that was just opened.
@MainActor
enum FieldCursor {
    /// Puts it after the last word, once the field has the focus. Without this
    /// a field that opens with words in it has them all selected.
    static func moveToEnd() {
        Task { @MainActor in
            // The field appears, and then takes the focus.
            for _ in 0..<10 {
                try? await Task.sleep(for: .milliseconds(20))
                guard let editor = NSApp.windows.first(where: \.isKeyWindow)?.firstResponder as? NSTextView, editor.isEditable else { continue }
                guard !editor.string.isEmpty else { continue }
                editor.setSelectedRange(NSRange(location: (editor.string as NSString).length, length: 0))
                return
            }
        }
    }
}
#endif
