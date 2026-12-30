# CLAUDE.md — Grove (macOS + iOS/iPad)

## Build & Test (use xclaude MCP tools)
- macOS build (primary): `xcode_build` (scheme: "grove", destination: "platform=macOS")
- iOS build: `xcode_build` (scheme: "grove-ios", destination: iPhone 16 simulator)
- Test: `xcode_test` (scheme: "grove", destination: "platform=macOS") — there is NO separate "groveTests" scheme
- Screenshot: `simulator_screenshot` after iOS UI changes
- UI verify: `idb_describe` to check accessibility tree

## Project Structure
- Tuist-managed. Run `tuist generate --no-open` after changing Project.swift or adding/deleting source files (buildableFolders glob).
- Shared code: grove/Sources/{Models,Services,ViewModels,Utilities,Extensions}/
- Views: grove/Sources/Views/{iOS,Board,Chat,Home,Inbox,Library,...} (feature-grouped; iOS-specific in iOS/)
- Share Extension: grove/ShareExtension/

## Architecture
- SwiftUI + MVVM. @Observable ViewModels (NOT ObservableObject)
- Views own UI state (@State). ViewModels own business state.
- Services behind protocol interfaces
- Core loop: desk (`ReadingDesk`, `DeskSection`, `DeskSheets`) → read → mark → finish with one sentence (`FinishReadingView`) → board passages (`BoardThinking`, `BoardPassagesView`). See `docs/revival/`.
- After a finish, each unread piece shows the passage in it closest to what was finished (`NearbyReading`, `NearbyPassage`): verbatim, from text already on the device. Never fetch pages for it and never show AI text there.
- Stored pictures sync, so a new feed piece keeps only its picture's address. `FeedPictures.want` stores the picture when the user keeps the piece, puts it on the desk or a board, or when Nearby shows it.
- Questions (`QuestionsView`, `Questions`): a question is a board whose name ends in "?"; nothing is stored for it. It has its own page and is left out of the sidebar's board list and its ⌘1–9 numbers. Under the rows, "Nearby": one group of unread pieces that seem related (`NearbyGroup`, on the device); writing the question they share makes it a board. Use plain names; never "currents", "carrying" or "resting".
- "Export as Draft…" (`BoardDraft`, `BoardExportService.draft`): a board or question as Markdown to go on writing in. Only the user's words, quoted passages and web links; never AI text, internal IDs or file paths. It writes nothing to the library.
- Your notes (`MarginNotes`, `MarginNotesFinder`, `ReaderMarginNotes`): at most three of the user's own earlier notes beside the paragraphs they are close to, in the reader page. Verbatim, never AI text (`Item.chatTextIDs`), and always in shadow roots, so highlights and find never see them.
- No subscription and no paywall. AI is optional: chat, tags, one-line summaries, board suggestions. Never write AI text where the user's words go.
- Nothing may change many items at launch. Lists such as the desk are filters that write nothing.
- iOS widget (`grove/Widget`): off by default; generate with `TUIST_GROVE_WIDGET=1 tuist generate --no-open`. Before any export, register `dev.tuist.grove.reading-widget` with its App Group in the Apple Developer account. It shows the desk's first piece from a small file the app writes (`ReadingWidget`, `ReadingSnapshot`) and never opens the library. `grove/WidgetShared` is compiled into the widget and every app target: Foundation only. Keep it outside `grove/Sources`; a nested folder does not reach a second target. No counts, streaks, reminders or settings in it.
- iPhone: four native tabs (Today/Library/Following/Chat). Settings opens from the toolbar; boards and Questions stay inside Library.
- iPad: NavigationSplitView (3-column). Falls back to TabView in compact width.
- Use `@Environment(\.horizontalSizeClass)` over `#if os(iOS)` for layout
- Use `#if os()` only for: scene types, platform APIs (NS* vs UI*), notification APIs

## Design System
- Monochromatic. No accent colors. Hierarchy through typography weight/size/contrast.
- Two exceptions. A board's icon may carry a color its owner picked (`BoardColor`, stored in `Board.color`). Only the icon is tinted — never text, fills or controls.
- Mac window: no system toolbar, no Liquid Glass, no split view (`WindowChrome`, `WindowBar`). One row at the top with plain icons: Back and the sidebar when needed on the left; writing (open piece only) and Chat on the right. The reader and the PDF pane carry these in their own row (`\.windowChrome` in the environment, nil on iPhone and iPad), so there is never a second row. Everything else goes in the one "…" beside the page's title (`PageTitle`, `PageMenu`). Adding and searching are the first two rows of the sidebar; each opens as one line at the top of the page (`PageLine`), never as a card over it, and search results take the page's place. The sidebar button (`SidebarButton`) keeps its place beside the window buttons whether the sidebar is shown or not. Choose pages with `ContentViewModel.show`, which also leaves an open piece. A row in the title bar above a scroll view needs `aboveScrolledPage()`: the system stretches the scroll view up behind it, and the row then shows but takes no clicks.
- A page says its name once, in the page. No field, button or panel is open before the user asks for it: the details panel opens only from a menu or ⌘], and "What do you think so far?" is a plain line to type in, with Save only once there are words.
- Today is a wall of sheets (`DeskSheets`): each piece is its picture in full color, its title and the text still left to read, as long as the minutes left, which stand under it. The words are the piece's own, from the text on the device. On iPhone and at the largest text sizes it is the piece being read and then titles with minutes. Elsewhere a picture is in color as far as the piece was read and grey after; a piece without one shows its opening words. Titles never larger than `groveTitle`; time and board use `groveMeta`. Under it, up to three recent notes: titles and dates only.
- Min touch target: 44x44pt on iOS
- Fonts: Newsreader (titles), IBM Plex Sans (body), IBM Plex Mono (meta)
- Font tokens: `Font.custom(_:size:relativeTo:)` for Dynamic Type. `@ScaledMetric` for non-font CGFloat values (spacing, sizes).
- SF Symbols: .medium weight on mobile

## SwiftData
- Shared ModelContainer via App Group: group.dev.tuist.grove
- iCloud container: iCloud.dev.tuist.grove
- Models are 100% shared with macOS. No schema changes for iOS.
- Share Extension writes to shared store, main app does CloudKit sync.

## Key Conventions
- iPad popovers for pickers/inspectors, iPhone uses sheets with detents
- Swipe actions on List rows for inbox triage (right=queue, left=archive)
- Deep links, on every platform: grove://item/{uuid}, grove://board/{uuid}, grove://chat/{uuid}, grove://capture?url=&text= (untrusted input, see `CaptureLink`), grove://search?q=. A link only opens things; it never saves or changes anything by itself.

## Trying a build safely
- Debug builds accept the launch argument `-GroveDemoLibrary`: an in-memory sample library, no sync, caches in a temporary folder (`TestHost`, `DemoLibrary`).
- `docs/revival/tools/render-reader.sh` renders the reader page without Xcode.

## Gotchas
- Mac fonts are registered in code (`GroveFonts`). `ATSApplicationFontsPath` alone finds nothing, because the build copies the font files to the top of Resources, and text then falls back to Helvetica without a warning.
<!-- Ralph updates this section as it learns -->
- `UIDevice.current` is @MainActor in Swift 6. Use @MainActor + Platform.isIPad helper.
- Both targets (grove + grove-ios) compile ALL files in grove/Sources/. iOS-only modifiers (.keyboardType, .textInputAutocapitalization, .navigationBarTitleDisplayMode) need `#if os(iOS)` guards even in Views/iOS/ files.
- SwiftData `#Predicate` does not support enum member access (`.inbox`). Use `@Query` without filter + computed property instead.
- GroveShareExtension compiles all of grove/Sources/. `@main` guarded with `#if !SHARE_EXTENSION`. `UIApplication.shared` unavailable — use `@Environment(\.openURL)`.
- Tuist does not support mixing `sources` (glob) and `buildableFolders` for overlapping paths. Use `buildableFolders` consistently + compilation conditions for exclusions.
- The push entitlement has a different key per platform: `aps-environment` on iOS, `com.apple.developer.aps-environment` on macOS. Keep the value `development`: export replaces it for the App Store.
