# Calibration

Score grouping thresholds against photos whose groups are known.

## Overview

``Grouper/parameters(_:)`` sets a feature-print distance threshold and a time window for each
``GroupingMode``. Calibration runs on ``MockSource``, never on Photos: every drawn photo knows the
moment it belongs to, so no one has to label anything.

### Run

```sh
scripts/measure.sh calibrate [count]
```

The test analyzes `count` mock photos (default 1000) like a scan does, groups them with every mode
and with bias from −0.2 to +0.2 around each threshold, and prints pairwise precision, recall and F1
against the known moments; then how close screenshots and pages come, which kind each group gets and
which photos count as misfires. The CSV is also attached to `build/CalibrationTests.xcresult`.

- Precision is how many pairs Auslese grouped that belong to one moment: low precision means groups
  that mix different moments.
- Recall is how many pairs of one moment Auslese found: low recall means missed groups.

### Result (December 2026, 1500 photos, 579 moments)

| Mode | Threshold | Precision | Recall | F1 |
|---|---|---|---|---|
| strict | 0.35 | 1.00 | 0.96 | 0.98 |
| balanced | 0.50 | 0.80 | 0.98 | 0.88 |
| aggressive | 0.65 | 0.18 | 0.98 | 0.30 |

Strict finds the moments almost exactly. Balanced and aggressive also join moments minutes apart at
the same place, which is what they are for, so their lower precision against single moments is
expected. The thresholds stay as they are: drawn photos have less texture than real ones, so
tuning them further on the mock would fit the drawing, not the camera.

The same run checks the other kinds and their safeguards:

- **Kinds**: every group that is one moment gets its kind (brackets 18 of 18, series 20 of 20, copies
  6 of 6, documents 21 of 21, screenshots 69 of 69).
- **Screenshots**: different screens of one app are 0.16 to 0.54 apart (median 0.25), so the photo
  thresholds would join nearly all of them; at ``Grouper/screenshotLimit`` (0.12) none join and 122 of
  147 shots of one screen do.
- **Documents**: 72 of 72 drawn pages are found, no other photo is taken for one. Shots of one page
  (0.11 to 0.55 apart) and different pages (0.13 to 0.62) look alike to a print, so pages link only by
  the words Vision reads on them or as near-copies. Vision reads 10 words or more on 62 of 72 pages; shots
  of one page share a median of all their words, different pages 0.3 at most, so ``Grouper/documentText``
  (0.6) lies between them.
- **Misfires**: all 50 drawn misfires are found (pocket shots, blown-out and blurred frames) and none of
  the 1450 other photos, shaken ones included.

### When to change a threshold

Change ``Grouper/parameters(_:)`` when ``MockSource`` learns something real photos do, for example
a new kind of near-duplicate, and the table shows a clear gain; then rerun the tests.
