#!/bin/sh
# Runs the measurement suites that stay off in normal test runs, optimized (Release).
# Usage:
#   scripts/measure.sh load [count]       group, rank and store synthetic feature prints (default 50000 photos)
#   scripts/measure.sh scan [count]       analyze, group and rank the drawn mock library (default 50000 photos)
#   scripts/measure.sh calibrate [count]  score grouping against the mock library's known moments (default 1000)
#   scripts/measure.sh learn [count]      learn a hidden taste on the mock library, block by block (default 2000)
# None of them touches Photos.
# Results print to the terminal; calibration and learning also attach a .csv to the .xcresult in build/.
set -e
cd "$(dirname "$0")/.."

case "$1" in
load)
    export TEST_RUNNER_AUSLESE_LOAD="${2:-50000}"
    suite=LoadTests
    ;;
scan)
    export TEST_RUNNER_AUSLESE_SCAN="${2:-50000}"
    suite=ScanTests
    ;;
calibrate)
    export TEST_RUNNER_AUSLESE_CALIBRATE="${2:-1000}"
    suite=CalibrationTests
    ;;
learn)
    export TEST_RUNNER_AUSLESE_LEARN="${2:-2000}"
    suite=LearningTests
    ;;
*)
    sed -n '2,9p' "$0"
    exit 1
    ;;
esac

rm -rf "build/$suite.xcresult"
xcodebuild test -scheme Auslese -destination 'platform=macOS' -configuration Release ENABLE_TESTABILITY=YES \
    -derivedDataPath build/DerivedData -resultBundlePath "build/$suite.xcresult" \
    -only-testing:"AusleseTests/$suite" 2>&1 |
    grep -vE '^(\s|/|Command|Build|Compiling|Ld |Copy|Process|Sign|Touch|Write|Generate|Validate|Register|Ext|Swift|Emit|note:|Testing started|Test Suite|Prepare|ProcessInfo|RegisterExec|\*\* )' |
    grep -vE '^$|CoreData: debug|IDETestOperationsObserverDebug|^Test session results|\[e5rt\]|\[VisionLog\]'
