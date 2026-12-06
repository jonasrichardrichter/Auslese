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
                Text(.celebrationAllTidyTitle)
                    .font(.system(size: 30, weight: .bold).width(.expanded))
                Text(.celebrationAllTidyMessage)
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

/// After photos moved to Recently Deleted or the review album: confetti and what was achieved.
struct CelebrationView: View {
    let summary: Cleanup
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appeared = false
    @State private var counted = false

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
                    Text(summary.deleted > 0 ? .celebrationDeletedTitle : .celebrationSavedTitle)
                        .font(.system(size: 28, weight: .bold).width(.expanded))
                    Text(
                        summary.deleted == 0
                            ? .celebrationSavedMessage
                            : summary.toAlbum
                                ? .celebrationAlbumMessage(count: summary.deleted, album: String(localized: .albumTitle))
                                : .celebrationDeletedMessage(count: summary.deleted)
                    )
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                }
                HStack(spacing: 10) {
                    if summary.bytes > 0 {
                        stat(Double(summary.bytes), .celebrationStatFreed, symbol: "internaldrive") { Int64($0).fileSize }
                    }
                    stat(
                        Double(summary.groups), summary.groups == 1 ? .celebrationStatGroupReviewed : .celebrationStatGroupsReviewed,
                        symbol: "square.stack"
                    ) { Int($0).formatted() }
                    stat(Double(summary.kept), .celebrationStatKept, symbol: "checkmark.circle") { Int($0).formatted() }
                }
                if summary.deleted > 0 {
                    Text(summary.toAlbum ? .celebrationAlbumHint : .celebrationRecentlyDeletedHint)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Button {
                    model.celebration = nil
                } label: {
                    Text(.actionDone).fontWeight(.semibold).frame(minWidth: 120)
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
        .onAppear {
            appeared = true
            // The payoff of the review: the numbers count up once the card has landed.
            withAnimation(.easeOut(duration: 1.1).delay(0.3)) { counted = true }
        }
    }

    private func stat(_ value: Double, _ label: LocalizedStringResource, symbol: String, format: @escaping (Double) -> String) -> some View {
        VStack(spacing: 4) {
            Image(systemName: symbol).foregroundStyle(Color.brand).frame(height: 20)
            CountUp(value: counted || reduceMotion ? value : 0, format: format)
                .font(.title3.weight(.semibold))
                .monospacedDigit()
                .accessibilityLabel(format(value))  // the result, not a number on its way there
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .background(Color.primary.opacity(0.05), in: .rect(cornerRadius: 14))
    }
}

/// A number that passes through every value on its way when it changes inside an animation.
@Animatable
private struct CountUp: View {
    var value: Double
    @AnimatableIgnored var format: (Double) -> String

    var body: some View { Text(format(value)) }
}

#Preview("Celebration", traits: .fixedLayout(width: 900, height: 600)) {
    CelebrationView(summary: Cleanup(deleted: 48, bytes: 412_000_000, groups: 12, kept: 14))
        .environment(AppModel.preview())
}

#Preview("Celebration, review album", traits: .fixedLayout(width: 900, height: 600)) {
    CelebrationView(summary: Cleanup(deleted: 48, bytes: 0, groups: 12, kept: 14, toAlbum: true))
        .environment(AppModel.preview())
}

#Preview("All clear", traits: .fixedLayout(width: 700, height: 500)) {
    AllClearView().environment(AppModel.preview(empty: true))
}
