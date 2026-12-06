//
//  OnboardingView.swift
//  Auslese
//
//  Created by Jonas Richard Richter on 05.12.26.
//  Copyright © 2026 Jonas Richard Richter.
//  SPDX-License-Identifier: GPL-3.0-or-later
//

import SwiftUI

/// First-launch welcome: animated pages, then Photos access, then a real Configure Scanning step.
struct OnboardingView: View {
    enum Page: Int, CaseIterable {
        case welcome, grouping, best, learning, privacy, configure

        var title: LocalizedStringResource {
            switch self {
            case .welcome: .onboardingWelcomeTitle
            case .grouping: .onboardingGroupingTitle
            case .best: .onboardingBestTitle
            case .learning: .onboardingLearningTitle
            case .privacy: .onboardingPrivacyTitle
            case .configure: .onboardingConfigureTitle
            }
        }

        var message: LocalizedStringResource {
            switch self {
            case .welcome: .onboardingWelcomeMessage
            case .grouping:
                .onboardingGroupingMessage
            case .best: .onboardingBestMessage
            case .learning: .onboardingLearningMessage
            case .privacy: .onboardingPrivacyMessage
            case .configure: .onboardingConfigureMessage
            }
        }

        /// Three colors the background mesh flows between.
        var palette: [Color] {
            switch self {
            case .welcome: [.brand, .brandViolet, .brandDeep]
            case .grouping: [.brand, Color(red: 0.02, green: 0.62, blue: 0.72), .brandDeep]
            case .best: [Color(red: 0.91, green: 0.35, blue: 0.05), Color(red: 0.84, green: 0.2, blue: 0.42), .brand]
            case .learning: [.brandViolet, Color(red: 0.05, green: 0.6, blue: 0.47), .brand]
            case .privacy: [Color(red: 0.11, green: 0.1, blue: 0.35), .brand, .brandViolet]
            case .configure: [.brandDeep, .brand, .brandViolet]
            }
        }
    }

    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var page: Page
    @State private var forward = true
    @State private var finishing = false

    init(startingAt page: Page = .welcome) { _page = State(initialValue: page) }

    private var actionTitle: LocalizedStringResource {
        switch page {
        case .privacy: model.canAskForAccess ? .onboardingActionAllowAccess : .actionContinue
        case .configure: .onboardingActionStartScanning
        default: .actionContinue
        }
    }

    private var actionSymbol: String {
        switch page {
        case .privacy: "photo.badge.checkmark"
        case .configure: "sparkle.magnifyingglass"
        default: "arrow.right"
        }
    }

    var body: some View {
        ZStack {
            ZStack {
                FlowingBackground(colors: page.palette, still: reduceMotion)
                    .id(page)
                    .transition(.opacity)
                Color.black.opacity(0.12)
            }
            .ignoresSafeArea()

            VStack(spacing: 0) {
                HStack {
                    Spacer()
                    if page.rawValue < Page.privacy.rawValue {
                        Button(.actionSkip) { go(to: .privacy) }
                            .buttonStyle(ClearGlassButtonStyle())
                    }
                }
                .frame(height: 40)

                Spacer(minLength: 12)
                PageContent(page: page)
                    .id(page)
                    .transition(reduceMotion ? .opacity : .push(from: forward ? .trailing : .leading))
                Spacer(minLength: 12)

                HStack {
                    Button(.actionBack) { go(to: Page(rawValue: page.rawValue - 1) ?? .welcome) }
                        .buttonStyle(ClearGlassButtonStyle())
                        .keyboardShortcut(.leftArrow, modifiers: [])
                        .opacity(page == .welcome ? 0 : 1)
                        .disabled(page == .welcome)
                    Spacer()
                    PageDots(count: Page.allCases.count, current: page.rawValue)
                    Spacer()
                    Button(action: next) {
                        HStack(spacing: 8) {
                            Text(actionTitle)
                            Image(systemName: actionSymbol)
                        }
                    }
                    .buttonStyle(VividButtonStyle())
                    .keyboardShortcut(.defaultAction)
                    .disabled(finishing)
                }
            }
            .padding(.horizontal, 44)
            .padding(.vertical, 28)
        }
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)  // view-scoped: preferredColorScheme sticks to the window after onboarding
        .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
        .toolbar(removing: .title)
    }

    private func go(to target: Page) {
        guard target != page else { return }
        forward = target.rawValue > page.rawValue
        withAnimation(reduceMotion ? .easeInOut(duration: 0.2) : .smooth(duration: 0.6)) { page = target }
    }

    private func next() {
        switch page {
        case .privacy:
            finishing = true
            Task {
                if model.canAskForAccess { await model.requestAccess() }
                finishing = false
                // Without access there is nothing to configure; the access screen explains how to allow it.
                if model.hasAccess { go(to: .configure) } else { finish() }
            }
        case .configure:
            finish()
        default:
            if let following = Page(rawValue: page.rawValue + 1) { go(to: following) }
        }
    }

    private func finish() {
        withAnimation(.smooth(duration: 0.5)) { model.finishOnboarding() }
    }
}

// MARK: Page layout

private struct PageContent: View {
    let page: OnboardingView.Page

    var body: some View {
        if page == .configure { ConfigureStep() } else { explainer }
    }

    private var explainer: some View {
        VStack(spacing: 24) {
            Group {
                switch page {
                case .welcome: WelcomeIllustration()
                case .grouping: GroupingIllustration()
                case .best: BestPickIllustration()
                case .learning: LearningIllustration()
                case .privacy, .configure: PromisesIllustration()
                }
            }
            .frame(height: 210)

            VStack(spacing: 12) {
                Text(page.title)
                    .font(.system(size: 30, weight: .bold).width(.expanded))
                    .entrance(delay: 0.1)
                Text(page.message)
                    .font(.system(size: 14))
                    .foregroundStyle(.white.opacity(0.85))
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 460)
                    .entrance(delay: 0.22)
            }
        }
    }
}

/// The last step: the same scan configuration as in Settings, on clear glass.
private struct ConfigureStep: View {
    private let page = OnboardingView.Page.configure
    private var form: some View { ScanConfigurationForm(accent: .white, collapsedCount: 5).padding(20) }

    var body: some View {
        VStack(spacing: 18) {
            VStack(spacing: 8) {
                Text(page.title)
                    .font(.system(size: 30, weight: .bold).width(.expanded))
                    .entrance(delay: 0.1)
                Text(page.message)
                    .font(.system(size: 14))
                    .foregroundStyle(.white.opacity(0.85))
                    .multilineTextAlignment(.center)
                    .entrance(delay: 0.18)
            }
            // Folded, the form fits as it is; an opened album list scrolls.
            ViewThatFits(in: .vertical) {
                form
                ScrollView { form }.scrollIndicators(.hidden)
            }
            .glassEffect(.clear, in: .rect(cornerRadius: 24))
            .frame(maxWidth: 680)
            .entrance(delay: 0.26)
        }
    }
}

private struct PageDots: View {
    let count: Int
    let current: Int

    var body: some View {
        HStack(spacing: 8) {
            ForEach(0..<count, id: \.self) { index in
                Capsule()
                    .fill(.white.opacity(index == current ? 1 : 0.35))
                    .frame(width: index == current ? 24 : 8, height: 8)
            }
        }
        .animation(.spring(duration: 0.4), value: current)
        .accessibilityElement()
        .accessibilityLabel(.onboardingPageIndicator(page: current + 1, count: count))
    }
}

// MARK: Illustrations

/// A stand-in photo: sky gradient, sun and hills in a white print border.
private struct MockPhoto: View {
    let hue: Double
    var width: CGFloat = 150

    var body: some View {
        let sky = LinearGradient(
            colors: [
                Color(hue: hue, saturation: 0.45, brightness: 1),
                Color(hue: (hue + 0.06).truncatingRemainder(dividingBy: 1), saturation: 0.75, brightness: 0.8),
            ],
            startPoint: .top, endPoint: .bottom)
        RoundedRectangle(cornerRadius: 10, style: .continuous)
            .fill(sky)
            .overlay(alignment: .topTrailing) {
                Circle().fill(.white.opacity(0.85)).frame(width: width * 0.14).padding(width * 0.1)
            }
            .overlay(alignment: .bottom) {
                Hills().fill(.black.opacity(0.22)).frame(height: width * 0.36)
            }
            .clipShape(.rect(cornerRadius: 10, style: .continuous))
            .padding(width * 0.035)
            .background(.white, in: .rect(cornerRadius: 14, style: .continuous))
            .frame(width: width, height: width * 0.75)
            .shadow(color: .black.opacity(0.28), radius: 14, y: 8)
    }
}

nonisolated private struct Hills: Shape {
    func path(in r: CGRect) -> Path {
        Path { p in
            p.move(to: CGPoint(x: r.minX, y: r.maxY))
            p.addLine(to: CGPoint(x: r.minX, y: r.minY + r.height * 0.5))
            p.addLine(to: CGPoint(x: r.minX + r.width * 0.32, y: r.minY))
            p.addLine(to: CGPoint(x: r.minX + r.width * 0.58, y: r.minY + r.height * 0.55))
            p.addLine(to: CGPoint(x: r.minX + r.width * 0.74, y: r.minY + r.height * 0.32))
            p.addLine(to: CGPoint(x: r.maxX, y: r.minY + r.height * 0.7))
            p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
            p.closeSubpath()
        }
    }
}

private struct BestBadge: View {
    var body: some View {
        Label(.standingBest, systemImage: "star.fill")
            .font(.caption.weight(.bold))
            .foregroundStyle(.black)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(Color.gold, in: .capsule)
            .overlay { Capsule().strokeBorder(.white, lineWidth: 2) }
            .shadow(color: .black.opacity(0.3), radius: 8, y: 4)
    }
}

private struct WelcomeIllustration: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false

    var body: some View {
        ZStack {
            Circle()
                .fill(.white.opacity(0.18))
                .frame(width: 180)
                .blur(radius: 30)
                .phaseAnimator(reduceMotion ? [1.0] : [0.9, 1.15]) { view, scale in
                    view.scaleEffect(scale)
                } animation: { _ in
                    .easeInOut(duration: 2.4)
                }
            Image(.appIconArtwork)
                .resizable()
                .frame(width: 140, height: 140)
                .shadow(color: .black.opacity(0.3), radius: 24, y: 14)
                .phaseAnimator(reduceMotion ? [0.0] : [-7.0, 7.0]) { view, y in
                    view.offset(y: y)
                } animation: { _ in
                    .easeInOut(duration: 2.2)
                }
                .scaleEffect(shown ? 1 : 0.5)
                .opacity(shown ? 1 : 0)
        }
        .onAppear { withAnimation(.spring(duration: 0.9, bounce: 0.45)) { shown = true } }
        .accessibilityHidden(true)
    }
}

/// Scattered photos sort themselves into two stacks of similar shots.
private struct GroupingIllustration: View {
    private struct Shot {
        let hue: Double
        let scattered: CGSize
        let angle: Double
        let stack: Int
        let depth: Int
    }

    private let shots = [
        Shot(hue: 0.03, scattered: CGSize(width: -200, height: -56), angle: -12, stack: 0, depth: 0),
        Shot(hue: 0.55, scattered: CGSize(width: -56, height: -76), angle: 8, stack: 1, depth: 0),
        Shot(hue: 0.06, scattered: CGSize(width: 112, height: -60), angle: -6, stack: 0, depth: 1),
        Shot(hue: 0.58, scattered: CGSize(width: -152, height: 60), angle: 10, stack: 1, depth: 1),
        Shot(hue: 0.09, scattered: CGSize(width: 16, height: 64), angle: -9, stack: 0, depth: 2),
        Shot(hue: 0.61, scattered: CGSize(width: 200, height: 48), angle: 14, stack: 1, depth: 2),
    ]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        PhaseAnimator(reduceMotion ? [true] : [false, true]) { grouped in
            ZStack {
                ForEach(shots.indices, id: \.self) { index in
                    let shot = shots[index]
                    let stackX: CGFloat = shot.stack == 0 ? -112 : 112
                    MockPhoto(hue: shot.hue, width: 112)
                        .rotationEffect(.degrees(grouped ? Double(shot.depth - 1) * 6 : shot.angle))
                        .offset(
                            grouped
                                ? CGSize(width: stackX + CGFloat(shot.depth) * 10 - 10, height: CGFloat(shot.depth) * -6 - 8)
                                : shot.scattered
                        )
                        .zIndex(Double(shot.depth))
                }
                ForEach(0..<2, id: \.self) { stack in
                    Label(
                        stack == 0 ? .onboardingDemoBurst : .onboardingDemoSameMoment,
                        systemImage: stack == 0 ? "square.stack.3d.down.right" : "clock"
                    )
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .glassEffect(in: .capsule)
                    .offset(x: stack == 0 ? -112 : 112, y: 80)
                    .opacity(grouped ? 1 : 0)
                    .scaleEffect(grouped ? 1 : 0.8)
                }
                // The other kinds, each judged by what matters there.
                HStack(spacing: 8) {
                    ForEach([GroupKind.copy, .screenshot, .document, .bracket, .misfire], id: \.self) { kind in
                        Label(kind.title, systemImage: kind.symbol)
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .glassEffect(in: .capsule)
                    }
                }
                .fixedSize()
                .offset(y: 128)
                .opacity(grouped ? 1 : 0)
                .offset(y: grouped ? 0 : 12)
            }
        } animation: { grouped in
            .spring(duration: 1.1, bounce: 0.25).delay(grouped ? 0.7 : 2.2)
        }
        .accessibilityHidden(true)
    }
}

/// Three takes; the sharp, well-exposed, level one rises with a badge and its reasons.
private struct BestPickIllustration: View {
    private enum Phase: CaseIterable { case row, pick, reasons }
    private let reasons: [(text: LocalizedStringResource, signal: Signal)] = [
        (.reasonSharper, .sharpness), (.reasonBetterExposure, .exposure), (.reasonStraighterHorizon, .horizon),
    ]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        PhaseAnimator(reduceMotion ? [Phase.reasons] : Phase.allCases) { phase in
            let picked = phase != .row
            VStack(spacing: 22) {
                HStack(spacing: 18) {
                    MockPhoto(hue: 0.55, width: 128).blur(radius: 3).rotationEffect(.degrees(-5))
                        .opacity(picked ? 0.5 : 1)
                        .scaleEffect(picked ? 0.9 : 1)
                    MockPhoto(hue: 0.55, width: 128)
                        .overlay(alignment: .top) {
                            if picked { BestBadge().offset(y: -16).transition(.scale(scale: 0.4).combined(with: .opacity)) }
                        }
                        .scaleEffect(picked ? 1.2 : 1)
                        .offset(y: picked ? -10 : 0)
                        .zIndex(1)
                    MockPhoto(hue: 0.55, width: 128).brightness(-0.35)
                        .opacity(picked ? 0.5 : 1)
                        .scaleEffect(picked ? 0.9 : 1)
                }
                HStack(spacing: 10) {
                    ForEach(reasons.indices, id: \.self) { index in
                        // As in review: the signal's own symbol, green for a strength.
                        Label {
                            Text(reasons[index].text)
                        } icon: {
                            Image(systemName: reasons[index].signal.symbol).foregroundStyle(Standing.good.color)
                        }
                        .font(.caption.weight(.medium))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .glassEffect(in: .capsule)
                        .opacity(phase == .reasons ? 1 : 0)
                        .offset(y: phase == .reasons ? 0 : 12)
                        .animation(.spring(duration: 0.5).delay(phase == .reasons ? Double(index) * 0.15 : 2.4), value: phase)
                    }
                }
            }
        } animation: { phase in
            switch phase {
            case .row: .smooth(duration: 0.6).delay(2.4)
            case .pick: .spring(duration: 0.7, bounce: 0.35).delay(0.8)
            case .reasons: .smooth(duration: 0.4).delay(0.3)
            }
        }
        .accessibilityHidden(true)
    }
}

/// The photos the user keeps become a personal style, which then picks the matching shot of a new group.
private struct LearningIllustration: View {
    private enum Phase: CaseIterable { case kept, learning, picking }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        PhaseAnimator(reduceMotion ? [Phase.picking] : Phase.allCases) { phase in
            let learned = phase != .kept
            let picked = phase == .picking
            HStack(alignment: .top, spacing: 22) {
                column {
                    ZStack {
                        ForEach(0..<3, id: \.self) { index in
                            MockPhoto(hue: [0.02, 0.06, 0.1][index], width: 104)
                                .rotationEffect(.degrees(Double(index - 1) * 8))
                                .offset(x: CGFloat(index - 1) * 18)
                        }
                    }
                    .scaleEffect(learned ? 0.9 : 1)
                    .opacity(learned ? 0.7 : 1)
                } caption: {
                    Label(.actionKeep, systemImage: "checkmark.circle.fill")
                }
                arrow(lit: learned)
                column {
                    ZStack {
                        Circle().stroke(.white.opacity(0.2), lineWidth: 5)
                        Circle()
                            .trim(from: 0, to: learned ? 1 : 0.12)
                            .stroke(.white, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                        Image(systemName: Signal.style.symbol)
                            .font(.system(size: 34, weight: .semibold))
                            .symbolEffect(.bounce, value: learned)
                    }
                    .frame(width: 96, height: 96)
                    .glassEffect(in: .circle)
                    .scaleEffect(learned ? 1.08 : 1)
                } caption: {
                    Text(.signalStyle).fontWeight(.bold)
                }
                arrow(lit: picked)
                column {
                    HStack(spacing: -22) {
                        MockPhoto(hue: 0.58, width: 100)
                            .scaleEffect(0.88)
                            .opacity(picked ? 0.45 : 0.9)
                        MockPhoto(hue: 0.05, width: 100)
                            .scaleEffect(picked ? 1.1 : 0.88)
                            .zIndex(1)
                    }
                    .opacity(learned ? 1 : 0.3)
                } caption: {
                    Label(.reasonMatchesYourStyle, systemImage: Signal.style.symbol)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .glassEffect(in: .capsule)
                        .opacity(picked ? 1 : 0)
                        .scaleEffect(picked ? 1 : 0.8)
                }
            }
        } animation: { phase in
            switch phase {
            case .kept: .smooth(duration: 0.6).delay(2.6)
            case .learning: .spring(duration: 1, bounce: 0.2).delay(1)
            case .picking: .spring(duration: 0.7, bounce: 0.3).delay(0.8)
            }
        }
        .accessibilityHidden(true)
    }

    private func column(@ViewBuilder _ content: () -> some View, @ViewBuilder caption: () -> some View) -> some View {
        VStack(spacing: 18) {
            content().frame(height: 120)
            caption().font(.callout.weight(.medium))
        }
    }

    private func arrow(lit: Bool) -> some View {
        Image(systemName: "arrow.right")
            .font(.title3.weight(.semibold))
            .opacity(lit ? 1 : 0.35)
            .frame(height: 120)
    }
}

private struct PromisesIllustration: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Promise(
                symbol: "lock.shield.fill", title: .promiseOnDeviceTitle,
                detail: .promiseOnDeviceDetail, delay: 0.15)
            Promise(
                symbol: "icloud.fill", title: .promiseIcloudTitle,
                detail: .promiseIcloudDetail, delay: 0.3)
            Promise(
                symbol: "arrow.uturn.backward.circle.fill", title: .promiseSafeTitle,
                detail: .promiseSafeDetail, delay: 0.45)
        }
        .padding(22)
        .frame(width: 500)
        .glassEffect(in: .rect(cornerRadius: 24))
    }
}

private struct Promise: View {
    let symbol: String
    let title: LocalizedStringResource
    let detail: LocalizedStringResource
    let delay: Double
    @State private var bounce = false

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            Image(systemName: symbol)
                .font(.title2)
                .frame(width: 30)
                .symbolEffect(.bounce, value: bounce)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.headline)
                Text(detail).foregroundStyle(.white.opacity(0.8))
            }
        }
        .entrance(delay: delay)
        .task {
            try? await Task.sleep(for: .seconds(delay + 0.3))
            bounce = true
        }
    }
}

#Preview("Onboarding", traits: .fixedLayout(width: 1100, height: 760)) {
    OnboardingView().environment(AppModel.preview())
}

#Preview("Onboarding, configure", traits: .fixedLayout(width: 860, height: 600)) {
    OnboardingView(startingAt: .configure).environment(AppModel.preview())
}
