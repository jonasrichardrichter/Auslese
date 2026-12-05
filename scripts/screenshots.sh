#!/bin/sh
# Walks through App Store screenshots in every language. Only you can set up each screen, so this asks.
# Auslese runs on the drawn mock library, so no real photo shows up and Photos stays untouched.
# Every launch starts at onboarding; finish it to reach review.
# Usage: scripts/screenshots.sh [languages...]   (default: en de fr es)
# Output: Screenshots/<language>/NN.png at 2880×1800, the window on Auslese's indigo.
# macOS asks once to allow screen recording for your terminal.
set -e
cd "$(dirname "$0")/.."
languages="${*:-en de fr es}"

xcodebuild build -scheme Auslese -configuration Release -destination 'platform=macOS' -derivedDataPath build/DerivedData -quiet
app="build/DerivedData/Build/Products/Release/Auslese.app"

# window: id of Auslese's frontmost normal window (so Settings or About work too).
# frame IN OUT: the capture centered on an opaque 2880×1800 indigo canvas, as App Store Connect wants.
helper=$(mktemp -t screenshots).swift
cat >"$helper" <<'SWIFT'
import CoreGraphics
import Foundation
import ImageIO

let arguments = CommandLine.arguments
if arguments[1] == "window" {
    let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
    let front = windows.first { $0[kCGWindowOwnerName as String] as? String == "Auslese" && $0[kCGWindowLayer as String] as? Int == 0 }
    print(front?[kCGWindowNumber as String] as? Int ?? 0)
} else {
    let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: arguments[2]) as CFURL, nil)!
    let window = CGImageSourceCreateImageAtIndex(source, 0, nil)!
    let (width, height) = (2880, 1800)
    let canvas = CGContext(
        data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    canvas.setFillColor(CGColor(srgbRed: 0.361, green: 0.325, blue: 0.965, alpha: 1))
    canvas.fill(CGRect(x: 0, y: 0, width: width, height: height))
    let scale = min(1, 0.92 * Double(width) / Double(window.width), 0.92 * Double(height) / Double(window.height))
    let size = CGSize(width: Double(window.width) * scale, height: Double(window.height) * scale)
    canvas.draw(window, in: CGRect(x: (Double(width) - size.width) / 2, y: (Double(height) - size.height) / 2, width: size.width, height: size.height))
    let output = CGImageDestinationCreateWithURL(URL(fileURLWithPath: arguments[3]) as CFURL, "public.png" as CFString, 1, nil)!
    CGImageDestinationAddImage(output, canvas.makeImage()!, nil)
    CGImageDestinationFinalize(output)
}
SWIFT

for language in $languages; do
    mkdir -p "Screenshots/$language"
    osascript -e 'quit app "Auslese"' 2>/dev/null || true
    sleep 1
    open -n "$app" --args -AppleLanguages "($language)" -AusleseScreenshots YES -AusleseMock 600 -hasCompletedOnboarding NO
    number=$(find "Screenshots/$language" -name '*.png' | wc -l | tr -d ' ')
    while true; do
        printf "[%s] Set up the screen, then Return to capture; n for the next language: " "$language"
        read -r answer
        [ "$answer" = "n" ] && break
        window=$(xcrun swift "$helper" window)
        if [ "$window" = "0" ]; then
            echo "No Auslese window on screen."
            continue
        fi
        number=$((number + 1))
        file=$(printf "Screenshots/%s/%02d.png" "$language" "$number")
        screencapture -x -l "$window" "$file.window.png"
        xcrun swift "$helper" frame "$file.window.png" "$file"
        rm "$file.window.png"
        echo "Saved $file ($(sips -g pixelWidth -g pixelHeight "$file" | awk '/pixel/ {printf "%s ", $2}'))"
    done
done
osascript -e 'quit app "Auslese"' 2>/dev/null || true
rm -f "$helper"
