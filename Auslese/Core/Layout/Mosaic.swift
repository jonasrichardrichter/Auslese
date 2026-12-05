//
//  Mosaic.swift
//  Auslese
//
//  Created by Jonas Richard Richter on 05.12.26.
//  Copyright © 2026 Jonas Richard Richter.
//  SPDX-License-Identifier: GPL-3.0-or-later
//

import CoreGraphics

/// Lays photos out in order, in their own aspect ratios, as large as the space allows.
nonisolated enum Mosaic {
    /// Cell frames (image plus a caption strip below it) inside `size`.
    ///
    /// Tries every row count, justifies each row to the full width, scales everything down to fit
    /// the height and keeps the arrangement whose *smallest* photo is largest, so photos are
    /// compared at similar sizes rather than one dominating. If no arrangement keeps rows at least
    /// `minRowHeight` tall, rows keep that height and the result grows taller than `size` (scroll).
    static func frames(
        aspects: [CGFloat], in size: CGSize, spacing: CGFloat, caption: CGFloat,
        minRowHeight: CGFloat, rowCounts: ClosedRange<Int>? = nil
    ) -> [CGRect] {
        let n = aspects.count
        guard n > 0, size.width > 0, size.height > 0 else { return [] }
        let aspects = aspects.map { $0.isFinite && $0 > 0 ? $0 : 4 / 3 }
        let counts = (rowCounts ?? 1...n).clamped(to: 1...n)

        func rows(_ count: Int) -> [Range<Int>] { (0..<count).map { r in (r * n / count)..<((r + 1) * n / count) } }
        func widthSum(_ row: Range<Int>) -> CGFloat { row.reduce(0) { $0 + aspects[$1] } }
        // A row whose gaps alone are wider than `size` gets no height, so it never wins.
        func fullWidthHeights(_ rows: [Range<Int>]) -> [CGFloat] {
            rows.map { max(0, size.width - spacing * CGFloat($0.count - 1)) / widthSum($0) }
        }

        // Fit everything into the box.
        var best: (rows: [Range<Int>], heights: [CGFloat], smallest: CGFloat)?
        for count in counts {
            let candidate = rows(count)
            let heights = fullWidthHeights(candidate)
            let available = size.height - CGFloat(count) * caption - spacing * CGFloat(count - 1)
            guard available > 0 else { continue }
            let scale = min(1, available / heights.reduce(0, +))
            let scaled = heights.map { $0 * scale }
            guard scaled.allSatisfy({ $0 >= minRowHeight }) else { continue }
            let smallest = zip(candidate, scaled).flatMap { row, height in row.map { aspects[$0] * height * height } }.min() ?? 0
            if smallest > best?.smallest ?? 0 { best = (candidate, scaled, smallest) }
        }
        if let best {
            return place(best.rows, best.heights, aspects, in: size, spacing: spacing, caption: caption, center: true)
        }

        // Too many photos to fit: the most compact layout whose rows stay tall enough, scrolling.
        let count = counts.first { fullWidthHeights(rows($0)).allSatisfy { $0 >= minRowHeight } } ?? counts.upperBound
        let capped = fullWidthHeights(rows(count)).map { min($0, size.height - caption) }
        return place(rows(count), capped, aspects, in: size, spacing: spacing, caption: caption, center: false)
    }

    private static func place(
        _ rows: [Range<Int>], _ heights: [CGFloat], _ aspects: [CGFloat],
        in size: CGSize, spacing: CGFloat, caption: CGFloat, center: Bool
    ) -> [CGRect] {
        var frames = Array(repeating: CGRect.zero, count: aspects.count)
        let total = heights.reduce(0) { $0 + $1 + caption } + spacing * CGFloat(rows.count - 1)
        var y = center ? max(0, (size.height - total) / 2) : 0
        for (row, height) in zip(rows, heights) {
            let rowWidth = row.reduce(0) { $0 + aspects[$1] * height } + spacing * CGFloat(row.count - 1)
            var x = max(0, (size.width - rowWidth) / 2)
            for index in row {
                frames[index] = CGRect(x: x, y: y, width: aspects[index] * height, height: height + caption)
                x += aspects[index] * height + spacing
            }
            y += height + caption + spacing
        }
        return frames
    }
}
