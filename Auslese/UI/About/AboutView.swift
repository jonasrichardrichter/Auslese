//
//  AboutView.swift
//  Auslese
//
//  Created by Jonas Richard Richter on 05.12.26.
//  Copyright © 2026 Jonas Richard Richter.
//  SPDX-License-Identifier: GPL-3.0-or-later
//

import SwiftUI

/// The About window: the icon springs in on the brand gradient, then name, version, promises and links.
struct AboutView: View {
    static let repository = URL(string: "https://github.com/jonasrichardrichter/Auslese")!

    @Environment(\.openURL) private var openURL
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appeared = false

    private var version: String {
        let info = Bundle.main.infoDictionary
        return "\(info?["CFBundleShortVersionString"] as? String ?? "1.0") (\(info?["CFBundleVersion"] as? String ?? "1"))"
    }

    var body: some View {
        VStack(spacing: 22) {
            Image(.appIconArtwork)
                .resizable()
                .frame(width: 128, height: 128)
                .shadow(color: .black.opacity(0.35), radius: 24, y: 12)
                .scaleEffect(appeared || reduceMotion ? 1 : 0.6)
                .rotationEffect(.degrees(appeared || reduceMotion ? 0 : -14))
                .accessibilityHidden(true)

            VStack(spacing: 6) {
                Text(.appName)
                    .font(.system(size: 40, weight: .bold).width(.expanded))
                Text(.aboutVersion(version: version))
                    .monospacedDigit()
                    .foregroundStyle(.white.opacity(0.75))
                    .textSelection(.enabled)
            }
            .entrance(delay: 0.1)

            Text(.onboardingWelcomeMessage)
                .font(.title3.weight(.medium))
                .entrance(delay: 0.2)

            GlassEffectContainer(spacing: 8) {
                HStack(spacing: 8) {
                    AboutChip(symbol: "lock.shield.fill", text: .promiseOnDeviceTitle)
                    AboutChip(symbol: "hand.raised.fill", text: .aboutPromiseConfirm)
                    AboutChip(symbol: "sparkles", text: .aboutPromiseLearns)
                }
            }
            .entrance(delay: 0.3)

            HStack(spacing: 12) {
                Button(.aboutSourceCode, systemImage: "chevron.left.forwardslash.chevron.right") { openURL(Self.repository) }
                    .buttonStyle(VividButtonStyle())
                Button(.aboutLicense, systemImage: "doc.text") { openURL(Self.repository.appending(path: "blob/main/LICENSE")) }
                    .buttonStyle(ClearGlassButtonStyle())
            }
            .entrance(delay: 0.4)

            Text(.aboutCopyright)
                .font(.caption)
                .foregroundStyle(.white.opacity(0.7))
                .multilineTextAlignment(.center)
                .entrance(delay: 0.5)
        }
        .foregroundStyle(.white)
        .fixedSize()  // every line at its natural width, so longer languages widen the window
        .padding(.horizontal, 48)
        .padding(.vertical, 40)
        .frame(minWidth: 600, minHeight: 580)
        .vividBackground()
        .fixedSize()  // the window sizes to its content and doesn't resize
        .onAppear { withAnimation(.spring(duration: 0.9, bounce: 0.45)) { appeared = true } }
    }
}

/// A promise as a small glass capsule with an icon.
private struct AboutChip: View {
    let symbol: String
    let text: LocalizedStringResource

    var body: some View {
        Label(text, systemImage: symbol)
            .font(.callout.weight(.medium))
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .glassEffect(.clear, in: .capsule)
    }
}

#Preview("About") {
    AboutView()
}
