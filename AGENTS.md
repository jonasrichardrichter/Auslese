# AGENTS.md

Auslese is a macOS 27 SwiftUI app that groups similar photos from Apple Photos, ranks them and
deletes the rest after confirmation. Start with [ARCHITECTURE.md](ARCHITECTURE.md) for layers and
data flow; [README.md](README.md) lists the scripts; [ROADMAP.md](ROADMAP.md) tracks the work.

## Build and verify

- Build and test: `xcodebuild test -scheme Auslese -destination 'platform=macOS'`. Tests use Swift
  Testing and run inside the sandboxed app, which skips `AppModel.start()` under tests, so a test
  gets its data from fixtures and a temporary `Store(directory:)`, never from the real library.
- A change is done when `scripts/lint.sh` is clean (run `--fix` first), the tests pass, and a
  Release build compiles (`-configuration Release`): previews are compiled in every configuration.
- Measurement suites (`CalibrationTests`, `LearningTests`, `LoadTests`, `ScanTests`) only run through
  `scripts/measure.sh`.
- Never run anything against the real Photos library: tools, measurements and manual app runs use
  `MockSource` (launch with `-AusleseMock <count>`), previews use `PreviewSource`.
- `-AusleseTestRun YES` (Debug builds only) deletes nothing on confirm and records each finished group to
  `Choices.jsonl` (`Store.choices()`): the user's real choices, for tuning the ranking. It never ships.

## Project file

`Auslese.xcodeproj/project.xcproj` is Xcode 27's text format with folder-synchronized targets: a
file added under `Auslese/` or `AusleseTests/` joins its target by itself. Build settings and the
SwiftLint script phase live in that file.

## Swift

- Swift 6 with main-actor default isolation and approachable concurrency. `Core/` types are
  `nonisolated`; CPU-heavy work is `@concurrent`; SwiftData work stays in the `Store` actor.
- `Core/` imports only platform-neutral frameworks (no PhotoKit, AppKit, UIKit) so it can move into a
  package for iOS. PhotoKit lives in `PhotoSources/`.
- Every Swift file starts with the copyright header Xcode generates (see any file), including
  `SPDX-License-Identifier: GPL-3.0-or-later`.
- Every view file ends with `#Preview`s fed by `AppModel.preview()` or `PreviewSource`.

## Strings

Every user-facing string is a symbol generated from `Auslese/Resources/Localizable.xcstrings`:
`Text(.confirmTitleDelete(count: n))`, `Button(.actionKeep) { … }`.

- New string: add a general key (`area.item`, e.g. `settings.general.footer`) to the catalog with
  `"extractionState": "manual"` and values for en, de, fr and es. Argument labels come from names
  in the English value: `%1$(count)lld`, `%2$(name)@`.
- `%@` arguments take `String`: resolve a `LocalizedStringResource` with `String(localized:)` first.
- Plurals are catalog variations and must show the number; a label without the number uses two
  keys (`…group_reviewed` / `…groups_reviewed`).
- Strings that are data stay `String`: album names, log messages, file names.
- The Developer menu and window (`UI/Developer/`, Debug builds only, wrapped in `#if DEBUG`) never ship:
  their words are English `Text(verbatim:)`, never in the catalog. `SWIFT_EMIT_LOC_STRINGS` would extract
  any other literal there.

## UI conventions

- Tint is the brand indigo: `.tint(Color.brand)` on controls that would otherwise turn system blue.
- Headlines use expanded width: `.font(.title2.weight(.bold).width(.expanded))`.
- Chips, badges and capsules are Liquid Glass (`.glassEffect`); vivid gradients belong to
  onboarding, Photos access and About only.
- Key hints (`KeyCap`) appear only in the review decision bar.
- Force dark content with `.environment(\.colorScheme, .dark)`.
- Motion respects `accessibilityReduceMotion`; VoiceOver reads photos via `spokenDescription`.

## Data and privacy

- Settings: `UserDefaults`. Decisions and learning: SwiftData in Application Support. Analysis
  cache: SwiftData in Caches; bump `Analyzer.version` when analysis output changes.
- `Signal`'s order is stored (learned weights, training examples): add signals at the end only.
- Photos leave the library only through `ConfirmView` → `AppModel.commit()` →
  `PhotoSource.remove`, which moves them to Recently Deleted (or `PhotoSource.collect`, which only
  adds them to the review album).
- Log with `Log.<category>`: counts, timings, settings and errors. Photo content, names, places
  and identifiers stay out of logs. Time hot paths with `Log.signposter` intervals.

## Commits

Conventional commits (`feat(scope):`, `fix(scope):`, `chore:`), one per logical step; check off the
matching ROADMAP item in the same commit.
