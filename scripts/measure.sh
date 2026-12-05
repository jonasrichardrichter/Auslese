#!/bin/sh
# Runs the measurement suites that stay off in normal test runs, optimized (Release).
# Usage:
#   scripts/measure.sh load [count]   group, rank and store a synthetic library (default 50000 photos)
#   scripts/measure.sh calibrate      score grouping against "Calibration: …" albums in Photos
# Results print to the terminal; calibration also attaches calibration.csv to the .xcresult in build/.
set -e
cd "$(dirname "$0")/.."

case "$1" in
load)
    export TEST_RUNNER_AUSLESE_LOAD="${2:-50000}"
    suite=LoadTests
    ;;
calibrate)
    export TEST_RUNNER_AUSLESE_CALIBRATE=1
    suite=CalibrationTests
    ;;
*)
    sed -n '2,6p' "$0"
    exit 1
    ;;
esac

rm -rf "build/$suite.xcresult"
xcodebuild test -scheme Auslese -destination 'platform=macOS' -configuration Release ENABLE_TESTABILITY=YES \
    -derivedDataPath build/DerivedData -resultBundlePath "build/$suite.xcresult" \
    -only-testing:"AusleseTests/$suite" 2>&1 |
    grep -vE '^(\s|/|Command|Build|Compiling|Ld |Copy|Process|Sign|Touch|Write|Generate|Validate|Register|Ext|Swift|Emit|note:|Testing started|Test Suite|Prepare|ProcessInfo|RegisterExec|\*\* )' |
    grep -vE '^$|CoreData: debug|IDETestOperationsObserverDebug|^Test session results'
