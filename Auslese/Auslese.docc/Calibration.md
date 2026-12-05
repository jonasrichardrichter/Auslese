# Calibration

Tune grouping thresholds on photos you labeled yourself.

## Overview

``Grouper/parameters(_:)`` sets a feature-print distance threshold and a time window for each
``GroupingMode``. The defaults come from synthetic edits; real libraries decide the final values.

### Label photos in Photos

1. Pick a few real days of your library, ideally with bursts, people and travel.
2. Put every photo of those days into albums whose names start with `Calibration:`, one album per
   set of shots that belong together, for example `Calibration: Beach sunset`.
3. Put photos that stand alone into one album named `Calibration: Singles`.

Every photo of the chosen days needs a label: a photo left out cannot count against a wrong group.

### Run

```sh
scripts/measure.sh calibrate
```

The test analyzes the labeled photos like a scan (iCloud originals download as small previews),
groups them with every mode and with bias from −0.2 to +0.2 around each threshold, and prints
pairwise precision, recall and F1. The CSV is also attached to `build/CalibrationTests.xcresult`.

### Apply the result

- Precision is how many pairs Auslese grouped that you grouped too: low precision means groups
  that mix different moments.
- Recall is how many of your pairs Auslese found: low recall means missed groups.

For each mode take the bias with the best F1 (strict may favor precision, aggressive recall), add it
to the threshold in ``Grouper/parameters(_:)``, and rerun the tests.
