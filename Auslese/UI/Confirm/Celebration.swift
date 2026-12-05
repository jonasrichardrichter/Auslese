//
//  Celebration.swift
//  Auslese
//
//  Created by Jonas Richard Richter on 05.12.26.
//  Copyright © 2026 Jonas Richard Richter.
//  SPDX-License-Identifier: GPL-3.0-or-later
//

import SwiftUI

/// A one-shot burst of confetti falling from the top. Draws nothing when Reduce Motion is on.
struct Confetti: View {
    private struct Piece {
        let x, delay, speed, drift, wobble, phase, spin: Double
        let size: CGSize
        let color: Color
    }

    private let pieces: [Piece]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var start = Date.now
    @State private var finished = false

    init(count: Int = 90) {
        let colors: [Color] = [.brand, .brandViolet, .gold, .green, .pink, .orange, Color(red: 0.02, green: 0.62, blue: 0.72)]
        pieces = (0..<count).map { _ in
            Piece(
                x: .random(in: 0...1), delay: .random(in: 0...0.7), speed: .random(in: 160...320),
                drift: .random(in: -40...40), wobble: .random(in: 2...5), phase: .random(in: 0...(2 * .pi)),
                spin: .random(in: -7...7), size: CGSize(width: .random(in: 6...10), height: .random(in: 4...6)),
                color: colors.randomElement()!)
        }
    }

    var body: some View {
        if !reduceMotion, !finished {
            TimelineView(.animation) { context in
                Canvas { canvas, size in
                    let elapsed = context.date.timeIntervalSince(start)
                    for piece in pieces {
                        let t = elapsed - piece.delay
                        let y = -20 + piece.speed * t + 40 * t * t
                        guard t > 0, y < size.height + 20 else { continue }
                        var context = canvas
                        context.translateBy(x: piece.x * size.width + piece.drift * t + sin(t * piece.wobble + piece.phase) * 14, y: y)
                        context.rotate(by: .radians(t * piece.spin))
                        context.scaleBy(x: 1, y: cos(t * piece.wobble * 1.3 + piece.phase))  // flutter
                        let rect = CGRect(x: -piece.size.width / 2, y: -piece.size.height / 2, width: piece.size.width, height: piece.size.height)
                        context.fill(Path(roundedRect: rect, cornerRadius: 1.5), with: .color(piece.color))
                    }
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .task {
                try? await Task.sleep(for: .seconds(5.5))
                finished = true
            }
        }
    }
}

/// Shown when there is nothing left to review.
struct AllClearView: View {
    @Environment(AppModel.self) private var model
    @State private var appeared = false

    var body: some View {
        ZStack {
            Confetti()
            VStack(spacing: 14) {
                Image(systemName: "sparkles")
                    .font(.system(size: 56, weight: .light))
                    .foregroundStyle(Color.brand)
                    .symbolEffect(.bounce, options: .nonRepeating, value: appeared)
                Text("All Tidy!")
                    .font(.system(size: 30, weight: .bold).width(.expanded))
                Text("No similar photos left to review. New ones show up here as soon as they land in your library.")
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: 400)
                ConfigureScanningButton()
                    .buttonStyle(.glass)
                    .tint(nil)
                    .padding(.top, 6)
            }
            .padding(40)
        }
        .onAppear { appeared = true }
    }
}

/// After photos moved to Recently Deleted: confetti and what was achieved.
struct CelebrationView: View {
    let summary: AppModel.CleanupSummary
    @Environment(AppModel.self) private var model
    @State private var appeared = false

    var body: some View {
        ZStack {
            Rectangle()
                .fill(.black.opacity(0.2))
                .ignoresSafeArea()
                .onTapGesture { model.celebration = nil }
            VStack(spacing: 18) {
                Image(systemName: summary.deleted > 0 ? "party.popper.fill" : "checkmark.seal.fill")
                    .font(.system(size: 46))
                    .foregroundStyle(Color.brand)
                    .symbolEffect(.bounce, options: .nonRepeating, value: appeared)
                VStack(spacing: 6) {
                    Text(summary.deleted > 0 ? "Nice Cleanup!" : "All Set!")
                        .font(.system(size: 28, weight: .bold).width(.expanded))
                    Text(
                        summary.deleted > 0
                            ? "\(summary.deleted) \(summary.deleted == 1 ? "photo" : "photos") moved to Recently Deleted."
                            : "Your choices are saved and won't be suggested again."
                    )
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                }
                HStack(spacing: 10) {
                    if summary.bytes > 0 { stat(summary.bytes.fileSize, "freed", symbol: "internaldrive") }
                    stat(summary.groups.formatted(), summary.groups == 1 ? "group reviewed" : "groups reviewed", symbol: "square.stack")
                    stat(summary.kept.formatted(), "kept", symbol: "checkmark.circle")
                }
                if summary.deleted > 0 {
                    Text("Changed your mind? Photos keeps them in Recently Deleted for 30 days.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Button {
                    model.celebration = nil
                } label: {
                    Text("Done").fontWeight(.semibold).frame(minWidth: 120)
                }
                .buttonStyle(.glassProminent)
                .tint(Color.brand)
                .controlSize(.large)
                .keyboardShortcut(.defaultAction)
            }
            .padding(32)
            .frame(width: 480)
            .background(Color(nsColor: .textBackgroundColor), in: .rect(cornerRadius: 28))  // white in light mode
            .shadow(color: .black.opacity(0.25), radius: 30, y: 12)
            Confetti(count: 140)  // in front: the card is opaque
        }
        .onAppear { appeared = true }
    }

    private func stat(_ value: String, _ label: String, symbol: String) -> some View {
        VStack(spacing: 4) {
            Image(systemName: symbol).foregroundStyle(Color.brand).frame(height: 20)
            Text(value).font(.title3.weight(.semibold)).monospacedDigit()
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .background(Color.primary.opacity(0.05), in: .rect(cornerRadius: 14))
    }
}

#Preview("Celebration", traits: .fixedLayout(width: 900, height: 600)) {
    CelebrationView(summary: AppModel.CleanupSummary(deleted: 48, bytes: 412_000_000, groups: 12, kept: 14))
        .environment(AppModel.preview())
}

#Preview("All clear", traits: .fixedLayout(width: 700, height: 500)) {
    AllClearView().environment(AppModel.preview(empty: true))
}
