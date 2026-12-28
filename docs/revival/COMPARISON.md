# Reading desk or Currents: which to build

Date: 27 December 2026. I read both specs, looked at all 38 shots, ran both prototypes in Chromium, and checked the plans against the code. I could not build the app (Linux, no Xcode). Statements about Swift behaviour come from reading.

## Verdict

**Build A, the Reading desk. Give its boards B's question page.**

- A works on the first day, on a tired day, and with an old library full of unsorted items.
- A's first steps help even if passage matching fails. That matters, because matching is the least proven part of both.
- B has the better idea about keeping what you read: gather passages under a question, and write where you stand. A has nothing like it.
- That idea does not need B's home, B's storage or B's guesses. It fits on the board page that already exists.

A's margin of matching passages is **not** approved here. It has to pass a test first (checkpoint 7).

## The four jobs

Steps are clicks, keys or typing, counted from the home screen on the Mac prototype.

| Job | A: Reading desk | B: Currents |
|---|---|---|
| Capture, then read | **Capture is missing.** Continue a piece: 1. Read a new piece: 4 (Tray, Put on desk, Desk, open). A tray title does not open. | **Capture is missing.** Open the suggested piece: 1. But only 2 sample works open at all. |
| Mark a passage and say something | From the page: 4 (select, N, type, Save). Works on article and PDF. | From the page: 4 (select, 1, type, Keep). It is also filed under a question. |
| Find what you think on a subject | 2 (Library, type). It finds notes by shared words only. "Verify as you go" found nothing, though several notes are about checking. | 1, if you already have that question. **The search box is a picture.** |
| Meet a view you had not considered | While reading: 0 to see a passage, 1 to lay it beside. At the finish: up to three unread passages. | 2 (Nearby, open a group). The groups are written by hand, and their pieces do not open. |

For marking, the two cost the same. B gets more from it.
For new views, neither prototype is evidence. A's sample texts were written to overlap. B's groups are fixed text.

## Defects in the prototypes

**A**

1. The finish page says your sentence "will come back in the margin". It does not. The sentence is never added to the index. Library search cannot find it either.
2. "Not related" is saved as a link. The pair stays in the margin, labelled "linked: not related". The spec says it hides the pair.
3. A selection across two paragraphs keeps only the end of the first one, without telling you.
4. A tray piece cannot be opened or previewed. You must give it a desk place first.
5. The draft cannot be reached on iPhone. The spec only implies this, by leaving it out of the iPhone addresses.
6. Some buttons in the iPhone sheet are 20 or 36 points high. The rule is 44.
7. At a window width of 800, the text column shrinks to 354 points, because the margin stays.
8. The matcher's list of ignored words includes "suite", "left", "try" and "works". It looks tuned to the sample. 23 of 36 sample paragraphs get a match. Do not expect that rate from real text.

**B**

1. Search does nothing.
2. 5 of 7 rows in Reading and all 8 in Following do not open. The spec says the source is "always one click away".
3. There is no list of everything you own. The spec puts new captures in Reading, but does not say where an existing library can be browsed.
4. Two passages from one work can be set against each other. The storage plan cannot do that. The spec admits it.
5. A pair set against each other cannot be separated again.
6. Starting a sixth question rests an old one. The full page warns you. The small box in the reader does not.
7. At a window width of 1000, the margin notes run off the right edge.
8. A selection across two paragraphs is cut at the first line break.
9. "Start a current" on iPhone is 15 points high.

## Claims checked against the code

**True in both.** The named files and types exist, except those marked as new. Neither plan changes the stored schema. The reader line is too long today. PDFs have no selection or highlight code. Feed items keep 200 characters. Embeddings cannot tell agreement from disagreement, and both specs say so.

Two small naming points. `ReadingCaptureService.swift` holds a type called `ReadingCapture`. The code for the paywall was being removed by other work while I read, so both specs' lists of paywall files are out of date.

**Wrong or overstated.**

| Claim | What I found |
|---|---|
| A: a piece leaving the tray becomes `.archived` and is "still searchable" | False today. `LibraryView` hides archived items unless you switch to them. `SearchViewModel` leaves them out of matches by meaning. `CaptureService` ignores them when looking for duplicates, so saving the link again makes a second copy. |
| A: the leaving date is "computed from `createdAt`" | Dangerous. After months away, **the whole old inbox would be archived at the first launch.** |
| A: order the desk by `lastEngagedAt` | Nothing writes that field now. Use `metadata["deskedAt"]`. |
| A: split `ReadableArticle.textContent` on paragraphs | Unreliable. I ran the bundled `Readability.js` on a page without line breaks between tags. Paragraphs came out joined, as in "callSecond". Split `contentHTML` by block instead. |
| A: today's line is about 89 characters. B: 673px and 84 | The template has 48px of padding inside its maximum width. The real text column is 625px, about 84 characters. |
| Both: set the measure to 29em or 31em | With that padding, `29em` gives about 64 characters and `31em` about 70. Use 31em, or move the padding out. |
| A: show a passage when z is 3.5 or more | Too loose for a large index. With normal scores, 30,000 passages would give about 7 chance hits per paragraph. With 300 of your own notes it is under 0.1. **Search your own notes and marks first, not every paragraph.** |
| B: a cut at the top 5% | It always returns something, even when nothing is close. The spec admits this. |
| Both: nothing has been measured | One thing has. A comment in `SearchViewModel` reports a 286-item index. Good matches scored 0.40 to 0.50. Noise reached 0.38. That is a thin gap. It was for short queries, so paragraphs may do better or worse. |
| B: store passage IDs in `Board.itemOrderData` | Fits the schema, but it is risky. `manualOrder()` drops unknown IDs, and the next reorder saves the shorter list. An older build on another device would lose placements. B says this openly. |
| B: `boardDescription` becomes "where I stand" | Possible. But existing descriptions would then be shown as opinions. Export and Shortcuts read that field too. |

**Would `NLEmbedding` do it?** It can plausibly find passages on the same topic. It will be weak at the same idea in other words, which is where the most useful links are. In a library with one main subject, most things will look close. Grouping feed excerpts of 200 characters, as B wants, is the hardest version of the task. Finding one of your own notes near a full paragraph, as A wants, is easier. Neither is proven.

## Scores

Out of 5. Higher is better. For cost and risk, higher means cheaper and safer.

| | A | B | Why |
|---|---|---|---|
| Retention and use | 3.5 | 4.5 | A asks for one sentence from memory at the end, which is good practice for memory. But the sentence then waits for a match. B brings passages together, asks for a position, keeps the old ones, and asks what you did with it. |
| Your own thinking | 3 | 4.5 | B shows it by question, in one place, with no guessing. A depends on the margin or on search. |
| Other currents | 3 | 3 | A shows unread passages at the moment you finish, plus "New ground". B's Nearby is more ambitious and less likely to work. Both only reach sources you follow. |
| Reading | 4.5 | 4 | Nearly the same page. A resumes where you stopped, lets you cover a passage and write from memory, and shows which marks you answered. B has the better PDF: one column at 21px instead of about 16px. |
| Cost and risk | 3.5 | 2 | A's steps can ship one by one. B's steps 2 and 3 must land together and change how boards store order. |
| No energy | 4.5 | 2.5 | A opens on the next sentence. One click, no decision. B opens on questions you have not answered. |
| Almost empty library | 4 | 2 | A needs one article. B needs a question, then passages. Its own empty page looks bare. |
| Several hundred items | 3.5 | 2 | A leaves them in the library and shows five. But its library lists finished sentences, and old items have none. B has no library, and every old highlight starts as "loose". |
| Looks | 4.5 | 4.5 | A is calmer and feels like paper. B has the stronger home and a clear voice rule, but too much small mono text. |
| Fit with `CLAUDE.md` | 4 | 3.5 | Both stay without colour and change the iPhone tabs. A adjusts dark greys. B sets titles in Plex Sans, against the font rule, and removes the board icon colour, which is an explicit exception. |

I did not add the scores up. The rows are not equal. Cost, no energy and several hundred items decide it, because the app must first be opened again.

## The case against A

- The problem is keeping and using what is read. B answers that directly. A mostly makes reading nicer, and more reading may not help.
- A's main idea is the margin. If matching is dull, A is a good reader with a short list.
- "What did it say?" asks about the article. "Where do I stand?" asks about you. The second question is closer to use.
- "Finish" may become a chore, and "Finish without a note" may become the habit.

I take this seriously. It is why the board page comes before the margin in the plan. But B asks for work at the moment when someone returning has the least to give. Something has to be read or saved before there is anything to gather.

## What to build

**Keep from A:** the desk with the place you stopped, text first, the finish page with covered marks, "Cover passage", the three forms of mark, "New ground", shared words shown as the reason, and the matching test.

**Take from B, exactly this:**

1. The board page shows every passage from its items, with your words under each one and the source beside it.
2. "Where I stand", with "Revise". Old positions are kept with dates.
3. "What are you trying to work out here?" as an optional prompt for a board title. No forced conversion.
4. "Put to use": one line on what you did differently.
5. The Column view for PDFs, falling back to fit width.
6. Later: two passages set against each other, with one sentence on what it turns on. A's Beside screen is the way in.

**Leave out of B:** questions as home, block IDs in `itemOrderData`, 1/2/3 placing, grouping of feeds, and Plex Sans for titles.

**Drop from both:**

- Any automatic change of status by date.
- Any count or limit that blocks you. Five on the desk is a default. A sixth piece asks which one to put back, and "keep all" is allowed.
- Matching against everything. Begin with your own notes and marks.
- LLM overviews, conversation starters and daily tension detection as defaults. Keep existing text.
- New dark greys, until someone has seen them on a real screen.

## First checkpoints

Rules for all of them: no change to a stored property, no new model, no bulk change to old items. Run `SchemaMigrationTests` each time. Try each build on a **copy** of a real store first, and compare the number of items, boards, reflections and connections before and after.

### 1. A better page

- Files: `Views/Item/ReaderModeWebView.swift` (`ReaderTypographySettings`, `ReaderTemplate`), `Tests/ReaderTemplateTests.swift`.
- Default 20px, line height 1.55, measure in `em`, headings at text size in SemiBold. Existing saved size steps stay valid.
- Data risk: none.
- Verify: update the tests that expect `66` and `80ch`. Count characters on ten lines of a real article. Aim for 65 to 75. Check light, dark, and an iPhone width.

### 2. Text first, and a place to stop

- Files: `Views/Item/ItemReaderView.swift` (`openWebViewIfPageIsTheContent`), `Views/iOS/Item/MobileItemReaderView.swift`, `ViewModels/ItemReaderViewModel.swift`.
- Saved articles open on the page in Reader mode. The overview moves to the inspector. A page that cannot be extracted opens as today.
- Data risk: none. Existing overviews stay.
- Verify: open an article with an overview, one without, a PDF, a video, a newsletter and a note. Leave halfway, return, and land in the same place.

### 3. Finish

- Files: `Models/Item+Metadata.swift` (new keys `finishedAt`, `sentenceBlockID`), new `Views/Item/FinishView.swift`, `ItemReaderView.swift`, `MobileItemReaderView.swift`, `Tests/ItemMetadataTests.swift`.
- The sentence is a `ReflectionBlock` of type `keyInsight` without a highlight. **Status stays `.active`**, because boards only list active items. Call `ReadingCapture.promoteAfterWriting` so that a feed piece is kept.
- Data risk: low. Older builds show the sentence as a normal reflection.
- Verify: finish with and without a sentence. Search for a word from the sentence and find it. Undo a finish. Check the piece is still in its board.

### 4. The desk

- Files: `Item+Metadata.swift` (`deskedAt`), new `Services/DeskService.swift`, `Views/Home/HomeView.swift`, `Views/iOS/Home/MobileHomeView.swift`, new tests for `DeskService`.
- The current piece is large, up to four are small, with a capture field on the page. Capture is missing in both prototypes and must not be lost. `HomeDiscussionSection` leaves the page.
- Inbox and Following stay where they are for now. Below the desk, show recent arrivals from the last two weeks, with a link to older ones. **This is a filter. It writes nothing.**
- Data risk: low. The desk starts empty, with a few part-read pieces suggested.
- Verify: on the copy, no item changes status at launch. Add a sixth piece. Set six on two devices and see that none disappears. Try an empty library.

### 5. The board as a page of thinking

- Files: `Views/Board/BoardDetailView.swift`, `Views/Board/BoardDetailHeaderView.swift`, `Views/iOS/Library/MobileBoardDetailView.swift`, new `Views/Board/BoardPassagesView.swift`, `Services/BoardExportService.swift`, tests.
- First part, read only: list the highlights and notes of all the board's items, newest first. The present list stays as a second view. `itemOrderData` is not touched. Note that boards show only `.active` items today. This view should include the others, except dismissed ones.
- Second part: "Where I stand" and "Put to use". Keep both as dated lines in one ordinary note in the board, marked in `metadata` with the board's ID. Leave `boardDescription` alone. This keeps history and export simple.
- Data risk: none for the first part. Low for the second.
- Verify: open a board with a hundred or more items. Revise twice and see both earlier lines. Export the board. Open the store in the previous build and find the note intact.

**Stop here and use it for two weeks, beside whatever else you read in.** This is already a full loop: read, say it, gather, take a position.

### 6. Marks in PDFs

- Files: `Views/Item/PDFReaderPanel.swift`, `ItemReaderViewModel.swift` (`addHighlight`), `MobileReflectionSheet.swift`, `Item+Metadata.swift` (page number for each mark).
- Selection, mark, note. Then trim. Then Column. The original PDF file is never written to.
- Data risk: low.
- Verify: a one-column paper, a two-column paper, a scan with no text, and a very long file. Compare the file's checksum before and after.

### 7. The matching test, with no screen

- Files: new `Services/PassageIndexService.swift`, a small shared part of `EmbeddingIndexService.swift`, tests. Output goes to a local file and is not committed.
- Split `contentHTML` by block. Compare 40 real paragraphs with your own notes and marks only. Judge the best two for each. Also run plain word overlap on the same 40, since it may do as well.
- **Pass: at least 20 of 80 are worth reading, and it does better than word overlap alone.** If word overlap wins, use that. If both fail, do not build the margin.

Only then build the margin, inside the reader page, for your own notes. Unread pieces from others come after that, and need full text first.

## What would change my mind

Towards B:

- After two weeks with checkpoints 1 to 5, the board page is what you open first, on most of the days you open Grove.
- Most boards have been given a real question, and positions are revised.
- Finish sentences are written but never seen again.

Then make boards the home, and design a proper store for passages in boards.

Away from both:

- In two weeks, nothing saved in Grove was used again, or what was worth keeping was saved somewhere else. Then stop adding to it.

Reading in the browser, or finishing few pieces here, is not a sign against Grove. It has to be useful as one place among several.

Against the margin, whatever the home:

- Checkpoint 7 fails.

## Limits of this comparison

- Both prototypes use invented text, written to make their point.
- I did not see a real library. How many highlights, notes and boards exist would affect checkpoint 5. If there are almost none, the board page will be thin at first, and "Finish" matters more.
- Neither iPad nor VoiceOver was drawn or tested.
- Scores are judgement, not measurement.
