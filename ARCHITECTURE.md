# Auslese — Architecture

On-device photo culling for Apple Photos (local + iCloud). macOS 27+. Nothing leaves the Mac.

## Layers

```
Auslese/
  App/             AusleseApp, AppModel (state + flow), AppSettings (UserDefaults), menu commands
  Core/            platform-agnostic: Foundation, CoreGraphics, Vision, Accelerate, SwiftData, OSLog
    Model/         value types and the PhotoSource protocol
    Analysis/      Analyzer (Vision + Accelerate), Pipeline (bounded concurrency)
    Grouping/      Grouper (feature-print clustering)
    Ranking/       Ranker, Preferences (learning)
    Layout/        Mosaic (photo layout math)
    Persistence/   Store (SwiftData)
    Logging/       Log (OSLog + rolling file)
  PhotoSources/    PhotoKit adapter (Apple Photos incl. iCloud); PreviewSource for previews;
                   MockSource, a drawn library with known groups for tools and screenshots
  UI/              SwiftUI views (macOS), one folder per feature
    Onboarding/  Review/  Confirm/  Settings/
    Developer/     Debug builds only: the Developer menu and window
    Components/    shared views, styles and labels
  Resources/       asset catalog, app icon, string catalogs
  Auslese.docc/    DocC catalog: start page, performance, calibration, screenshots
AusleseTests/      Swift Testing suites, one file per type under test
  Tooling/         measurement suites, run only through scripts/measure.sh
scripts/           lint, measure, profile, screenshots
```

No PhotoKit and no AppKit/UIKit in `Core/`, so it can move into a shared package for a future iOS
app. Every view file ends with `#Preview`s fed by `AppModel.preview()`, which shows `PreviewSource`'s
synthetic photos without touching Photos or disk.

Dependencies point inward only: `UI → App → Core ← PhotoSources`.
Core never imports a source; the app hands it `any PhotoSource`.

## Photo source abstraction

```swift
protocol PhotoSource: Sendable {
    func access() -> PhotoAccess                           // the source's own permission
    func requestAccess() async -> PhotoAccess
    func collections() async -> [PhotoCollection]          // albums, smart albums
    func assets(in: ScanScope) async -> [PhotoAsset]       // metadata only, no pixels
    func image(for: id, maxPixel:, allowNetwork:, progress:) async -> ImageLoad
    func fileSizes(for: [id]) async -> [id: Int64]
    func existing(_ ids: [String]) async -> Set<String>    // so caches can forget the rest
    func remove(_ ids: [String]) async throws              // recoverable removal
    func collect(_ ids: [String], inAlbum: String) async throws  // or: into a review album
    func changes() -> AsyncStream<Void>                    // library changed
}
enum ImageLoad { case image(CGImage), inCloud, failed, cancelled }
```

`remove` and `collect` throw `CancellationError` when the user declines the source's own
confirmation, so the app never needs to know which framework sits behind a source.

`allowNetwork: false` never downloads; it reports `.inCloud` instead. That single switch is how
mixed libraries are handled:

1. Scan pass 1 analyzes everything already on the Mac (network off).
2. Pass 2 asks Photos for small iCloud previews of the rest (setting, on by default).
3. Review loads local first and only downloads what the user is looking at, with progress.

Scanning is continuous: the configuration (album, time range, grouping) is set in the last
onboarding step and later in Settings → Scanning, and is remembered; every
launch updates from the cache, and library changes trigger an incremental update that analyzes
new or edited photos and drops removed ones without disturbing the review. Photos that were
skipped (iCloud-only with downloads off) or failed wait for an edit, a new scan or the download
switch, not for every library change.

`Availability` (`local`, `iCloud`, `downloading(p)`, `failed`) is tracked per photo in the app
and shown as a quiet badge only when it is not local.

`MockSource` draws a library of any size: sessions at one place, moments with their own subjects,
shots with a little shake, light, white balance and blur, so every photo's moment is known; also chat
screenshots, copies, pages of text, exposure brackets and misfires. `-AusleseMock <count>`
runs the app on it with a separate `UserDefaults` suite (`AppModel.defaults`) and a fresh database
per launch; measuring, calibration, profiling and screenshots all use it and never touch Photos.

A camera-import source later implements the same protocol (scope = a mounted device, `remove`
= "don't import"), and the scan → group → rank → review pipeline stays unchanged.

## Data model

| Type | Meaning |
|---|---|
| `PhotoAsset` | id, dates, pixel size, burst id, favorite, screenshot, edited — what the source knows without pixels |
| `PhotoAnalysis` | L2-normalized Vision feature print, one small print per face (up to four) + `QualitySignals` |
| `QualitySignals` | sharpness, exposure, brightness, aesthetics and whether Vision calls it a utility shot, lens smudge, contrast, colorfulness, horizon tilt, framing, how much of the frame a document fills; the main person's face quality, sharpness and eyes, and everyone else's eyes and faces; smiles and how lively the liveliest face or pose is |
| `PhotoGroup` | id, kind (`GroupKind`: burst, near-duplicate, similar, copy, screenshot, document, bracket, misfire), date, ranked photos |
| `RankedPhoto` | score, standing (best / good / weaker, or misfire), human reasons, whether it is the group's fun shot |
| `Decision` | keep or delete per photo; `committed` once applied in Photos |
| `Preferences` | learned signal weights, grouping bias and how cautiously misfires are suggested |
| `Example` | one finished photo group as training data: features and feature prints per photo, what was kept, whether the user corrected the suggestion |
| `StyleModel` | the personal style: a direction in feature-print space, learned pairwise within groups |
| `Agreement` | how many of the latest finished photo groups kept exactly the suggestion |
| `Cleanup` | one confirmed cleanup: counts, bytes, agreement with the suggestion (statistics) |

## Pipeline

1. **Analyze** (`Analyzer`) — one 1024 px image per photo, one Vision pass (feature print,
   face landmarks, face capture quality, aesthetics, lens smudge, horizon, attention saliency, document
   segmentation) plus Laplacian sharpness, histogram exposure, brightness and RMS contrast via Accelerate
   and colorfulness on the small print copy. The main person is the most prominent face (largest, discounted by distance from
   the middle); everyone else is measured separately, so learning finds out how much they matter.
   Smiles and open mouths come from the lip landmarks measured against the eye axis (Vision has no smile
   detector); photos with faces also get a body-pose pass, so raised arms count as lively.
   Framing scores how close the main face, or else the most salient object, sits to a thirds or
   golden-section crossing. Cached in SwiftData keyed by asset id + modification date.
2. **Group** (`Grouper`) — photos sorted by time; each is compared with neighbors inside a time
   window. Linked when feature-print distance is below the mode threshold (strict / balanced /
   aggressive), relaxed for shots with the same people (new pose) and for shots seconds apart
   (a shaky frame still joins its siblings). The print is computed
   on a 128 px copy, which measured far more tolerant of blur without merging different scenes.
   Shots with people link only to shots with the same people: the same face count, and every face
   print (a 32 px crop around the face) close to one of the other shot's, so a party in one spot
   splits by who is in the picture. Vision has no face identity; the crop stands in for it.
   Burst ids always link. Photos closer than the near-duplicate distance (0.25) link however far
   apart in time, so re-imported, exported or messaged copies meet their original: every photo not
   searched before is compared with all as tiled matrix products (`Grouper.Copies`, kept per launch).
   Screenshots and documents link only among themselves, only as near-copies (0.12) and minutes apart:
   at 128 px one chat or page of text looks like the next. Union-find gives groups of any size.
   Each group then gets a kind (`Grouper.kind(of:)`), and the kind decides what counts in it
   (`GroupKind.weights`): screenshots keep the newest, documents the shot where the page is largest and
   sharpest, an exposure bracket (shots seconds apart whose brightness steps) the best-exposed or all of
   them, copies the original; bursts, near-duplicates and similar shots use what was learned.
   **Misfires** (`Misfire`) are judged on their own: a blank frame (nearly black or white, no contrast)
   or a single shot blurred throughout that Vision also finds unappealing, never a favorite, an edited
   photo, a screenshot, a document or a photo with a face. Blank frames join no group; misfires come
   in a group per day that suggests deleting them all. Each one kept makes the limits stricter.
3. **Rank** (`Ranker`) — signals are normalized *within the group*, weighted by learned
   preferences. Output is ordinal (Best / Good / Weaker) plus reasons such as
   "Sharper face · Eyes open". No percentages. A `Reason` names a signal and whether it is a
   strength or a weakness; the UI words it (`Labels.swift`), so Core needs no string catalog.
   The liveliest other photo (a laugh, a face pulled, arms up) is marked as the fun shot when it is
   clearly livelier than the best and not clearly blurrier; Settings decide whether it stays too.
4. **Review** — the best photo is pre-selected to keep, others to delete (Settings: also keep every
   "Good" photo; always keep favorites; keep a whole bracket), misfires all to delete. Keyboard-first.
5. **Confirm** — one sheet lists everything to remove and the space it frees, then moves the
   photos to Photos' Recently Deleted (30 days, synced with iCloud Photos). Settings → General can
   send them to a review album ("Sorted Out by Auslese") instead; they stay in the library until the
   user deletes them in Photos.

## Learning

Every committed photo group (burst, near-duplicate, similar: `GroupKind.teaches`) is stored as an
`Example` (the newest 2000 are kept): the ranking features and feature print of each photo, what was
kept, and whether the user changed the suggestion. Keeping a copy, a screenshot or a document says
nothing about taste in photos. After each confirmation, and once per launch, one pairwise logistic
(Bradley–Terry) regression (`Preferences.fit`, `Pairwise.fit`) is refit in the background on all of
them: each kept photo should outscore each deleted one of its group. Each group counts once however
many pairs it has, a corrected one twice (it says more than an accepted suggestion; measured: +4 points with a clear taste).

- **Signal weights**: one per named signal, pulled toward the defaults with the weight of about two
  groups and kept within 0…4, so a few odd groups can't dominate. They stay explainable: Settings
  shows what was learned in words ("Matters more to you"), and a reason whose signal learning made
  matter more is tinted in the brand color and explains itself ("Ranked first because “Eyes open”
  matters more to you", as tooltip and for VoiceOver).
- **Personal style** (`StyleModel`): once 8 groups had a choice, the same regression also learns a
  direction in feature-print space, pulled toward nothing. Fitted on *differences* within a group, it
  learns what sets the kept shot apart from its siblings beyond the named signals, not which scenes
  get kept, so it carries over to scenes never reviewed. A photo's style score is its print along that
  direction (log-odds); when it decides the order, "Your style" is the best photo's first reason.

`scripts/measure.sh learn` checks this on the mock library: a made-up user keeps the warmest sharp
shot of every group, a look no named signal measures (`MockSource.warmth`). Settings → Learning
shows the same in the user's own numbers: how many of the last 50 photo groups kept exactly the
suggestion, and the 50 before.

Groups where everything was kept nudge the grouping threshold tighter; groups with deletions nudge it
looser (`Preferences.learn`). A kept misfire makes misfires stricter, deleting a whole day of them eases
back (`Preferences.learn(misfires:)`). Ranking is learned only: there are no manual weights to set.

Decisions are persisted per photo. A group is only suggested again if it contains a photo
without a decision.

## Persistence

| What | Where | Why |
|---|---|---|
| Settings (scan scope, grouping, toggles) | `UserDefaults` | small user preferences |
| Review decisions, learned weights, training examples, cleanup history | SwiftData `Library.store` in Application Support | can't be recomputed |
| Analysis cache (feature print + signals) | SwiftData `Cache.store` in Caches | recomputable; no backups, may be purged |
| Logs | `~/Library/Logs/Auslese/` | rolling text file for bug reports |
| Test-run choices (Debug only) | `Choices.jsonl` next to `Library.store` | real choices for tuning the ranking offline |

All paths are inside the app's sandbox container. There are no accounts, keys or secrets, so nothing
goes to the Keychain. `Store` is a `@ModelActor`, so SwiftData work stays off the main actor and the
rest of the app only sees value types. The models are versioned (`SchemaV1`, `StoreMigrations`):
a change SwiftData can't migrate by itself adds a schema version and a migration stage. A changed
`Analyzer.version` drops the whole cache at launch;
a changed modification date re-analyzes one photo. Once per launch, cached analyses of photos that
left the library (deleted, or outside a limited Photos selection) are pruned.

## Localization

English, German, French and Spanish live in `Resources/Localizable.xcstrings` under general keys
such as `confirm.title.delete`; English is one of the languages there, not the key. Every key is
added by hand (extraction state "manual"), so Xcode generates a `LocalizedStringResource` symbol
for it: `Text(.confirmTitleDelete(count: n))`. Argument labels come from the names in the English
value (`%(count)lld`); plurals are catalog variations. Code passes `LocalizedStringResource`
around and resolves it with `String(localized:)` only where a `String` is needed, e.g. for
`%@` arguments. `InfoPlist.xcstrings` translates the Photos permission prompt.

## Measuring

`Log.signposter` marks Update, Image, Analyze, Copies, Group, Style and Rank as Points of Interest
intervals, so `scripts/profile.sh` shows where a scan of the mock library spends its time. `scripts/measure.sh`
times grouping, ranking and the store on synthetic feature prints (`load`), a full scan of the mock
library (`scan`), and scores grouping against its known moments (`calibrate`). The DocC articles
explain them and record the current baseline.

A Debug build launched with `-AusleseTestRun YES` is a test run on a real library: confirming moves no
photo anywhere, marks the choices done as usual, and appends each finished group of every kind as one
`Choice` per line to `Choices.jsonl` next to `Library.store`, kept as it was computed: its identifier, kind,
grouping mode and bias, and per photo the `PhotoAsset` (identifier, dates, burst), the raw signals, the
feature and face prints, what the ranker gave it and what was suggested and kept. Ranking a `Choice`'s
`members` again reproduces the order shown, so grouping and ranking can be tuned on real choices without
touching Photos; the identifiers let a tool look at a photo again. Release builds ignore the flag. To review the same photos again afterwards,
forget the history in Settings → Advanced.

Debug builds also have a Developer menu: the test run as a switch (saved per environment, so a mock run
never changes the real one), a Developer window next to the main one with what the app knows right now
(scan, groups per kind, decisions, learned weights against their priors, the test run's agreement with
the suggestion, the current group's scores and reasons), and actions for bug fixing: reveal the library
and the log file, copy the current group with its raw signals as JSON, rescan, re-analyze every photo.

## Future steps (not built)

The flow is one step today (Scan & Review from Photos). The guided flow
Import from Camera → Cull → Add to Photos becomes a second `PhotoSource` plus a step
container around the existing review UI.
