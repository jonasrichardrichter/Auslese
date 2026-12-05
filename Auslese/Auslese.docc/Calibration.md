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
against the known moments. The CSV is also attached to `build/CalibrationTests.xcresult`.

- Precision is how many pairs Auslese grouped that belong to one moment: low precision means groups
  that mix different moments.
- Recall is how many pairs of one moment Auslese found: low recall means missed groups.

### Result (December 2026, 1000 photos, 298 moments)

| Mode | Threshold | Precision | Recall | F1 |
|---|---|---|---|---|
| strict | 0.35 | 1.00 | 0.99 | 0.995 |
| balanced | 0.50 | 0.88 | 1.00 | 0.94 |
| aggressive | 0.65 | 0.31 | 1.00 | 0.47 |

Strict finds the moments almost exactly. Balanced and aggressive also join moments minutes apart at
the same place, which is what they are for, so their lower precision against single moments is
expected. The thresholds stay as they are: drawn photos have less texture than real ones, so
tuning them further on the mock would fit the drawing, not the camera.

### When to change a threshold

Change ``Grouper/parameters(_:)`` when ``MockSource`` learns something real photos do, for example
a new kind of near-duplicate, and the table shows a clear gain; then rerun the tests.
