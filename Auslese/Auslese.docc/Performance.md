# Performance

Measure scan time, memory and frame rate, and know the numbers to beat.

## Overview

Auslese targets 120 fps in every animation and no visible delay in daily use, on libraries of
50 000 photos and more. These tools measure it, all in Release builds and all on ``MockSource``, so
Photos is never touched:

- `scripts/measure.sh scan [count]` analyzes a drawn library with Vision, saves it like a scan does,
  then groups and ranks it.
- `scripts/measure.sh load [count]` skips Vision: random 768-float feature prints in sessions of one
  to eight shots, to time grouping, ranking and the store quickly.
- `scripts/profile.sh scan|hitches|swiftui [seconds] [photos]` launches the app on the mock library
  under Instruments and prints a summary. `scan` adds Auslese's signposts and the hang report;
  `hitches` records Animation Hitches while you review; `swiftui` shows which views update.

### Signposts

``Log/signposter`` writes Points of Interest intervals:

| Interval | Covers |
|---|---|
| Update | one pass over the library: read, cache lookup, analysis, regrouping |
| Image | loading one photo from its source (Photos from disk or iCloud; the mock draws it) |
| Analyze | Vision analysis of one photo |
| Copies | searching photos not seen before for copies across the whole timeline |
| Group | clustering all analyzed photos |
| Style | scoring photos with the personal-style network, after it was (re)trained |
| Rank | ranking every group |

During a scan, groups are rebuilt every three seconds, so Group plus Rank must stay well below that.

### Baseline

50 000 photos, Release build on a MacBook Air with M1 (December 2026).

`scripts/measure.sh scan`, drawn photos analyzed by Vision:

| Step | Time |
|---|---|
| First scan, four photos at a time | 14.5 min (17.5 ms per photo) |
| Group (strict, balanced, aggressive) | 72–144 ms |
| Rank all groups (4 700–11 300, by mode) | 0.29–0.32 s |
| Load all analyses at launch | 1.4 s |

The first half ran at 14 ms per photo, the second at 21 ms: the fanless Air slows down under
sustained load. Drawing a photo takes 5.4 ms of that; a real library instead decodes a JPEG or HEIC
from disk, or a small preview from iCloud. Memory peaked at 1 GB early in the scan and stayed there.
Grouping and ranking run off the main actor, so regrouping every three seconds during a scan costs
the interface nothing but the update of the group list.

`scripts/measure.sh load`, random feature prints:

| Step | Time |
|---|---|
| Search copies, all 50 000 photos new (first grouping after launch) | 3.5 s |
| Search copies, 100 photos new (each regrouping during a scan) | 41 ms |
| Group (strict, balanced, aggressive) | 30–42 ms |
| Rank all groups (8 500–9 700, by mode) | 0.67 s |
| Save 50 000 analyses one by one | 25.5 s (0.5 ms each) |
| Load all analyses at launch | 1.0 s |
| Read analyzed IDs for pruning | 0.4 s |

Feature prints take 147 MB in memory; the cache store takes 217 MB on disk; the test process peaked
at 660 MB. The copy search compares all against all once per launch, as matrix products on 768-number
prints; the random prints here link shots of a recurring scene as copies, so they form fewer groups
than without it (7 100 instead of 9 700), a real library far fewer.

### Reading a hitches trace

Open the trace in Instruments and look at the Hitches track while scrolling the grid, switching
groups with the arrow keys, flipping Keep and Delete and opening Inspect. Any hitch is a bug: find the
main-thread work in the same time range with the Time Profiler.
