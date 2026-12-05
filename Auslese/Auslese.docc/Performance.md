# Performance

Measure scan time, memory and frame rate, and know the numbers to beat.

## Overview

Auslese targets 120 fps in every animation and no visible delay in daily use, on libraries of
50 000 photos and more. Two tools measure it:

- `scripts/measure.sh load [count]` builds a synthetic library (768-float feature prints, sessions of
  one to eight shots) and times grouping, ranking and the store in a Release build.
- `scripts/profile.sh scan|hitches|swiftui [seconds]` launches a Release build under Instruments and
  prints a summary. `scan` adds Auslese's signposts and the hang report; `hitches` records Animation
  Hitches while you review; `swiftui` shows which views update.

### Signposts

``Log/signposter`` writes Points of Interest intervals:

| Interval | Covers |
|---|---|
| Update | one pass over the library: read, cache lookup, analysis, regrouping |
| Image | loading one photo from Photos (from disk or iCloud) |
| Analyze | Vision analysis of one photo |
| Group | clustering all analyzed photos |
| Rank | ranking every group |

During a scan, groups are rebuilt every three seconds, so Group plus Rank must stay well below that.

### Baseline

Synthetic, 50 000 photos, Release build on a MacBook Air with M1 (December 2026):

| Step | Time |
|---|---|
| Group (strict, balanced, aggressive) | 30–42 ms |
| Rank all groups (8 500–9 700, by mode) | 0.67 s |
| Save 50 000 analyses one by one | 25.5 s (0.5 ms each) |
| Load all analyses at launch | 1.0 s |
| Read analyzed IDs for pruning | 0.4 s |

Feature prints take 147 MB in memory; the cache store takes 217 MB on disk; the test process peaked
at 660 MB. Real scan time is dominated by Image and Analyze; measure it with `scripts/profile.sh scan`
on a real library, starting from an empty cache.

### Reading a hitches trace

Open the trace in Instruments and look at the Hitches track while scrolling the grid, switching
groups with the arrow keys, flipping Keep and Delete and opening Inspect. Any hitch is a bug: find the
main-thread work in the same time range with the Time Profiler.
