# Phony — Design decisions

Elie's decisions on the design reference, taken on 2026-12-23 after the phase 0 review. **This file prevails over [DESIGN.md](DESIGN.md) and [Tokens.json](Tokens.json) whenever they disagree.** The existing business rules of [docs/product.md](../docs/product.md) prevail over suggestions in the guide; the decisions below are the exceptions Elie chose.

The design reference lives in `design/`: the guide, tokens, credits and assets are in git; `design/References/` (screens, boards, PDF) stays local and is ignored by git. The app never reads these files at run time; the assets it needs are copied into the iOS target. Mock-up names, dates, counts and works are examples, never values to hard-code.

## Decisions

1. **Daily discovery (the musical work).** The current rule stays: a composer drawn at random among the 55 priority composers, then an undiscovered work of that composer, stable for the local day, independent of taste. The guide's uniform draw over all works does not apply.
2. **Daily painting.** Drawn independently of the musical work, with no repetition before the collection is exhausted (a permutation per cycle computed from the local date), stable for the local day, with no permanent link to any work. From the caption: the full image, its details, credits and a link to the museum record. For now the 24 paintings are bundled, recompressed, and described by `artworks.json`; the logic must accept a larger manifest without change.
   Later, as a separate, unplanned project: a collection of 500 to 1,000 CC0 works selected through a Python pipeline tool (Cleveland Museum of Art, the Met and the Art Institute of Chicago APIs, systematic rights checks, selection sheets validated by hand, decisions in a versioned file), resized images hosted on GitHub Pages, download of the day's image and the next ones with a cache, the 24 bundled paintings kept as the offline fallback. Selection direction: landscapes, seascapes, scenes of daily life, interiors, watercolours, paintings and prints; contemplative; varied periods and origins; landscape framing; no generated illustrations and no clichés associated with classical music.
3. **Score colours.** Permanent per composer, in Masterpieces, the Library spines, To Listen and every typographic representation of a work; independent of sorting, filtering, adding and reinstalling. Rule: a stable digest (for example 32-bit FNV-1a, never `hashValue`) of the composer's Open Opus ID, modulo 8, on these slots: `#274653`, `#274653`, `#B6CAD3`, `#B6CAD3`, `#D5DFE0`, `#D5DFE0`, `#EAE5D9`, `#E5CB94`. Ink `#F4F0E7` on `#274653`, `#203F4C` on the others. No green. A tested Swift function; the catalogue is not changed. `coverSequence` in Tokens.json is abandoned.
4. **Library.** The three scores are the three works most recently rated Masterpiece (new date `masterpieceAt`, distinct from the discovery date; existing records fall back to `createdAt`). Tapping a score opens its work page; tapping the Masterpieces title opens the collection.
5. **To Listen.** Sorted by date added by default (new date `toListenAddedAt`; fallback `createdAt`), or by composer, or by title. The Roman numeral is the position in the sorted list. Swipe left to remove. A work leaves the list automatically when it is discovered (existing rule). The empty list invites the user to open the Catalogue.
6. **All Discoveries.** An index grouped by composer; sorts Composer (default), Title and Date added (`discoveredAt`, see Model changes); the search is kept; every discovered work, dated or not; only the Masterpiece rating is shown.
7. **Journal.** A monthly view; tapping the displayed month navigates between months and years; works of the same day are grouped, dates in the margin; notes in roman type with a sanguine quotation mark; a discreet "In concert" mention. Tapping a date opens that day's programme. Going back keeps the month and the scroll position. Undated discoveries are excluded.
8. **Add.** A central action and a single sheet (search, then New Discovery). Today's date by default; tapping Today opens the date picker; the cross removes the date; "Add date" restores it to today. A second tap on the selected rating removes it. A second tap on a favourite movement removes its circle. No circle on unselected movements. Saving works without rating, date, movement or note. Editing reuses the sheet ("Edit Discovery"), with "Remove from discoveries" at the bottom and the current confirmation.
9. **Home.** Recent Discoveries sorted by date added (`discoveredAt`, see Model changes), every entry included, with an empty date margin for undated entries.
10. **Composers.** The search, the era filter and the position are kept as far as possible when switching between gallery and list. Two sections, in the gallery and the list (Elie, 2026-12-24): "Main Composers", the 55 priority composers, then "More Composers", the others, each in alphabetical order of name, with discreet section-header titles; the search and the era filter apply to both, an empty section is hidden, and the A–Z index jumps to the first composer of the letter, looking in Main Composers first. This replaces, for this screen only, the earlier rule that the priority status is never shown.
11. **Catalogue.** The "Open the Catalogue" button is always present. Results sort By Composer (default) or By Title; no sort by year (16 % coverage). The Instrument filter is the union of solo instruments and listed instruments, except for concertos when the form Concerto is selected: it then looks at their soloists only (Elie, 2026-12-24).
12. **Titles.** Split into title, key and reference only when the end of the source title exactly matches the structured fields; otherwise the whole title is shown. "Op." and "No." are displayed with capitals.
13. **Essential works.** `recommended` or `popular`, both on the composer page and as the denominator in Statistics.
14. **Favourite composers.** Manual Top 4 only; no Most Discovered mode.
15. **First launch.** Two optional pages: the first name, then the four favourite composers. The first name can be changed by tapping it at the top of Library. New model type `Profile` (`givenName`, `onboardedAt`, `modifiedAt`; merge: the most recent wins). Without a first name, Library shows its title alone.
16. **About.** At the foot of Library, with Your name, Your data (the JSON export moves there) and Credits & licences (Wikipedia, Open Opus, MusicBrainz, Wikidata, Cleveland Museum of Art, the OFL fonts, Bravura).
17. **Appearance.** Light mode forced, even when the iPhone is in dark mode; iPhone locked to portrait; the app icon comes from the 1024 px PNG.
18. **Already in place and kept.** iCloud sync, editing and removal with confirmation, the merge rules of the records.
19. **Still excluded.** Score excerpts, social features, repeat listens, performances, recordings, badges, streaks, time filters in Statistics, manual work additions, free entry of movements.

Also decided in the phase 0 brief (2026-12-23): the Wikipedia attribution (CC BY-SA 4.0) stays displayed as today, and the "Beethovenfest Bonn" link of the mock-ups is only an example; the design step absorbs the former "remaining features" step (Journal, Statistics, Catalogue filters, Spotify and YouTube links); the existing business rules prevail over the guide's suggestions.

## Model changes

Only these, all in phase 1 so that the CloudKit production schema is redeployed once:
- a new type `Profile`: `givenName`, `onboardedAt`, `modifiedAt`;
- in `WorkRecord`: `masterpieceAt`, `toListenAddedAt` and `discoveredAt`.

`discoveredAt` (Elie, 2026-12-23) is the moment the work becomes discovered. It is cleared when the discovery is removed and set again by a later discovery; editing a discovered work leaves it unchanged. Existing records fall back to their discovery date when they have one (the start of that local day), otherwise to `createdAt`. When records are merged, the earliest `discoveredAt` is kept. Recent Discoveries on Home and the Date added sort of All Discoveries use it.

Every field is optional, as CloudKit requires. The daily painting needs no stored data.

## Implementation rules proposed by Claude, not decided by Elie

- Movement numerals: the column of Roman numerals takes the number already present in the source title ("I. Adagio – Moderato", or "1. Allegro" shown as I, Elie 2026-12-23); no number is invented for acts, numbers or untitled parts, which then show their title alone.
- A discovered work's page keeps a To Listen bookmark next to Edit, since the existing rule allows adding a discovered work back.
- Given name and surname are split as `complete_name` minus the short `name`, only when `name` ends `complete_name` after a space; otherwise the complete name is shown in one piece (8 composers: 5 whose short name is not a suffix, such as "Bach, J.C.", and Pérotin, Léonin and Camargo Guarnieri, whose two names are the same).
- Portraits: centre-top crop; a placeholder that keeps the name and dates when the image is missing or offline. The images are cached on the device (`Caches/Portraits`, named after the last component of the Open Opus URL); only an image answered with status 200 is stored.
- Merging the other new dates: `toListenAddedAt` keeps the earliest date among the records that are in To Listen; `masterpieceAt` comes from the record whose rating is kept, and is cleared when the kept rating is not Masterpiece.
- Phase 1a details: when one of the merged records in a state has no stored date (a record written by build 0.1), the merged `discoveredAt` or `toListenAddedAt` stays empty and the fallback applies, so a legacy record's older date is never hidden by a newer stored one. `masterpieceAt` is set when a work is first discovered as a Masterpiece or when its rating becomes Masterpiece, kept while it stays Masterpiece, and falls back to `createdAt` for existing records. The profile merge keeps the most recently modified given name and the earliest `onboardedAt`; marking the welcome as done does not count as a modification of the name.
- Title split: the reference is removed from the end of the title (`", Op. 85"`) and then the key (`" in E minor"`) only when they match the catalogue's fields exactly; `op.` and `no.` are capitalised; a key or a reference that stays inside the title is not repeated below it. Titles that do not match are shown whole.
- Phase 1b details: Home lists the ten most recently added discoveries; the band compacts over the first 60 pt of scroll. The Add sheet's search is a plain text field styled as the mock-ups, focused when the sheet opens; a result shows its title with the key when the key was split, then the composer's full name and the reference. The movement numeral is read from a leading Roman numeral followed by a full stop ("I. Allegro", 11,523 of the 20,849 movements) or, as decided by Elie on 2026-12-23, from a leading Arabic number followed by a full stop, written as the same Roman numeral ("1. Allegro vivace" shows I, 536 movements); titles without a leading number are shown whole with no numeral. Favourite movements chosen in the sheet are saved with the discovery, in one write. A failed save keeps the sheet and the entry open with an alert. Removal from Edit Discovery closes the sheet. The To Listen bookmark of the day's card uses the system bookmark symbol, filled when the work is in the list; a discovered daily work shows the discovered dot instead.
- Phase 2 details:
  - Home (view 17): the empty-state painting keeps its natural height when the screen allows; otherwise it shrinks so that "Add your first discovery" stays above the tab bar, and it is hidden below 56 pt; on screens shorter than 560 pt the day's title is set smaller. Checked on 375 x 667, 375 x 812 and 402 x 874 pt.
  - Composers: the era menu lists the eras in the order of their earliest birth year; the alphabetical index lists the initials present (accents folded), marks the letter of the first visible composer and is hidden while searching; the search is the catalogue's composer search (accents and name variants), up to 60 results; switching between gallery and list keeps the search, the era and the first visible composer.
  - Composer page: the biography sits beside the portrait, nine lines with More and Less; its source link reads "Wikipedia contributors, CC BY-SA 4.0" and opens the Wikipedia revision. The counter counts the discovered works among the composer's catalogue works, opens My Discoveries and is inactive at zero. Essential Works are listed in catalogue order with the Masterpiece mark or the discovered dot; the 16 composers without one show "Works" and the All Works link alone. The search icon of view 06 is not built.
  - All Works: genres in alphabetical order with their counts; a genre opens its works from A to Z; A–Z sorts on the displayed title. My Discoveries: By Date sorts on the discovery day, newest first, in year sections, then on `discoveredAt`; undated works come last under "Undated"; A–Z sorts on the displayed title; only the Masterpiece rating is marked.
  - Work page: the composition date shows years only ("1937-04" to "1937-07" gives 1937, 1798 to 1822 gives 1798–1822); the subtitle and the key are in italics, the reference in roman, with a rule only between present items; a redirected work keeps its link to the entry it was merged into. Spotify and YouTube search the composer's full name followed by the catalogue title.
  - Titles, names and bylines are never truncated: they wrap, or a smaller size is chosen when the line is too narrow. Checked at 375, 402 and 440 pt. Back buttons are the iOS 26 system ones.
  - Selecting the Add tab lets the tab view select it, opens the sheet and returns to the previous tab on the next turn: keeping the selection unchanged left the previous stack without its environment, and the first page pushed on it then crashed or lost its bar inset. Pushed pages receive the app services explicitly. In debug builds, the `-phony-tab` launch argument opens a given tab, for captures.
- Phase 3 details:
  - Catalogue (views 04 and 24): the search field and the filters are criteria; submitting the search or "Open the Catalogue" opens the results. A filter row without selection shows the three values with the most works as examples (eras in chronological order, composers by short name); a row with a selection shows it in italics after a dotted leader, with a cross that clears it. A family opens a list of its values with their number of works in the whole catalogue and a check mark; several values can be chosen; Form, Instrument and Composer have a search field. Values of one family are united, families are intersected. Reset appears once anything differs from the initial state and also restores All and By Composer.
  - Results (view 25): "Filters (n)" counts the families in use and returns to the filter screen, which keeps everything. Without a search, By Composer lists the composers in alphabetical order of name, with their works by displayed title; with a search, composers come in the order of their best-ranked work and works keep the search ranking. By Title is always alphabetical and shows the composer above each title. A discovered work shows the discovered dot, or the Masterpiece mark when so rated. The natural title needs exactly one form (a countable one), at most one instrument and at most one era, and no search, genre or composer; otherwise the title is "Catalogue" and a line gives the criteria. A line under the title gives the number of works. The empty state offers "Review the filters". The search icon of view 25 is not built.
  - Alphabetical orders (All Works, the Catalogue, My Discoveries) compare the displayed title with case and accents folded and numbers read by value ("No. 2" before "No. 10"), which keeps 25,150 titles quick to sort.
- Daily painting: the 24 paintings are shown in a shuffled order that is the same on every device, each once per 24-day cycle, never the same painting two days running across cycles.

## Phases

Estimates are Claude's working hours, including the simulator test runs.

| Phase | Content | Estimate |
|---|---|---|
| 1a | Colours, fonts, masthead, shared components; the model changes with their merge rules and tests; the tested pure functions (score colour, title split, daily painting); tab bar with Add as an action; forced light mode and portrait lock | ~5 h |
| 1b | Home; the whole Add sheet (search, New Discovery, Edit Discovery, removal) | ~4 h |
| 2 | Composers (gallery, list, index, eras), portrait cache, composer page, All Works, My Discoveries, work page (three states), Spotify and YouTube links | ~6 h |
| 3 | Catalogue: filters, discovered status, results by composer or title, natural title or "Catalogue", empty state | ~5 h |
| 4 | Library (frame, first name, Top 4 sheet), Masterpieces, To Listen, All Discoveries, Journal and the day's programme | ~7 h |
| 5 | Statistics | ~4 h |
| 6 | First-launch welcome, icon, launch screen, About, version bump, schema redeployment request, TestFlight preparation | ~4 h |

Comparison with the mock-ups (Elie, 2026-12-23): one pass per screen, then a report of the remaining differences. No pixel-perfect loop: Elie validates on the iPhone and what matters is corrected afterwards.

## Ideas not retained or to discuss again

- Dark mode (next update).
- Settings.
- Theme customisation.
- Composer lifespan timeline.
- "Pin to Library" (pin up to three works).
- Sorting the Catalogue by year.
- Enlarging the painting collection (see decision 2).
