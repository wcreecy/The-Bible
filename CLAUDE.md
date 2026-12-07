# The Bible

An iOS/iPadOS Bible app (SwiftUI, SwiftData) with reading, study, notes, prayer, reading plans,
games, stats, and widgets. One developer; this page is for whoever works on it next, human or AI.
It covers what is costly to get wrong. Read the code for everything else.

**If a change makes anything here untrue, update this file in the same commit.** Before each
release, skim it for anything no longer true.

## Layout

| Path | What's there |
|---|---|
| `The Bible/` | Nearly all app code, by feature: `App`, `Bible`, `Study`, `WordStudy`, `Notes`, `Prayer`, `Plans`, `Games`, `Home`, `Stats`, `Sync`, `Settings`, `Widgets`, `Design`. Also the bundled JSON content (translations, game catalogs, reading plans). |
| `The Bible (iOS)/` | The app target's entry point (`The_Bible__iOS_App.swift`), entitlements, and the two bundled SQLite databases. |
| `The Bible Widgets/` | The widget extension. It also compiles a few files from `The Bible/` (listed in the target's membership exceptions in the project file). |
| `The Bible (iOS)Tests/`, `…UITests/` | Swift Testing unit tests; XCUITest UI tests. |
| `Scripts/` | Python pipeline that builds the bundled content. See `Scripts/README.md`. |
| `PerformanceBudgets.md` | Launch, navigation, and search time targets. |

Navigator organization: `App/` groups navigation, persistence, and developer tools; `Bible/`
groups reader, search, and verse sharing; `Games/` groups shared UI, stats, and support;
`Home/` groups layout and today's challenge. Unit tests are grouped by feature, with shared
helpers in `Support/`. Test resources stay at their existing paths for the content scripts.

Project conventions: Swift 5 language mode with main-actor default isolation; `@Observable`, no
Combine. Folders are synchronized with the Xcode project, so new files join the target automatically.

## Where things are defined once

- **`AppSchema`**: every SwiftData model. A new model also needs a decision in `AppBackup` and `AppDataEraser`.
- **`AppStorageKey`**: `UserDefaults` keys, shared with the widgets. Never change a released key's value without a migration; iCloud sync and the widgets read these names.
- **`AppIdentifiers`**: the iCloud container and app group IDs; must match both entitlements files.
- **`AppFeature`**: features opened from More › Explore the App and from Siri/Shortcuts (`BibleAppShortcuts`, max 10). Released raw values and Siri phrases are saved by people's shortcuts and spoken habits: add, never rename or remove. `ExploreView` repeats the phrases on its pages (`ExploreSection.siriPhrases` and each page's `siriPhrase`); change both together. `AppFeatureTests` checks them against the compiled shortcuts. Explore's checkmarks (`ExploreProgress`) are per-device and deliberately not synced.
- **Explore's feature descriptions**: `ExploreView` describes features in hand-written text (each page's summary and steps, and a Feature in Detail for Search, Bible Study, Notes, Saved Verses, Flashcards, Prayer List, Games, Back Up & Restore, and Verse Actions). `SettingsBackupView` repeats the backup explanation. When you change how one of these works or where it lives (a label, a menu, a setting, a limit), update its text in the same commit. `ExploreDetailTests` only checks that the example searches and study links still find something; it can't catch a sentence that's no longer true. Search examples live in `BibleSearchKind` and also fill the empty search screen.
- **`HomeCardID`**: the Home cards. Raw values are saved in people's Home layouts (and "My Layout"). A new card needs a decision in `HomeLayoutStore` ("Added cards"), or it appears on every existing Home; a retired card's raw value stops decoding, so give its place to a successor there ("Retired cards"). New installs start from `HomeLayoutPreset.welcome`.
- **`AppTips`**: every TipKit tip. A new tip conforms to `AppTip` (so Settings › Tips controls it) and joins `AppTips.all` (so resets reach it). A tip that defines its own `rules` must list `tipsEnabledRule` among them.
- **Game stats keys** are the exception: built from patterns in `GameStats*` and registered for sync in `iCloudSyncCoordinator+GameKeys.swift`. Change them together.

## Two kinds of sync

1. **SwiftData + CloudKit** (private database): notes, highlights, favorites, bookmarks, saved
   cross references, prayer lists and topics. If CloudKit can't open, the store falls back to
   local-only, then in-memory, and a banner says so.
2. **iCloud key-value store (KVS)**: settings and all stats (reading, prayer, study, games), hand-merged
   in `Sync/`. Reading and time stats use per-device records (`DeviceLedger.swift`).
   - Extend `MultiDeviceSyncTests` before changing sync behavior.
   - **Size budget:** synced data must stay under 512 KB, half of the KVS 1 MB limit. Any new per-day
     synced record needs a retention cutoff and a place in `TimeHistoryRetentionTests`. That's why prayer
     and study history keep 6 months, Daily WORD results (and so its calendar) 12, and reading 24.
   - **Key budget:** KVS also allows only 1,024 keys, and past that a new key fails silently while
     sync still reports success. Don't sync one key per mode, section, or difficulty; group them in one
     value. Every game's streaks, best scores, and best times sync together as `gameRecords_v1`
     (`iCloudSyncCoordinator+GameRecords.swift`); a new record joins `allPersistentStreakKeys` and needs
     no key of its own. Never publish a key for a value that's 0 everywhere. Older versions wrote each
     record as its own key; each launch merges and removes those (never in reply to an upload, or the two
     versions would keep undoing each other). Developer Tools › iCloud Sync shows the count by kind, and
     sync logs a warning above 768.
   - Devices on release N (8.8) still write the old shared stats keys and can never clear them, so newer
     builds keep a read-only merge of them (`mergeLedgerIncoming`). Remove it only once no device runs N.
   - The study timer was retired (every new timer is prayer), but keep `PrayerTimerKind.study` and its
     stats keys: older devices still record study timer time, and Stats shows it to people who have some.

## CloudKit environments

Xcode builds use CloudKit **Development**; TestFlight and App Store builds use **Production**.
SwiftData records never cross between them (KVS stats do). "One device doesn't sync" is usually
this, not a bug. **Before each release, deploy the CloudKit schema to Production** in the CloudKit
console whenever a model gained fields, or App Store users' sync breaks.

## Content databases: edit sources, not the database

- **`BibleInsights.sqlite`** is a pure build output of `Scripts/build_insights.py`. Edit the files in
  `Scripts/`, never the database. If someone edited it directly, run `export_book_content.py` and
  `export_insight_edits.py` first, or the build erases the edits. A passing `--check` isn't enough:
  read its per-table "+N −M rows" diff.
- **`OriginalWords.sqlite`: don't run a full rebuild.** About 5,100 dictionary entries were edited
  directly in the database and aren't in `Scripts/data/lexicon_edits.csv`. A full
  `build_original_words.py` run silently reverts them. Use the in-place options (`--kjv-only`,
  `import_lexicon_edits.py`), back up the database first, and diff the lexicon table afterward.
  Export those edits to the CSV before any full rebuild.
- STEPBible source data isn't in git (its licence); see `Scripts/data/README.md` for where to get it.
