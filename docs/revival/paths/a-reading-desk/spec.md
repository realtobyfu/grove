# Path A: Reading desk

The source leads. You keep a few things open, read them properly, say what they said, and clear them away.

Prototype: `prototype.html`. Shots: `shots/`. All sample texts, sources and notes are invented.

## 1. Thesis

Grove today is good at keeping things. It gives you no reason to finish them.
A saved article goes to the inbox, then to a status, then out of sight. A note stays on the item where it was written.

This path makes one bet: **the best moment to meet your own thinking is while you are reading something close to it.**
So the app puts reading in the middle, limits what is open, and uses the margin for discovery.
Your old notes come back because a paragraph called for them. No schedule brings them back.

Four rules follow.

1. The desk holds five things. That is the whole to-do list.
2. Nothing needs sorting. What you do not pick up leaves by itself.
3. You finish by writing a sentence, from memory if you can.
4. The app may say two passages are close. Only you say they agree or disagree.

## 2. The loop, against today's

| Step | Today | Reading desk |
|---|---|---|
| Arrive | Inbox needs a decision per item (`InboxTriageView`). Feed issues sit in a second place (`NewsletterInboxView`) with an unread count. | One tray for both. No count badge, no swiping. After 14 days a piece moves to the library, still searchable. |
| Open | Home shows a capture bar, an inbox count and a chat prompt. An article opens on its overview. Reader is a further step. | The desk shows the page where you stopped. One click continues it. An article opens as text. |
| Read | Measured line is about 89 characters. Reflections live in a side rail. | About 69 characters. Your notes and close passages sit beside the paragraph they belong to. |
| Mark | Select, then highlight or reflect. Works on the web only. `PDFReaderPanel` has no selection actions. | Select, then M, N, D or E. The same four on articles and PDFs. |
| Say it | A reflection editor opens in the rail. | You write in the margin. You can cover the passage first. |
| Finish | There is no finish. Progress reaches 100% and nothing happens. | "What did it say?" Your marks stay covered until you ask. Then the piece leaves the desk. |
| Meet it again | Search, or a chat. | In the margin, in the tray, in a draft, or in the library under your own sentence. |

## 3. Screens

Hash addresses: `#mac/desk`, `#mac/read/loop`, `#mac/read/handback` (PDF), `#mac/compare`, `#mac/finish/loop`, `#mac/tray`, `#mac/library`, `#mac/page`. Use `#iphone/...` for `desk`, `read/loop`, `finish/loop`, `tray`, `library`. Add `/dark` to any of them.

**Desk.** One large sheet and up to four small ones. The large sheet is the real text, starting at the line where you stopped, with the last sentence before it in grey. The lines under a small sheet show how much is left: one line for about eight minutes. A small sheet shows the last thing you wrote about it. A draft can lie on the desk and takes one of the five places.

**Tray.** Two groups. "Close to what you have been thinking" shows the note of yours that each piece touches. "New ground" shows pieces that touch nothing you wrote. New ground is always shown, so the tray does not only feed you what you already think.

**Reading, article.** Text in the centre, section names on the left, margin on the right. The active paragraph has a rule beside it. Its close passages appear in full. Other paragraphs only show a small number. Most of the page stays quiet.

**Reading, PDF.** The page keeps its layout. "Trimmed" crops the blank paper around the text, so a two-column paper is readable at 1440 points wide. The margin lists what is close to the paragraph you are in. It does not try to align to lines, because two columns make that unreliable.

**Writing in the margin.** Three kinds: My words, Builds on this, Pushes back. They map to `keyInsight`, `connection` and `disagreement`. "Cover passage" hides the paragraph while you write.

**Beside.** Two passages next to each other, with the paragraphs around them. One question: how do they relate? The answer is saved as a `Connection` with an optional line of reason. This is where disagreement enters the app.

**Draft.** Writing something of your own. The margin works here too, but only shows your notes and marks. "Add to draft" puts one in with its source.

**Finish.** Step one: write what it said. Optional: say where you will use it (a draft or a board). Step two: your sentence, large, then up to three unread passages from other sources. You can also finish without a note, or put the piece back unfinished. Both are plain buttons. Neither scolds you.

**Library.** Finished pieces are listed by your sentence, with the title underneath. The field at the top takes a thought or a whole paragraph and finds close passages.

**iPhone.** Three tabs: Desk, Tray, Library. The margin becomes a number beside the paragraph. Tapping the paragraph opens a sheet. Selecting text brings up a bar at the bottom, in reach of the thumb. There is no Beside screen on iPhone. Following a passage opens its article.

**iPad.** Not drawn. Regular width would use the Mac reader. Compact width would use the iPhone one.

## 4. Reading type

I measured the bundled font in Chromium.

| | Newsreader | Plex Sans |
|---|---|---|
| Average character | 0.417 em | 0.444 em |
| Width of "0", which is what CSS `ch` uses | 0.566 em | 0.600 em |
| x-height | 0.45 em | 0.52 em |

**The line is too long today.** `ReaderTypographySettings.measureCh` says 66. Newsreader's zero is much wider than its average letter, so 66ch holds about 89 characters. "Wide" (80ch) holds about 109. The code comment says "~66ch" and means 66 characters. This is worth fixing whichever path wins.

| Setting | Today | Proposed | Why |
|---|---|---|---|
| Measure | 66ch | 29em, about 69 characters | Inside the usual 45 to 75 range for a single column. |
| Wide | 80ch | 33em, about 79 characters | Still a choice, no longer extreme. |
| Default size, Mac | 18px | 20px | The x-height is small, so 18px Newsreader looks like a smaller size. |
| Size, iPhone | same steps | 19px on 29px | About 43 characters on a 390 point screen. |
| Line height | 1.68 | 1.55 | A shorter line needs less space to find the next one. |
| Paragraph gap | 1em | 18px on a 31px line | The gap reads as a pause, not a break. |
| Subheads | Medium, up to 1.5em | SemiBold at text size, 36px above, 6px below | Weight and space mark the section. Size changes interrupt. |
| Article title | 1.9em (34px) | 44px on 1.08 | There is one title, so it can be large. |
| Code | 0.85em, coloured tokens | 14.5px on 23px | Keep the existing token colours. The prototype shows plain code. |
| Last lines | default | `text-wrap: pretty` | Avoids single-word last lines where WebKit supports it. |

**Marks have three forms, not three colours.** A mark is a grey wash. A mark with your words adds a solid underline. A mark you pushed back on has a dashed underline. You can see on the page what you only noticed and what you answered.

**Your words are always Newsreader Medium in full ink. Other people's words are Regular in grey.** That rule holds on every screen.

No new colorsets. Light uses the existing values. Dark departs from them in a few places: `textSecondary` goes from #9E9E9E to #B4B4B4 and `textMuted` from #828282 to #8A8A8A, so secondary serif text stays readable. `bgCard` goes from #212121 to #1A1A1A, so a large sheet does not glow. Borders shift slightly. These are proposals.

## 5. How discovery works

### What the prototype does
`match.js` really runs. It compares word overlap over the sample texts, with rare words counting more. The margin, tray, finish and library results are computed live, not placed by hand. The sample texts were written by me on overlapping topics, so good matches here **prove the interaction, not the quality on a real library**.

### What the app would do
Two signals together.

**Index.** A new `PassageIndexService` actor sits next to `EmbeddingIndexService` and reuses its embedding and language code. The current index holds one vector per item, made from the title, tags and the first 1,000 characters. That is too coarse for a paragraph.

1. Split text on paragraphs. Join anything under 40 words with the next. Split over 120 words at a sentence.
2. Sources: `ReadableArticle.textContent` from `ArticleReaderService`, PDF page text, `Item.content`, and each `ReflectionBlock` (highlight and content as one passage).
3. Leave out AI overviews. They are not the author's words or yours.
4. Store vectors in a local binary file. Not JSON, not SwiftData, not synced. At 30,000 passages and 512 numbers each, that is about 61 MB as Float32 or 31 MB as Float16.

**Match.** For the active paragraph, after 400 ms of rest:

1. Cosine similarity against passages in the same language, excluding the same item.
2. Turn the score into "how unusual is this for this library". Sample 2,000 random pairs, keep the mean and spread per language, and count spreads above the mean (z). Raw cosine from `NLEmbedding` is hard to read, so a fixed number would be a guess.
3. Weighted word overlap, using `TextTokenizer` with light stemming.
4. Show a passage if **z is at least 2.5 and it shares two or more uncommon words**, or if **z is at least 3.5** alone.
5. Rank by z. Add 0.5 for your own note, 0.25 for a mark. One result per item. Two shown, a third behind a link.
6. Show the shared words as the reason. If there are none, say "similar meaning, no shared words".

2.5, 3.5, 0.5 and 0.25 are starting values. They need tuning on the real library before the margin ships (checkpoint 3).

**Disagreement.** Similarity is not disagreement. Two passages that say opposite things about one topic look alike to an embedding. So the app never claims two texts disagree. It shows "You pushed back" only when:

- the close passage has a `ReflectionBlock` of type `disagreement`, or
- you linked the two items with `.contradicts` yourself.

Links with `isAutoGenerated` were judged by an LLM. They are shown as "close", never as disagreement, until you confirm them.

**Other people's thinking.** After finishing, every paragraph you read is compared with unread passages. The best one per source is kept, never from the source you just read, three at most. Feeds you follow supply most of this. It reaches other currents only as far as your sources do. `NewsletterCatalog` could suggest new sources by the same method. That is a later step.

### Empty states
- Nothing close: the article margin is blank. No message.
- New library: the tray shows only "New ground". The finish page says "Nothing unread comes close."
- Language without an embedding: word overlap only.
- Index still building: the margin uses notes and marks first, since they are few.

### How it fails
- **Same words, different idea.** In the prototype, at a cutoff of 0.10, an article on printed margins matched an agent article through "somewhere, rest, filled". Raising the cutoff to 0.115 removed it. Real text will bring many more of these. Showing the shared words lets you dismiss a bad one quickly. "Not related" hides the pair.
- **Same idea, different words.** The most valuable links across fields are the ones this will miss most often.
- **Unread pieces are thin.** Feed items store a 200-character excerpt. Full text exists only after a page is opened in the web view. Without background extraction, "from others" works on excerpts.
- **A narrow library** makes everything close. The z-score helps, but only partly.

## 6. What is cut

| Cut | Reason |
|---|---|
| Inbox triage, unread badges, newsletter inbox as its own place | Sorting is the work that made the pile feel heavy. |
| Overview as the first screen of an article | The text comes first. Metadata moves to an inspector. |
| Sidebar on Mac, except boards inside Library | Three places do not need a column. |
| Chat as a main destination, and chat prompts on Home | Not needed by the loop. Chat can stay in an item's menu for anyone with a model set up. |
| Daily LLM tension detection | The user decides in Beside. |
| LLM overview when a feed item is promoted | Reading replaces it. Existing overviews are kept. |
| Paywall, store and entitlement code | No subscription. |
| Flashcards | Already being removed. |

No model types or stored properties are removed. They stay registered, as `SharedModelContainer` requires.

## 7. Data, with nothing changed in the schema

| Need | Where it goes |
|---|---|
| On the desk | `Item.metadata["deskedAt"]` and `status = .active`. Status alone will not do: most kept items are already `.active`. |
| Order on the desk | `lastEngagedAt`, newest first |
| Finished | `metadata["finishedAt"]`, `readingProgress = 1` |
| Your sentence | A `ReflectionBlock` of type `keyInsight` without a highlight, and `metadata["sentenceBlockID"]` |
| Where you stopped | `readingProgress` exists. Add `metadata["stoppedAtText"]`, the first 80 characters of the paragraph. |
| PDF mark page | `metadata["pdfMarkPages"]`, JSON from block ID to page |
| Tray leaving date | Computed from `createdAt`. Items move to `.archived` with `metadata["leftTrayUnread"]`. |
| Your verdict | `Connection` with `.related`, `.buildsOn` or `.contradicts`, and `note` |
| "Not related" | Local file beside the index |

Two cautions. New keys belong in the `Key` enum in `Item+Metadata.swift`, because the strings are permanent. And `metadata` is one field, so edits to the same item on two devices before a sync can overwrite each other. That risk exists today. More keys make it more likely.

The five-item limit must also survive sync. If two devices add a sixth, show six and block a seventh. Never drop one silently.

## 8. Build plan

Sizes are relative. I could not build or run the app here (Linux, no Xcode), so treat them as judgement.

| # | Checkpoint | Files | Size | Risk |
|---|---|---|---|---|
| 1 | **Better page.** Measure, size, line height, headings. Useful alone. | `ReaderModeWebView.swift` (`ReaderTypographySettings`, `ReaderTemplate`), `ReaderTemplateTests` | S | Low |
| 2 | **Desk, tray, finish.** The loop without discovery. | `Item+Metadata.swift`; new `DeskService`; `HomeView` becomes the desk; `HomeInboxSection` and `HomeDiscussionSection` go; `InboxTriageView` and `NewsletterInboxView` merge into a tray; `SidebarView`, `ContentView`, `ContentViewHandlers`; `MobileHomeView`, `TabRootView`, `iPadRootView`; new `FinishView` | L | Medium. Many entry points and deep links assume current navigation. |
| 3 | **Passage index, seen only in search.** Judge the matches before they reach the page. | new `PassageIndexService`; `EmbeddingIndexService` (share embedding); `ArticleReaderService`; `SearchViewModel`; `LibraryListView`; `SemanticSearchTests` | M | **High.** This decides whether the thesis holds. |
| 4 | **Margin on articles.** | `ReaderTemplate` (paragraph IDs, positions, active paragraph, covering), `ReaderModeCoordinator`, `ItemReaderViewModel`, `ItemReaderWebViewPanel`, `ReflectionsPanelView`, `RightRailContainer` | L | High. See below. |
| 5 | **Beside, and marks in PDFs.** | new `BesideView`; `PDFReaderPanel` (selection, highlight annotations, crop); `MobileReflectionSheet`, `MobileItemReaderView` | L | Medium |
| 6 | **Draft margin, then removals.** | `NoteWriterPanelView`, `RichMarkdownEditor`; `PaywallCoordinator`, `StoreKitService`, `EntitlementService`, `TensionDetectionService`, `ConversationStarterService` | M | Low, but wide. |

**If checkpoint 3 fails, stop there.** Checkpoints 1 and 2 are still a better app: a good page, a short desk and a real ending.

Technical risks worth naming:

- **Margin alignment.** The article is a web view and the margin could be SwiftUI. Two scroll views will drift. Draw the margin inside the reader page instead, and send taps out through the existing message handler. The composer can be HTML too, or a SwiftUI overlay that opens at a fixed position. Typing in a web view needs care with undo and focus.
- **Highlights are found by text.** A repeated sentence marks the first match. This is already true.
- **PDF text order.** `PDFDocument` gives text in file order. Two-column papers and tables can come out mixed. Show no margin results when a passage looks broken.
- **PDF crop.** Taking one text box from several pages, then setting the crop box, should work. I have not tested it.
- **Live pages.** The margin works in Reader mode only. A page that cannot be extracted gets the old side rail.

## 9. Honest weaknesses

1. **The margin depends on match quality that nobody has measured.** `NLEmbedding` sentence vectors are general and rather old. If matches are dull, the main idea is a nice empty column.
2. **It pays off late.** With few notes, the margin is mostly blank. The first month is a better reader and a shorter list.
3. **It is slow for skimming.** Someone who wants the gist of thirty links gets no help here beyond letting them go.
4. **It is weaker at the big picture.** You meet ideas one paragraph at a time. There is no view of how a topic has developed over a year. A path that leads with themes would do this better.
5. **Finding other currents is limited to sources you follow.**
6. **Finishing can become a chore.** The two ways out help. They may also become the habit.
7. **Five is a guess**, and the margin needs about 1,100 points of window width.

## 10. What would prove this wrong

Use it for two weeks beside whatever else you read in. No change of habit and no tracking inside the app. Look back once, at the end.

This path is wrong if:

- nothing saved in it was used again;
- of the pieces finished here, more than half were finished without a sentence;
- fewer than 1 in 4 margin passages were worth reading, checked by hand on 40 of them;
- no old note changed what you wrote or did;
- the desk sat at five while you were reading here, so the limit moved the pile and did not shrink it;
- what was worth keeping was saved somewhere else.

Reading in the browser does not count against it.

Cheapest early test, before the margin is built: take 40 paragraphs from articles you have saved, run checkpoint 3's matcher, and judge the top two results of each. **If fewer than 20 of the 80 are worth reading, do not build checkpoint 4.**

## 11. What the prototype does not show

- Notes and drafts reset on reload.
- The PDF is HTML drawn to look like a page. On iPhone it shows as flowing text, which the app could not promise.
- Sample articles are shortened. Their reading times stand for full pieces.
- The active paragraph changes on click. In the app it would follow scrolling.
- Boards, settings, capture, video items and iPad are not drawn.
