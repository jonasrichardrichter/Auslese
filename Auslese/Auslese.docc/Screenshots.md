# App Store Screenshots

Capture screenshots in every language at the size App Store Connect expects.

## Overview

`scripts/screenshots.sh [languages…]` builds a Release app and walks through each language
(English, German, French and Spanish by default). For each language it launches Auslese on 600
photos of ``MockSource`` with `-AppleLanguages` and `-AusleseScreenshots YES`, which opens a fresh
window of a fixed size, starting at onboarding. It then waits while you set up a screen. Return
captures the frontmost Auslese window, including Settings and About, and centers it on an opaque
2880 × 1800 indigo canvas in `Screenshots/<language>/`.

No real photo appears and Photos stays untouched: the mock library brings its own albums (Lisboa,
Dolomiti), settings and database. Allow screen recording for your terminal when macOS asks.

### Suggested screens

1. Onboarding's welcome page.
2. The review grid of a burst, with the best photo and its reasons.
3. Compare, side by side.
4. Inspect, full window.
5. The confirmation sheet.
6. Settings → Learning, with the personal style.
