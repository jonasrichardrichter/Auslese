# App Store Screenshots

Capture screenshots in every language at the size App Store Connect expects.

## Overview

`scripts/screenshots.sh [languages…]` builds a Release app and walks through each language
(English, German, French and Spanish by default). For each language it launches Auslese with
`-AppleLanguages` and `-AusleseScreenshots YES`, which opens a fresh window of a fixed size, then waits
while you set up a screen. Return captures the frontmost Auslese window, including Settings and
About, and centers it on an opaque 2880 × 1800 indigo canvas in `Screenshots/<language>/`.

### Before you start

- Make an album in Photos with photos you may publish, and pick it in Settings → Scanning so the
  screenshots show only those.
- Allow screen recording for your terminal when macOS asks.

### Suggested screens

1. The review grid of a burst, with the best photo and its reasons.
2. Compare, side by side.
3. Inspect, full window.
4. The confirmation sheet.
5. Settings → Priorities.
6. Onboarding's welcome page.
