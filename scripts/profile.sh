#!/bin/sh
# Records Auslese (Release build) on the drawn mock library with Instruments and prints a summary;
# open the .trace for details. Photos and the real database stay untouched.
# Usage:
#   scripts/profile.sh scan [seconds] [photos]      Time Profiler, hangs and Auslese's signposts while it scans
#   scripts/profile.sh hitches [seconds] [photos]   Animation Hitches while you review: scroll, switch groups, compare, inspect (target: 120 fps, no hitches)
#   scripts/profile.sh swiftui [seconds] [photos]   SwiftUI view updates, to find views that update too often
# Traces go to build/Profiles/. Defaults: 60 seconds, 5000 photos; every launch scans from scratch.
set -e
cd "$(dirname "$0")/.."

case "$1" in
scan) template="Time Profiler" extra="--instrument os_signpost" ;;
hitches) template="Animation Hitches" extra="" ;;
swiftui) template="SwiftUI" extra="--instrument os_signpost" ;;
*)
    sed -n '2,8p' "$0"
    exit 1
    ;;
esac

xcodebuild build -scheme Auslese -configuration Release -destination 'platform=macOS' -derivedDataPath build/DerivedData -quiet
app="build/DerivedData/Build/Products/Release/Auslese.app"
mkdir -p build/Profiles
trace="build/Profiles/$1-$(date +%Y%m%d-%H%M%S).trace"

echo "Recording $template for ${2:-60} s. Use Auslese now; it quits when the time is up."
# shellcheck disable=SC2086
xcrun xctrace record --template "$template" $extra --time-limit "${2:-60}s" --no-prompt --output "$trace" --launch -- "$app" -AusleseMock "${3:-5000}" -hasCompletedOnboarding YES

if [ "$1" = "scan" ] || [ "$1" = "swiftui" ]; then
    printf "\n== Auslese intervals (Update, Image, Analyze, Group, Rank) ==\n"
    xcrun xctrace show --input "$trace" --track "os_signpost/eu.jonasrichter.auslese" --summary "Summary: Intervals" || true
fi
printf "\n== Hangs ==\n"
xcrun xctrace triage --input "$trace" --style hangs || true
printf "\nTrace: %s (open in Instruments)\n" "$trace"
