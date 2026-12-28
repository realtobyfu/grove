# Direction B: Currents

Open `prototype.html` in a browser. All content in it is invented sample text.

## Thesis

You do not remember articles. You remember what you were trying to work out when you read them.

So Grove should be arranged by question, not by source. A question you are carrying is a **current**. Home is the few you carry, at most five. Reading feeds them. A current holds passages from many works, your own words beside each one, the places where you think two sources disagree, and one short statement of where you stand today.

This is the old commonplace book, with three things paper cannot do. A passage can sit in two currents. An earlier position is kept when you change your mind. New writing from your feeds can be compared with what you carry.

One typographic rule carries the design. **The face tells you who is speaking.**

| Voice | Face |
|---|---|
| Other people's writing | Newsreader |
| Your writing, including your questions | IBM Plex Sans |
| The app: dates, sources, guesses | IBM Plex Mono |

## The loop

| Step | Today | Currents |
|---|---|---|
| 1. Open | An inbox with a count, then an AI prompt | Your questions, where you stand, one thing to read for each |
| 2. Choose | Triage each item, pick a board | Read what is listed under a question, or ignore it |
| 3. Read | Reader with a reflections panel | Reader with your notes in the margin, beside the line |
| 4. Keep | Highlight. It stays with that article | Select, press 1, 2 or 3. The passage joins a question |
| 5. Think | Optional reflection, seen again only on that article | "Say it in your own words", seen again beside passages from other works |
| 6. Settle | Chat with an AI | Revise "Where I stand". The old line is kept with its date |
| 7. Use | Nothing | "Put to use": one line on what you did differently |

Steps 4 and 6 matter most. Step 4 has to cost one key. Step 6 is what makes reading turn into a view.

There is no schedule, score or reminder. You meet old passages because you return to a question, not because a card is due.

## Screens

The hash in brackets opens each screen. Add `?theme=dark` or `?device=phone`.

**Home** (`#/home`). The first current is set large, with its position, one passage and one thing to read. The others sit in columns below. The foot holds one unnamed current and one loose passage. No counts. The passage shown should be the one you have gone longest without seeing. The prototype shows a fixed one.

**A current** (`#/current/autonomy`). Question, position, then passages in your order. Sources hang in the left margin so passages line up as one text. Two passages set against each other split the column, with your sentence below on what the difference turns on. "Put to use" closes the page. The right column lists neighbours.

**Two currents side by side** (`#/current/autonomy/beside/tools`). Opened from a neighbour. Passages in both are marked. Any other can be placed in the second one.

**Article** (`#/read/reversible`). Text, contents, margin notes. Select text to place it. The popover shows the nearest passage already in each current, so you can judge the suggestion. You can also start a new question there, or leave the passage loose.

**PDF** (`#/pdf/narrow`). Same margin, same placing. "Trim margins" removes white borders. "Column" zooms to one column. It keeps the paper's own line breaks. It does not reflow, because PDF text extraction is not reliable enough to promise that.

**Writing** (`#/write/autonomy`). Your passages on the left, your draft on the right. Click a passage to quote it with its source. Copy as Markdown.

**Nearby** (`#/nearby`, `#/nearby/review`, `#/nearby/empty`). Unnamed currents from your feeds, two lines you wrote far apart in time, and one piece far from everything you carry.

**New current** (`#/new`). As you type, it shows a current you already have near this, and passages that could start it.

**Reading** and **Following** (`#/reading`, `#/following`). Reading is grouped by question. Following stays grouped by source, so nothing from a feed is hidden by a guess.

**iPhone.** Four tabs: Currents, Reading, Following, Nearby. Placing uses a sheet. Side by side becomes a sideways swipe.

## Reading typography

The current reader has a real fault. `ReaderTypographySettings.measureCh` says 66 and 80. In CSS, `ch` is the width of a zero, and Newsreader's zero is wider than its average letter. I measured the bundled font in Chromium on one repeated English sentence:

| Setting | Width | Characters per line |
|---|---|---|
| Today, 18px, `66ch` | 673px | 84 |
| Today, wide, 18px, `80ch` | 816px | 100 |
| Proposed, 20px | 620px | 70 |
| Phone, 19px | 358px | 43 |

The usual comfortable range is 45 to 75. Today's default is past it.

- **Mac body: 20px on 31px (1.55), 620px wide.** At 70 characters a line does not need today's 1.68 line height. Tighter lines hold a paragraph together.
- **Phone body: 19px on 29px, 24px margins.** The text column is 342px, slightly narrower than the row above.
- **Measure in `em`, not `ch`.** 31em at each size keeps about 70 characters. The wide setting becomes 34em, about 76.
- **Size steps: 17, 20, 22, 25.** Today's are 16, 18, 20, 23.
- **Paragraph gap: 15.5px, half a line.** Web articles mix lists, code and images, so gaps are safer than indents.
- **Title 42px on 46px, medium. Headings 22px semibold on the body line height.** Headings sit closer to the text they introduce than to the text above.
- **Left aligned, no hyphenation**, in articles.
- **Code 14.5px on 22px**, about 66 characters before it scrolls. The prototype shows code in one ink. The app's muted syntax colours can stay.
- **Passages 21px on a current's page**, larger than your 14.5px note. You are there to reread them.
- **Highlights stay a grey wash.** It is the app's existing `--highlight-wash`.

No colour changes. The prototype uses the app's colorsets as they are, except for one darker hairline that would be a new token (`borderStrong`: #CFCFCF light, #4A4A4A dark). `textMuted` is about 4.5:1 on paper in light and 4.9:1 in dark, so it is used only for short labels.

One rule in `CLAUDE.md` would change. It gives titles to Newsreader. Here Newsreader keeps the titles of works, and your questions are set in Plex Sans Light. The reason is the voice rule above.

## How it is stored

No stored property changes.

| Idea | Existing field |
|---|---|
| Current | `Board`. The question is `title`. The position is `boardDescription` |
| Carried or resting | The first five by `Board.sortOrder` are carried |
| Passage | `ReflectionBlock.highlight`, with your words in `content` |
| "Pulls against where I stand" | `blockTypeRaw = disagreement` |
| Which passages, in what order | `Board.itemOrderData`, an encoded list of UUIDs. It would hold block IDs as well as item IDs |
| Set against each other | `Connection` of type `contradicts`, your sentence in `note`. Its ID goes in the same list, followed by the two block IDs |
| Draft | One note `Item` in the board, marked in `metadata` with the board's ID |
| Earlier positions, put to use | `ReflectionBlock`s without a highlight on that note, told apart by type, dated by `createdAt` |
| PDF page | `Item.metadata["passagePage.<block ID>"]` |

`itemOrderData` is the weak spot. `Board.manualOrder()` drops IDs that are not items, and reordering then saves the shorter list. An older build on another device could lift passages out of a current. The passages would survive on their items and show up as loose. They would need placing again. `manualOrder()` must learn to keep unknown IDs before anything else ships.

Sync also keeps one version of that list. Placing passages in the same current on two offline devices can lose one placement.

A passage in two currents has one note and one "pulls against" mark, shared by both. In a first version, two passages from the same work cannot be set against each other, because a `Connection` joins two items. The prototype does not enforce this.

## How discovery works

Everything here uses on-device sentence embeddings, through `EmbeddingIndexService`. A second instance with its own cache file would index passages. The initialiser already accepts a `cacheURL`, and `ItemSnapshot` is only an ID and text.

**The numbers below are starting guesses.** None has been run on real data. The prototype does not use embeddings. It uses shared words as a stand-in, and the Nearby page is hand-written.

**Likeness.** Raw cosine scores are hard to compare, because some texts sit close to everything. So correct each score: `2 × cosine(a, b) − hub(a) − hub(b)`, where `hub(x)` is the mean cosine from x to its ten nearest texts. Cut by percentile of your own library, not by a fixed number. Compare only within one language.

**Suggesting a current for a passage.**
1. Score each current by the mean of its three closest passages.
2. Add half the likeness to the question and position.
3. Show the top three in order. Do not claim confidence. Show the nearest passage as the reason, if it is in the top 5% of pairs.
4. A new current with fewer than three passages uses its question alone.

**Neighbours among your own currents.** Works in common, then passages in both. This is counting, not guessing. Likeness is not used, so a stated neighbour is always true.

**Unnamed currents from feeds.**
1. Take unread, unkept feed issues from the last 60 days.
2. Link two issues if each is in the other's five nearest and the pair is in the top 5%.
3. Take connected groups. If a group passes eight pieces, raise the cut and split it.
4. Keep groups of at least three pieces from at least two sources.
5. The headline is a real sentence from one piece, the one nearest the group's centre. Fall back to a title.
6. "Words that recur" are lemmas from `NLTagger` found in at least two pieces, ranked by how rare they are elsewhere.
7. "Runs beside" names the closest current, only if it is above the 60th percentile.
8. Show three at most. "Not for me" hides those pieces from grouping for 60 days.

The app never names the group. It has no honest way to. You name it by asking its question, and that act makes it yours.

**Your own lines.** Compare only text you wrote, at least four words long. The two lines must be in different currents, at least 30 days apart, and each other's nearest match. Show one pair a week.

**Furthest away.** The recent feed piece whose best likeness to any current is lowest. This is there because a home made of your own questions narrows what you see.

**Empty states.** Nearby needs eight passages and two feeds, and says how many you have. With no embedding for a language, it says so and shows only neighbours by shared works. With no group found, it says nothing new is gathering.

**How it will fail.**
- It cannot find disagreement. Opposite claims in the same words score as very alike. Only you can set passages against each other, and the page says so.
- Feed issues carry little text. The parser keeps 500 characters and `FeedFetchService` stores 200. Groups may follow house style or boilerplate instead of ideas. Storing 500 needs no schema change.
- Your interests overlap. Everything on AI engineering may look alike, and the percentile cut will still return something. The test in checkpoint 4 exists for this.
- A real sentence out of context can mislead. The source is always one click away.

## What gets cut

- Flashcards (already going) and the paywall: `ProPaywallView`, `PaywallCoordinator`, `EntitlementService`, `StoreKitService`.
- Chat as a tab and rail mode. Old conversations stay in the store. Add an export before removing the view.
- `TensionDetectionService`, `ConversationStarterService`, `HomeDiscussionSection`, AI overviews and AI board suggestions.
- Board icons, colours and grid view.
- Inbox as a destination. New captures appear in Reading, under the closest question or under "No current yet". The prototype does not show that last group.

## Build plan

Rough sizes for one person: S is a day or two, M under a week, L more than a week.

| | Work | Files | Size | Risk |
|---|---|---|---|---|
| 1 | Reader measure and sizes | `ReaderModeWebView.swift` (`ReaderTypographySettings`, `ReaderTemplate`), `ReaderTemplateTests` | S | Low. Useful on either path |
| 2 | Passages in currents. Keep unknown IDs in the order list. Placing from the article reader. Loose passages | `Board.swift`, new `CurrentStore.swift`, `ItemReaderViewModel.addHighlight`, `ItemReaderWebViewPanel.swift`, `MobileReflectionSheet.swift`, `BoardDetailView.swift`, `MobileBoardDetailView.swift` | L | High. Data shape and sync. Needs tests for old and new builds sharing a list |
| 3 | Current page, position history, put to use, set against, new home | new `Views/Currents/`, `HomeView.swift`, `SidebarView.swift`, `ContentView.swift`, `MobileHomeView.swift`, `TabRootView.swift`, `iPadRootView.swift`, `DesignTokens.swift` | L | Medium |
| **Stop** | **Use it for two weeks before going on** | | | |
| 4 | Offline test of grouping on a real library, printed to a file. No UI | `EmbeddingIndexService.swift`, new `CurrentDiscovery.swift`, `SemanticSearchTests` | M | High. May show the idea does not work |
| 5 | Nearby page and suggestions, only if 4 passes | new `Views/Nearby/`, `FeedFetchService.swift` | M | Medium |
| 6 | PDF: selection, placing, trim, column | `PDFReaderPanel.swift`, `ReadingCaptureService.swift` | L | Medium. The panel has no selection or highlight code now. Column finding will fail on some papers and must fall back to fit width |
| 7 | Margin notes beside the line | `ReaderModeWebView.swift` coordinator and script | M | Medium. Positions must track the web view's scroll |
| 8 | Writing with passages | `NoteWriterPanelView.swift`, `RichMarkdownEditor.swift`, `BoardExportService.swift` | M | Medium |
| 9 | Remove what is cut | files listed above | M | Low, if models stay registered |

Until 5 ships, placing lists currents by most recently used. It works without embeddings.

Existing boards become currents with a topic for a title. A one-time screen should ask, for each, "What are you trying to work out here?" Any can be left as is.

## Honest weaknesses

1. **It asks for a question first.** Some reading has no question yet. Loose passages help, but someone reading for pleasure or to keep up will feel the app has nothing for them.
2. **It has a cold start.** With no currents the home is empty, and with six passages it is thin. A source-led design is useful on the first day.
3. **It takes work.** The value comes from your own sentences. If you only highlight, a current is a pile of quotes.
4. **Discovery is unproven.** The most attractive screen rests on short feed excerpts and an old sentence model.
5. **It splits works apart.** A long argument suffers when read as four passages in three places. Going back to the source helps, but the design leans the other way.
6. **It narrows.** Five questions decide what looks relevant. One "furthest away" piece is a small answer to that.
7. **It is a bigger change** than improving the reader and library. Checkpoints 2 and 3 have to land together to be judged.

## What would prove this wrong after two weeks

Count these by hand, or from the store. Do not show them in the app.

- Fewer than half of kept passages were placed in a current. Placing costs too much.
- Fewer than one placed passage in four has your own words. It has become a highlighter.
- No position was revised. Reading is not reaching your thinking.
- When you opened Grove, you mostly opened Reading or Following first. Your habit is source-led and this home is in the way.
- "Put to use" is empty in every current. It has not helped you apply anything.
- For checkpoint 4: fewer than half the groups make you want to open them. Do not build Nearby. Keep neighbours by shared works.

If only the last fails, the path still stands without Nearby. If the first and fourth both fail, choose the other direction.
