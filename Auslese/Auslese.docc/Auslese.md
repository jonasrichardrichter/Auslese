# ``Auslese``

Groups similar photos from Apple Photos, ranks each group and removes the rest after one confirmation.

## Overview

A scan reads photos through a ``PhotoSource``, analyzes each one on device with Vision
(``Pipeline``, ``Analyzer``), caches the result in the ``Store``, clusters similar shots
(``Grouper``) and orders every group with plain-language reasons (``Ranker``). ``AppModel`` owns the
state the SwiftUI views show and learns from finished groups (``Preferences``).

The repository's `ARCHITECTURE.md` describes the layers and data flow; `AGENTS.md` lists the
conventions every change follows. The articles here cover measuring and tuning.

## Topics

### Essentials

- ``AppModel``
- ``PhotoSource``
- ``PhotosLibrarySource``
- ``PreviewSource``
- ``MockSource``

### Analysis

- ``Pipeline``
- ``Analyzer``
- ``PhotoAnalysis``
- ``QualitySignals``

### Grouping and ranking

- ``Grouper``
- ``GroupingMode``
- ``Ranker``
- ``Signal``
- ``Preferences``
- ``PhotoGroup``
- ``RankedPhoto``

### Persistence and logging

- ``Store``
- ``Log``
- ``LogFile``

### Measuring and tuning

- <doc:Performance>
- <doc:Calibration>
- <doc:Screenshots>
