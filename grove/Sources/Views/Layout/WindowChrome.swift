import CoreText
import SwiftUI

/// The top row of the Mac window, drawn by Grove instead of the system
/// toolbar: plain icons on the page's own background. A page that has a row of
/// its own, such as the reader, takes these controls into it, so there is only
/// ever one row. Nil on iPhone and iPad, which use the system's bars.
struct WindowChrome {
    /// The height of the title bar, so icons line up with the window buttons.
    var height: CGFloat
    /// Room for the window buttons when nothing stands left of the page.
    var leadingInset: CGFloat
    var isSidebarShown: Bool
    var isItemOpen: Bool
    var isChatShown: Bool
    var toggleSidebar: @MainActor () -> Void
    var goBack: @MainActor () -> Void
    var toggleChat: @MainActor () -> Void
    var toggleDetails: @MainActor () -> Void

    /// Used until the title bar has been measured, and in full screen.
    static let defaultHeight: CGFloat = 32
    /// Where the row starts when the window buttons stand at its left end.
    static let windowButtonsInset: CGFloat = 76
}

private struct WindowChromeKey: EnvironmentKey {
    static var defaultValue: WindowChrome? { nil }
}

extension EnvironmentValues {
    var windowChrome: WindowChrome? {
        get { self[WindowChromeKey.self] }
        set { self[WindowChromeKey.self] = newValue }
    }
}

/// The row above a page that has no row of its own.
struct WindowBar: View {
    @Environment(\.windowChrome) private var chrome

    var body: some View {
        if let chrome {
            HStack(spacing: Spacing.xs) {
                WindowBarLeading()
                Spacer(minLength: 0)
                WindowBarTrailing()
            }
            .padding(.trailing, Spacing.sm)
            .frame(height: chrome.height)
            .background(Color.bgPrimary)
            .aboveScrolledPage()
        }
    }
}

/// The sidebar, when it is hidden, and the way back from an open piece.
struct WindowBarLeading: View {
    @Environment(\.windowChrome) private var chrome

    var body: some View {
        if let chrome {
            HStack(spacing: Spacing.xs) {
                if !chrome.isSidebarShown {
                    SidebarButton(isShown: false, action: chrome.toggleSidebar)
                }
                if chrome.isItemOpen {
                    BarIcon("Back", systemImage: "chevron.left", action: chrome.goBack)
                }
            }
            .padding(.leading, chrome.leadingInset)
        }
    }
}

/// Writing about the open piece, and chat. Everything else is in a menu.
struct WindowBarTrailing: View {
    @Environment(\.windowChrome) private var chrome

    var body: some View {
        if let chrome {
            HStack(spacing: Spacing.xs) {
                if chrome.isItemOpen {
                    BarIcon("Write About This", systemImage: "square.and.pencil") {
                        NotificationCenter.default.post(name: .groveOpenReflectMode, object: nil)
                    }
                }
                BarIcon(
                    chrome.isChatShown ? "Hide Chat" : "Show Chat",
                    systemImage: chrome.isChatShown ? "bubble.left.fill" : "bubble.left",
                    action: chrome.toggleChat
                )
            }
        }
    }
}

/// One plain icon: no circle and no fill, a soft wash under the pointer.
struct BarIcon: View {
    let title: String
    let systemImage: String
    let action: @MainActor () -> Void

    init(_ title: String, systemImage: String, action: @escaping @MainActor () -> Void) {
        self.title = title
        self.systemImage = systemImage
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            BarIconLabel(systemImage: systemImage)
        }
        .buttonStyle(.plain)
        .help(title)
        .accessibilityLabel(title)
    }
}

/// Shows and hides the sidebar. It keeps one place beside the window buttons,
/// so it is under the pointer again after a click.
struct SidebarButton: View {
    let isShown: Bool
    let action: @MainActor () -> Void

    private var title: String { isShown ? "Hide Sidebar" : "Show Sidebar" }

    var body: some View {
        Button(action: action) {
            ContentsMark()
                .stroke(style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
                .frame(width: 14, height: 9)
                .modifier(BarIconSurface())
        }
        .buttonStyle(.plain)
        .help(title)
        .accessibilityLabel(title)
    }
}

/// Grove's own mark for the sidebar: three uneven lines, a list of contents.
private struct ContentsMark: Shape {
    private static let lengths: [CGFloat] = [1, 0.55, 0.8]

    func path(in rect: CGRect) -> Path {
        var path = Path()
        for (index, length) in Self.lengths.enumerated() {
            let y = rect.minY + rect.height * CGFloat(index) / 2
            path.move(to: CGPoint(x: rect.minX, y: y))
            path.addLine(to: CGPoint(x: rect.minX + rect.width * length, y: y))
        }
        return path
    }
}

/// The look of `BarIcon`, also for the label of a menu.
struct BarIconLabel: View {
    let systemImage: String

    var body: some View {
        Image(systemName: systemImage)
            .font(.system(size: 13, weight: .medium))
            .modifier(BarIconSurface())
    }
}

/// Ink, size and wash of everything in the top row.
private struct BarIconSurface: ViewModifier {
    @State private var isHovering = false

    func body(content: Content) -> some View {
        content
            .foregroundStyle(isHovering ? Color.textPrimary : Color.textSecondary)
            #if os(iOS)
            .frame(width: LayoutDimensions.minTouchTarget, height: LayoutDimensions.minTouchTarget)
            #else
            .frame(width: 28, height: 26)
            #endif
            .background(
                RoundedRectangle(cornerRadius: Radius.control)
                    .fill(isHovering ? Color.bgCardHover : Color.clear)
            )
            .contentShape(Rectangle())
            .onHover { isHovering = $0 }
    }
}

/// The "…" beside a page's title. Holds what is not needed at every visit.
struct PageMenu<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        Menu {
            content
        } label: {
            BarIconLabel(systemImage: "ellipsis")
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("More")
        .accessibilityLabel("More")
    }
}

/// A page's name, once, in the page, with its menu at the end of the line.
struct PageTitle<Accessory: View>: View {
    let title: String
    @ViewBuilder var menu: Accessory

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.lg) {
            Text(title)
                .font(.groveTitle)
                .foregroundStyle(Color.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            menu
        }
    }
}

extension PageTitle where Accessory == EmptyView {
    init(title: String) {
        self.init(title: title) { EmptyView() }
    }
}

private struct BelowWindowBar: ViewModifier {
    let isOn: Bool
    @Environment(\.windowChrome) private var chrome

    func body(content: Content) -> some View {
        content.padding(.top, isOn ? chrome?.height ?? 0 : 0)
    }
}

extension View {
    /// Keeps a panel that reaches the window's top edge clear of the title
    /// bar, where a drag moves the window and a double click zooms it.
    func belowWindowBar(_ isOn: Bool = true) -> some View {
        modifier(BelowWindowBar(isOn: isOn))
    }

    /// For a row in the title bar with a scroll view under it. The system
    /// stretches such a scroll view up behind the title bar, where it would
    /// take every click meant for the row.
    func aboveScrolledPage() -> some View {
        zIndex(1)
    }
}

/// The line that Add and Search open at the top of a page. It has no box and
/// no shadow: the page moves down for it, so it never covers a title, and its
/// words start where the title does.
struct PageLine<Accessory: View>: View {
    static var height: CGFloat { 56 }

    let prompt: String
    @Binding var text: String
    var isFocused: FocusState<Bool>.Binding
    let onSubmit: @MainActor () -> Void
    let onClose: @MainActor () -> Void
    /// Told when something else takes the focus, never while the line opens.
    let onLeave: @MainActor () -> Void
    @ViewBuilder var accessory: Accessory

    @State private var hasOpened = false

    var body: some View {
        HStack(spacing: Spacing.md) {
            TextField("", text: $text, prompt: Text(prompt).foregroundStyle(Color.textMuted))
                .textFieldStyle(.plain)
                .font(.groveItemTitle)
                .foregroundStyle(Color.textPrimary)
                .focused(isFocused)
                .onSubmit(onSubmit)
                .accessibilityLabel(prompt)
            accessory
            BarIcon("Close", systemImage: "xmark", action: onClose)
        }
        .padding(.leading, LayoutDimensions.contentPaddingH)
        .padding(.trailing, Spacing.sm)
        .frame(height: Self.height)
        .background(Color.bgPrimary)
        .overlay(alignment: .bottom) {
            Rectangle().fill(Color.borderPrimary).frame(height: 1)
        }
        .task {
            await takeFocus()
            hasOpened = true
        }
        .onChange(of: isFocused.wrappedValue) { _, focused in
            if hasOpened, !focused { onLeave() }
        }
    }

    /// The line opens to be typed in, whatever had the focus before.
    private func takeFocus() async {
        #if os(macOS)
        guard let window = NSApp.windows.first(where: \.isKeyWindow) else {
            isFocused.wrappedValue = true
            return
        }
        // Another field can hold on to the focus, so it lets go first.
        window.makeFirstResponder(nil)
        for _ in 0..<5 {
            isFocused.wrappedValue = true
            try? await Task.sleep(for: .milliseconds(50))
            guard !Task.isCancelled else { return }
            if let editor = window.firstResponder as? NSTextView, editor.isFieldEditor {
                // Words from a link are there to be added to, not typed over.
                if editor.selectedRange().length > 0 {
                    editor.setSelectedRange(NSRange(location: (editor.string as NSString).length, length: 0))
                }
                return
            }
            // A request that came too early is lost. Take it back to ask again.
            isFocused.wrappedValue = false
            try? await Task.sleep(for: .milliseconds(20))
            guard !Task.isCancelled else { return }
        }
        #endif
        isFocused.wrappedValue = true
    }
}

/// The app's own typefaces on the Mac.
///
/// The Info.plist key names a folder inside the bundle, but the build copies
/// the files beside the others, so the system found none and drew Helvetica.
enum GroveFonts {
    static func register() {
        #if os(macOS)
        let places: [String?] = [nil, "Fonts"]
        for place in places {
            let files = Bundle.main.urls(forResourcesWithExtension: "ttf", subdirectory: place) ?? []
            for file in files {
                // Fails when the system already has it, which is fine.
                CTFontManagerRegisterFontsForURL(file as CFURL, .process, nil)
            }
        }
        #endif
    }
}
