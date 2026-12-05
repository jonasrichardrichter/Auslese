# Auslese Roadmap

Principles that don't change: on-device only, nothing deleted without a final confirmation,
calm native UI, keyboard first.

## ✅ 1.0: Scan & Review from Apple Photos

- Scan the whole library, albums, smart albums or a date range, including iCloud Photos
- Vision analysis: feature prints, faces, eyes, sharpness, exposure, aesthetics, lens smudge
- Grouping with strict / balanced / aggressive modes, bursts, same-moment and same-people rules
- Ranking with ordinal standings and plain-language reasons
- Learning from finished groups (signal weights and grouping strictness)
- Grid, compare and full-window inspection; menu-bar shortcuts; undo
- Confirmation sheet, then Photos' Recently Deleted
- Onboarding, app icon with dark, clear and tinted variants

## 1.1: Hardening

- [ ] Calibrate grouping thresholds on labeled real libraries (today: synthetic edits)
- [ ] Cancel image requests for tiles that scroll away
- [ ] React to Photos library changes during review (`PHPhotoLibraryChangeObserver`)
- [ ] Prune cached analyses of photos that no longer exist
- [ ] Measure and tune a 50 000-photo library (memory, scan time, regroup time)
- [ ] Public file sizes if PhotoKit ever offers them (today: guarded undocumented key)
- [ ] VoiceOver pass: describe photos by rank, verdict and reasons
- [ ] German localization (String Catalog)

## 1.2: Smarter review

- [ ] Synchronized zoom and pan in compare
- [ ] "Hide reviewed groups" filter and a "Needs a look" view for close calls
- [ ] Global near-duplicate pass across the whole timeline (re-imported or exported copies)
- [ ] Per-person preferences: learn which faces matter most to you
- [ ] Explain learned ranking in place ("Ranked first because you usually prefer open eyes")
- [ ] Optional review album instead of Recently Deleted, for people who want a staging area

## 2.0: Import from Camera

A guided flow around the same review core:
**1. Import from camera → 2. Cull → 3. Add to Photos**

- [ ] `CameraSource`: a second `PhotoSource` built on ImageCaptureCore (USB cameras, SD cards)
- [ ] Analyze straight from the card, before anything lands in the library
- [ ] RAW + JPEG pairs treated as one photo
- [ ] Step container UI that hosts the existing review screens
- [ ] Add the keepers to Photos, optionally into a new album

## 3.0: Auslese for iPhone and iPad

- [ ] Move `Core/` into a Swift package shared by both apps
- [ ] Touch-first review: swipe to keep or delete, compare with a pinch
- [ ] Decisions and learning stay per device; nothing syncs through a server

## Not planned

- Video compression
- Any cloud processing, accounts or tracking
