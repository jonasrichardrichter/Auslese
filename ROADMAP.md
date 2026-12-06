# Auslese Roadmap

Principles that don't change: on-device only, nothing deleted without a final confirmation,
calm native UI, keyboard first.

## 1.0: Scan & Review from Apple Photos

### Done

- [x] Scan the whole library, albums, smart albums or a date range, including iCloud Photos
- [x] Vision analysis: feature prints, faces, eyes, sharpness, exposure, aesthetics, lens smudge
- [x] Grouping with strict / balanced / aggressive modes, bursts, same-moment and same-people rules
- [x] Ranking with ordinal standings and plain-language reasons
- [x] Learning from finished groups (signal weights and grouping strictness)
- [x] Grid, compare and full-window inspection; keyboard control everywhere; undo
- [x] Confirmation sheet, then Photos' Recently Deleted
- [x] Onboarding, app icon with dark, clear and tinted variants

### Hardening

- [x] Calibrate grouping thresholds on a library with known groups (`MockSource`: strict F1 0.995, thresholds unchanged) — `scripts/measure.sh calibrate`
- [x] Cancel image requests for tiles that scroll away
- [x] React to Photos library changes live (`PHPhotoLibraryChangeObserver`)
- [x] Prune cached analyses of photos that no longer exist
- [x] Measure and tune a 50 000-photo library (memory, scan time, regroup time) on `MockSource`: 14.5 min first scan on M1, regroup 0.4 s off the main actor, 1 GB peak — `scripts/measure.sh scan|load`
- [x] Public file sizes if PhotoKit ever offers them (today: guarded undocumented key)
- [x] VoiceOver pass: describe photos by rank, verdict and reasons
- [x] German, French, Spanish localization (String Catalog)
- [x] Logging to console and file, with export option
- [ ] UI Screenshots for App Store — tool: `scripts/screenshots.sh` (mock library, needs someone to set up each screen)
- [x] Improved settings in style of Apple and better customazation options
- [x] Vivid "About the App" Screen
- [x] Get Design lovely with great useful animations, small interactions for better ux (like hovering over discarded picture to see it in normal color, just after some miliseconds so it is intentional from user)
- [x] README.md for public GitHub repo with header and shields
- [x] Good, scalable, iOS/Swift-like repo structure and architecture, with Xcode Copyright headers and Previews for every view
- [x] Useful developer documentation
- [x] SwiftLint, SwiftFormat (the included in the toolchain)  setup
- [ ] Get Performance great, 120fps target for all animations, no delays in daily operation — tools: `scripts/profile.sh hitches|swiftui` (mock library, needs someone to review while it records)
- [x] Get all APIs used to their most modern form, use macOS 27 features if useful
- [x] Add a AGENTS.md with project specifics and general advice for coding agents
- [x] Check wheter our data is stored correctly, e.g. UserDefaults for preferences, Keys/Secrets in Keychain, Cache/other in SwiftData

### Smarter review

- [x] Synchronized zoom and pan in compare
- [x] "Hide reviewed groups" filter and a "Needs a look" view for close calls
- [x] Global near-duplicate pass across the whole timeline (re-imported or exported copies)
- [x] Per-person preferences: learn which faces matter most to you (main person vs. everyone else; Vision has no face identity)
- [x] Explain learned ranking in place ("Ranked first because you usually prefer open eyes")
- [x] Optional review album instead of Recently Deleted, for people who want a staging area
- [x] Improve scoring algorithm by examinig other factors like contrast, etc. which learns from user prefrences ("Personal Style") and also technical parameters like horizon, golden cut, etc.
- [x] Improve the learning algorithm to make it more like machine learning, e.g. with CoreML
- [x] Prepare Statistics UI with collecting statistics data but no UI

### Clearer reasons, smarter learning, more kinds of groups

Concepts: `docs/konzept-lernen-2026-12-06.md`, `docs/konzept-gruppenarten-2026-12-06.md`.

- [x] Clearer reasons: one per family, the signal's own symbol colored by which way it counts, learned ones in the brand color, no contradiction on the fun shot
- [x] Screenshots group only with near-copies of the same screen (measured: different chats of one app no longer join)
- [x] Group kinds decide what counts: series without a burst id, copies (keep the original), screenshots (keep the newest); only photo groups teach the ranking
- [x] The personal style learned together with the weights from what sets kept shots apart within their group, so it carries over to new scenes (measured on a hidden taste: 69 % of groups ranked right, 57 % before); corrected groups count double; Settings → Learning shows how often the suggestion was kept
- [x] Documents (the page easiest to read; pages join only by the words Vision reads), exposure brackets (keep all or the best-exposed) and misfires (pocket shots, blown-out and blurred frames, collected per day) as kinds of their own, with settings and onboarding

### Tuning on a real library

- [x] Development test run (`-AusleseTestRun YES`, Debug only): confirming deletes nothing and records every finished group as computed, with photo identifiers, for tuning grouping and ranking offline
- [x] Developer menu and window (Debug only): test run switch, live data, the test run's agreement, reveal files, copy a group as JSON, rescan and re-analyze
- [ ] Replay the recorded choices and tune the ranking until at least 95 % of groups keep exactly the suggestion

### Other QoL improvements

- [ ] Convert old photos taken in jpeg or other to new heic (or other) if chosen optionally
- [ ] Consolidate meta data in groups, e.g. only one picture in the similiar shot has location data, give this location also to chosen ones
- [ ] Use Foundation Models to give users tips for better images
- [ ] Statistics UI
- [ ] Offer a general tool for libaray mangement with the tools for e.g. converting 

## 1.1: Import from Camera

A guided flow around the same review core:
**1. Import from camera → 2. Cull → 3. Add to Photos**

- [ ] `CameraSource`: a second `PhotoSource` built on ImageCaptureCore (USB cameras, SD cards)
- [ ] Analyze straight from the card, before anything lands in the library
- [ ] RAW + JPEG pairs treated as one photo
- [ ] Step container UI that hosts the existing review screens
- [ ] Add the keepers to Photos, optionally into a new album
- [ ] Offer to backup all the pictures to a SSD/Harddrive, with tagged ones that where chosen
- [ ] Offer the tagging also for old pictures so it finds them in iCloud and on Harddrive, tag them on hard drive, if chosen or not in group that is a seperate tag

## 2.0: Auslese for iPhone and iPad

- [ ] Move `Core/` into a Swift package shared by both apps
- [ ] Touch-first review: swipe to keep or delete, compare with a pinch
- [ ] Decisions and learning stay per device; nothing syncs through a server

### Vacation Mode

- [ ] Do good camera iPhone import with sync to mac to finish grouping and backup to hard drive
- [ ] Offer a "Daily" or per "Sight" mode so that users can see all pictures per day/sight so they can choose a nice collection, e.g. for faster photo book creation
- [ ] Export a vacation as album to iCloud or e.g. pdf or something

## Not planned

- Video compression
- Any cloud processing, accounts or tracking
