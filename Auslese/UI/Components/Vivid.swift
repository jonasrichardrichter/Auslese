//
//  Vivid.swift
//  Auslese
//
//  Created by Jonas Richard Richter on 05.12.26.
//  Copyright © 2026 Jonas Richard Richter.
//  SPDX-License-Identifier: GPL-3.0-or-later
//

import SwiftUI

extension Color {
    /// The app's indigo (Assets → AccentColor). Applied as tint so it wins over the system accent.
    static let brand = Color("AccentColor")
    static let brandDeep = Color(red: 0.2, green: 0.15, blue: 0.6)
    static let brandViolet = Color(red: 0.56, green: 0.27, blue: 0.96)
    static let gold = Color(red: 1, green: 0.76, blue: 0.15)
}

/// A slowly flowing 3×3 mesh gradient.
struct FlowingBackground: View {
    let colors: [Color]
    let still: Bool
    /// No frames for a window in the background: Settings in front, or the About window left open.
    @Environment(\.appearsActive) private var appearsActive

    var body: some View {
        TimelineView(.animation(paused: still || !appearsActive)) { context in
            let t = still ? 0 : context.date.timeIntervalSinceReferenceDate
            MeshGradient(
                width: 3, height: 3, points: points(at: t),
                colors: [
                    colors[0], colors[1], colors[2],
                    colors[1], colors[2], colors[0],
                    colors[2], colors[0], colors[1],
                ])
        }
    }

    private func points(at t: Double) -> [SIMD2<Float>] {
        func wave(_ phase: Double, _ amount: Double) -> Float { Float(0.5 + sin(t * 0.4 + phase) * amount) }
        return [
            [0, 0], [wave(2.1, 0.2), 0], [1, 0],
            [0, wave(0.9, 0.15)], [wave(0, 0.15), wave(1.7, 0.15)], [1, wave(3.3, 0.15)],
            [0, 1], [wave(4.4, 0.2), 1], [1, 1],
        ]
    }
}

/// Fades, lifts and un-blurs a view into place after a short delay.
private struct Entrance: ViewModifier {
    let delay: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false

    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .offset(y: shown || reduceMotion ? 0 : 18)
            .blur(radius: shown || reduceMotion ? 0 : 8)
            .onAppear { withAnimation(.spring(duration: 0.8).delay(delay)) { shown = true } }
    }
}

extension View {
    func entrance(delay: Double) -> some View { modifier(Entrance(delay: delay)) }

    /// Full-bleed vivid screen: flowing brand gradient, dark text and controls, no title bar chrome.
    func vividBackground(_ colors: [Color] = [.brand, .brandViolet, .brandDeep]) -> some View {
        modifier(VividScreen(colors: colors))
    }
}

private struct VividScreen: ViewModifier {
    let colors: [Color]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)  // the glow fills the window, not just the content
            .background {
                ZStack {
                    FlowingBackground(colors: colors, still: reduceMotion)
                    Color.black.opacity(0.12)
                }
                .ignoresSafeArea()
            }
            .environment(\.colorScheme, .dark)  // view-scoped; preferredColorScheme would stick to the window
            .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
            .toolbar(removing: .title)
    }
}

/// White glass pill for the one primary action on vivid screens.
struct VividButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(.black)
            .padding(.horizontal, 20)
            .padding(.vertical, 10)
            .glassEffect(.regular.tint(.white).interactive(), in: .capsule)
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.snappy(duration: 0.15), value: configuration.isPressed)
    }
}

/// Transparent glass pill for secondary actions on vivid screens.
struct ClearGlassButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(.white)
            .padding(.horizontal, 20)
            .padding(.vertical, 10)
            .glassEffect(.clear.interactive(), in: .capsule)
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.snappy(duration: 0.15), value: configuration.isPressed)
    }
}

/// A key as printed on the keyboard. Shown only in the review decision bar.
struct KeyCap: View {
    let key: String
    init(_ key: String) { self.key = key }

    var body: some View {
        Text(key)
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 5)
            .frame(minWidth: 18, minHeight: 18)
            .background(.quaternary, in: .rect(cornerRadius: 4))
            .overlay { RoundedRectangle(cornerRadius: 4).strokeBorder(.tertiary, lineWidth: 0.5) }
            .foregroundStyle(.secondary)
            .accessibilityHidden(true)
    }
}

#Preview("Vivid", traits: .fixedLayout(width: 520, height: 260)) {
    VStack(spacing: 16) {
        HStack {
            Button(.actionContinue) {}.buttonStyle(VividButtonStyle())
            Button(.actionSkip) {}.buttonStyle(ClearGlassButtonStyle())
        }
        HStack {
            KeyCap("K")
            KeyCap("D")
            KeyCap("↩")
        }
    }
    .vividBackground()
}
