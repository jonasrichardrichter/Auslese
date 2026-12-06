<p align="center">
  <img src="Auslese/Resources/Assets.xcassets/AppIconArtwork.imageset/AppIconArtwork.png" width="128" alt="Auslese app icon">
</p>

<h1 align="center">Auslese</h1>

<p align="center">
  <strong>Keep the best shot. Let go of the rest.</strong><br>
  A Mac app that finds similar photos in your Photos library, picks the best one and tells you why.
</p>

<p align="center">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-GPL--3.0--or--later-blue" alt="License: GPL-3.0-or-later"></a>
  <img src="https://img.shields.io/badge/macOS-27-black?logo=apple" alt="macOS 27">
  <img src="https://img.shields.io/badge/Swift-6-F05138?logo=swift&logoColor=white" alt="Swift 6">
  <img src="https://img.shields.io/badge/Xcode-27-147EFB?logo=xcode&logoColor=white" alt="Xcode 27">
  <img src="https://img.shields.io/badge/privacy-on--device-4F46E5" alt="Analyzed on device">
  <img src="https://img.shields.io/badge/languages-en%20%C2%B7%20de%20%C2%B7%20fr%20%C2%B7%20es-5C53F6" alt="English, German, French, Spanish">
</p>

---

## What it does

- **Groups similar shots**: bursts, near-duplicates and the same moment from a slightly different
  angle, as strictly or as generously as you like.
- **Picks the best one and says why**: sharper face, eyes open, better exposure. No percentages.
- **Learns what you like**: every group you finish shifts what matters next time.
- **Keyboard first**: K keeps, D deletes, Return moves on, arrows navigate, undo everywhere.
- **Nothing lost by accident**: you confirm every deletion, and Photos keeps deleted photos in
  Recently Deleted for 30 days.
- **Made for iCloud Photos**: analyzes iCloud-only photos from small previews if you allow it, and
  downloads full size only what you look at.

## Privacy

Everything is analyzed on your Mac with Vision. No uploads, no accounts, no tracking, no network
code of its own. Logs hold counts, timings and errors, never photos, names or places.

## Requirements

- macOS 27 or later
- Xcode 27 to build

## Getting started

```sh
git clone https://github.com/jonasrichardrichter/Auslese.git
open Auslese/Auslese.xcodeproj
```

Run the **Auslese** scheme. The app asks for access to Photos on first launch.

Tests use Swift Testing: ⌘U in Xcode, or

```sh
xcodebuild test -scheme Auslese -destination 'platform=macOS'
```

## Tools

| Script | What it does |
|---|---|
| `scripts/lint.sh [--fix]` | swift-format (from the toolchain) and SwiftLint, if installed |
| `scripts/measure.sh load [count]` | times grouping, ranking and the store on synthetic feature prints (default 50 000) |
| `scripts/measure.sh scan [count]` | analyzes, groups and ranks the drawn mock library (default 50 000 photos) |
| `scripts/measure.sh calibrate [count]` | scores grouping against the mock library's known moments |
| `scripts/measure.sh learn [count]` | learns a hidden taste on the mock library and reports how often Auslese's pick matches it |
| `scripts/profile.sh scan\|hitches\|swiftui` | records Auslese on the mock library with Instruments, summarizes signposts and hangs |
| `scripts/screenshots.sh` | walks through App Store screenshots in every language, on the mock library |

None of them touches your Photos library: they run on `MockSource`, drawn photos whose groups are
known. To try the app on it yourself, launch it with `-AusleseMock 2000`.

## Documentation

- [ARCHITECTURE.md](ARCHITECTURE.md): layers, data flow, persistence, localization
- [ROADMAP.md](ROADMAP.md): what is done and what comes next
- [Developer documentation](Auslese/Auslese.docc): DocC catalog; Product → Build Documentation in Xcode
- [AGENTS.md](AGENTS.md): conventions for coding agents (and humans in a hurry)

## Contributing

Issues and pull requests are welcome. Please run `scripts/lint.sh` and the tests before you open a
pull request, keep commits [conventional](https://www.conventionalcommits.org), and add a `#Preview`
to every new view.

## License

Copyright © 2026 Jonas Richard Richter.

Auslese is free software: you can redistribute it and/or modify it under the terms of the
[GNU General Public License](LICENSE) as published by the Free Software Foundation, either version 3
of the License, or (at your option) any later version.
