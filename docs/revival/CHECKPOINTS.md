# Checkpoints

Each checkpoint is one commit on `claude/zen-ritchie-5gpe14`. Nothing is merged into `main`.

**State on 28 December 2026: at `440f0b2` the project compiles on a Mac, all 353 macOS tests pass and the iOS Simulator build succeeds.** Nobody has used the running app yet. `bcf1537` (Today led by covers) passes the same tests and iOS build. The table says how each step was checked when it was made.

| Commit | What changed | Checked how |
|---|---|---|
| `d00f46e` | Flashcards removed | Syntax only |
| `e7acd1d` | Discussion Suggestions removed from board pages | Syntax only |
| `e0077ef` | Two design paths: specs, prototypes, 38 shots | Prototypes run in Chromium |
| `b2391bc` | Subscription and paywall removed, sync included for everyone | Syntax only |
| `8bf1763` | Reader page: larger text, about 70 characters a line | Real page rendered in Chromium, before and after |
| `ba69261` | Comparison of the two paths | Independent reader, see `COMPARISON.md` |
| `8d05795` | Conversation starters, tension detection and AI overviews removed | Syntax only |
| `dcaa6fe` | Mac: an article opens on its text | Syntax only |
| `89c8401` | Desk, Finish, and highlights in PDFs | Text logic run on Linux, rest syntax only |
| `d2e4ec5` | Board page of passages, "Where I stand", "Put to use" | Syntax only |
| `b3de4ad` | Sample library for debug builds | Syntax only |
| `440f0b2` | What the review found, fixed | Compiled on a Mac, 353 tests passed, iOS build succeeded |
| `6c4282f` | iOS push entitlement key | Against Apple's documentation |
| `bcf1537` | Covers instead of excerpts on Today, one line for where you stopped | Compiled on a Mac, 353 tests passed, iOS build succeeded. Not yet seen running |
| `9450688` | One cover, in color as far as read; the other pieces are titles that darken as they are read; the inbox is one line | Compiled on a Mac, 348 tests passed, iOS build succeeded. Not yet seen running |
| `c2bd082` | The field was the heaviest shape on the page. A plus button at the top replaces it on Mac and iPhone (on the Mac since the commit after this one) | Syntax only |
| `87985b8` | One line on what each piece is about, section headings, the original type sizes, no arrow | Syntax only |
| `1246565` | Release builds stop at 1,000,000 cloud tokens per device a month; before, the limit was shown but never applied | Syntax only |
| `3e67e47` | Links to pieces, boards, chats, capture and search open in the Mac window; a piece's menu copies its link | Syntax only |
| `9f0de1e` | Today for someone who comes by once a week or only saves ideas: recent notes, part-read pieces for three weeks, no inbox badge on the iPhone tab | Syntax only |
| `f79f98e` | Finish a piece read elsewhere from any item's menu; take an offered piece off the desk | Syntax only |
| `7936230` | Save a page and a selected passage from a browser with a bookmark; the share sheet keeps link, text, note and board | Link and bookmark tests on Linux; the rest syntax only |
| "Add the Questions page" | A page with a row of pictures for each question, the passages under their pictures when one is opened, and Nearby: unread pieces that seem to share a question | Compiled on a Mac, 386 tests passed, iOS build succeeded (`a42f30e`) |
| "Add an iOS widget to keep reading" | The desk's first piece on the Home Screen and the Lock Screen. Off by default, see "Widget" | Compiled on a Mac at `eb2599e`, widget included. Not yet tried on a Home Screen |
| "Export a board as a writing draft" | A board or question saves as Markdown to go on writing in, and its menus copy a link to it. The Mac app may now write the files the user picks in a save panel, which its sandbox did not allow | Compiled on a Mac, 432 tests passed, iOS build succeeded (`5422226`). Not yet seen on screen |
| "Show your own notes beside the text" | While reading, up to three of your earlier notes beside the paragraph they are close to | Compiled on a Mac, 432 tests passed, iOS build succeeded (`5422226`). Not yet seen on screen |
| "Feed pictures, and why a nearby piece is near" | A followed piece keeps its picture once it is kept or shown, not on arrival. After a finish, each unread close piece shows the passage that is closest | Compiled on a Mac, 432 tests passed, iOS build succeeded (`5422226`). Not yet seen on screen |
| "Flat window, one title, sheets on Today" | The Mac window without Liquid Glass: Grove draws one top row with plain icons, and each page has one title and one "…" menu. The details panel and the capture bar no longer open by themselves. Today hangs each piece as a sheet as long as what is left to read. Grove's own fonts load on the Mac; before, it showed Helvetica | Layout and text logic run on Linux; the rest syntax only |
| "Open Add and Search as a line on the page" | Add and Search are a line at the top of the page, which moves down for it, instead of floating cards | Compiled and tested on a Mac, 436 tests passed. Seen on screen with sample content |
| "Find words in a PDF" | ⌘F looks in the open document, also across line breaks and split words; before, it searched the library. On iPad, the pages a piece opens in are registered inside the navigation stack | Find logic run on Linux, the rest syntax only |
| "Keep short articles on Today until finished" | An article that fits on one screen counted as read once opened and left Today. It now counts as started. The offer to finish it still shows in the reader | Page script run on Linux, the rest syntax only |
| "Fix what a walk through the app turned up" | About 60 faults found by using the app with sample content, among them two buttons that took no clicks, and Library's own search removed | Compiled on a Mac, tests passed (`3d9b516`). About half seen on screen |
| "AI features off means no AI call" to "Keep the place on iPad when the window changes width" | Every journey read step by step in the code by five agents, and the faults fixed: AI off reached only part of the app, words lost when sheets close, a chat that could not be left, failed shares and pages that said nothing, feeds that stopped for good, PDFs reopening pages back, boards that an iPhone could not edit | Pure logic run on Linux, the rest syntax only |

A separate agent then read the three newest feature commits. It found no compile errors and seven behaviour problems, fixed in the commit "Fix what the review found".


## Pictures

- The reader page, truly rendered: `shots/reader-before-*.png` and `shots/reader-after-*.png`.
- The two paths, drawn as prototypes: `paths/a-reading-desk/shots/` and `paths/b-currents/shots/`.
- The app itself: not yet. It needs a Mac. Build in Debug, launch with `-GroveDemoLibrary`, and photograph the sample library.

## iOS release builds

They have failed since July, in two ways. Only Xcode Cloud's short messages were available, not its logs, so the causes are likely and not proven.

| When | Message | Likely cause | State |
|---|---|---|---|
| July and August | "Preparing build for App Store Connect failed" | The iOS app used the macOS key for the push entitlement | Fixed here |
| November | "Exporting for App Store Distribution failed" | The learning widget was new, and its identifier may not have been registered | The widget was removed with the flashcards |

If the export still fails, look at App Groups for `dev.tuist.grove` and `dev.tuist.grove.share-extension` first. The Mac app does not use an app group, so its working builds say nothing about that.

## Widget

It shows the piece that stands first on the desk: small and medium on the Home Screen, rectangular on the Lock Screen. A tap opens the piece. It is left out of the project unless asked for, because an unregistered identifier probably broke the November exports.

1. In the Apple Developer account, register the identifier `dev.tuist.grove.reading-widget`, turn on App Groups for it and choose `group.dev.tuist.grove`.
2. Run `TUIST_GROVE_WIDGET=1 tuist generate --no-open`, then build `grove-ios`.
3. For Xcode Cloud, add `TUIST_GROVE_WIDGET` with the value `1` to the workflow's environment variables. Do this last.

To turn it off, generate without the variable. The widget's version and build number must match the iOS app's.

The app writes one small file, `reading-widget.json`, into the App Group container: title, one line, minutes, progress and a small picture. It does so when the first piece changes while Today is loaded, and when the app goes to the background. A build without the widget, a demo run and a test run write nothing. An empty desk removes the file.

The title, the line and the picture are marked private. iOS covers them on a locked phone only if Lock Screen widgets are turned off under "Allow Access When Locked" in the Face ID & Passcode settings.

A piece finished on another device stays on the widget until Grove is next opened here.

## Your library

- The stored schema is unchanged: no new model, no new or removed property.
- New state uses text keys in `Item.metadata`: `deskedAt`, `offDeskAt`, `finishedAt`, `sentenceBlockID`, `boardThinkingFor`, `chatTextIDs`.
- Your sentences and positions are ordinary reflections. An older version of the app shows them.
- Nothing changes items at launch. Existing overviews, summaries and connections stay.
- PDF marks are drawn in memory. The PDF file is never written.
- Before the first run on a real library, copy the store: quit Grove, then copy its data folder.

## Going back

To look at one checkpoint without changing anything:

```bash
git switch --detach 8bf1763
```

To take back one feature and keep the rest:

```bash
git revert d2e4ec5
```

`d2e4ec5` (boards) can be reverted alone. Revert it before `89c8401`, which it builds on.

## Next

1. Choose the oldest macOS to support. `Project.swift` sets none, so Xcode uses its newest: the tests ran only with `MACOSX_DEPLOYMENT_TARGET=27.0`. The App Store version supports 26.0.
2. Take real screenshots with the sample library.
3. Use it for two weeks beside whatever else you read in. What to watch for is under "What would change my mind" in `COMPARISON.md`.
4. Run the matching test (checkpoint 7 there) on a real library and set `MarginNotes.minScore` from it. If fewer than one note in four is worth reading, turn the notes off by default.
