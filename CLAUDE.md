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
- Core loop: desk (`ReadingDesk`, `DeskSection`) → read → mark → finish with one sentence (`FinishReadingView`) → board passages (`BoardThinking`, `BoardPassagesView`). See `docs/revival/`.
- After a finish, each unread piece shows the passage in it closest to what was finished (`NearbyReading`, `NearbyPassage`): verbatim, from text already on the device. Never fetch pages for it and never show AI text there.
- Stored pictures sync, so a new feed piece keeps only its picture's address. `FeedPictures.want` stores the picture when the user keeps the piece, puts it on the desk or a board, or when Nearby shows it.
- Questions (`QuestionsView`, `Questions`): a question is a board whose name ends in "?"; nothing is stored for it. It has its own page and is left out of the sidebar's board list and its ⌘1–9 numbers. Under the rows, "Nearby": one group of unread pieces that seem related (`NearbyGroup`, on the device); writing the question they share makes it a board. Use plain names; never "currents", "carrying" or "resting".
- No subscription and no paywall. AI is optional: chat, tags, one-line summaries, board suggestions. Never write AI text where the user's words go.
- Nothing may change many items at launch. Lists such as the desk are filters that write nothing.
- iPhone: four native tabs (Today/Library/Following/Chat). Settings opens from the toolbar; boards and Questions stay inside Library.
- iPad: NavigationSplitView (3-column). Falls back to TabView in compact width.
- Use `@Environment(\.horizontalSizeClass)` over `#if os(iOS)` for layout
- Use `#if os()` only for: scene types, platform APIs (NS* vs UI*), notification APIs

## Design System
- Monochromatic. No accent colors. Hierarchy through typography weight/size/contrast.
- Two exceptions. A board's icon may carry a color its owner picked (`BoardColor`, stored in `Board.color`). Only the icon is tinted — never text, fills or controls.
- Today is a list with small pictures (`DeskSection`): the piece being read with a larger picture and a button with an open book and the time left, then "Also reading" and "Not started", each row with one line on what it is about. On iPhone those rows are titles and minutes only, with no pictures. A picture is in color as far as the piece was read and grey after. Titles use `groveTitle` and `groveItemTitle`, never larger; time and board use `groveMeta`. Under it, up to three recent notes: titles and dates only.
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
<!-- Ralph updates this section as it learns -->
- `UIDevice.current` is @MainActor in Swift 6. Use @MainActor + Platform.isIPad helper.
- Both targets (grove + grove-ios) compile ALL files in grove/Sources/. iOS-only modifiers (.keyboardType, .textInputAutocapitalization, .navigationBarTitleDisplayMode) need `#if os(iOS)` guards even in Views/iOS/ files.
- SwiftData `#Predicate` does not support enum member access (`.inbox`). Use `@Query` without filter + computed property instead.
- GroveShareExtension compiles all of grove/Sources/. `@main` guarded with `#if !SHARE_EXTENSION`. `UIApplication.shared` unavailable — use `@Environment(\.openURL)`.
- Tuist does not support mixing `sources` (glob) and `buildableFolders` for overlapping paths. Use `buildableFolders` consistently + compilation conditions for exclusions.
- The push entitlement has a different key per platform: `aps-environment` on iOS, `com.apple.developer.aps-environment` on macOS. Keep the value `development`: export replaces it for the App Store.
