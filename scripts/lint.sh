#!/bin/sh
# Checks formatting (swift-format, from the Xcode toolchain) and code smells (SwiftLint, if installed).
# Usage: scripts/lint.sh [--fix]   --fix formats in place and applies SwiftLint's autocorrections.
set -e
cd "$(dirname "$0")/.."
PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"

if [ "$1" = "--fix" ]; then
    xcrun swift-format format --in-place --recursive --parallel Auslese AusleseTests
    command -v swiftlint >/dev/null && swiftlint lint --fix --quiet
fi

xcrun swift-format lint --strict --recursive --parallel Auslese AusleseTests
if command -v swiftlint >/dev/null; then
    swiftlint lint --strict --quiet
else
    echo "SwiftLint not installed; skipped (brew install swiftlint)."
fi
