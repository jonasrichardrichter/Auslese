import SwiftUI

/// First-launch welcome: five animated pages that end by asking for Photos access.
struct OnboardingView: View {
    enum Page: Int, CaseIterable {
        case welcome, grouping, best, learning, privacy

        var title: String {
            switch self {
            case .welcome: "Welcome to Auslese"
            case .grouping: "Similar Shots, Together"
            case .best: "The Best One, and Why"
            case .learning: "It Learns What You Like"
            case .privacy: "Private by Design"
            }
        }

        var message: String {
            switch self {
            case .welcome: "Keep the best shot. Let go of the rest."
            case .grouping: "Bursts, near-duplicates and the same moment from a slightly different angle are grouped for you, as strictly or as generously as you like."
            case .best: "No percentages. Auslese picks its favorite in every group and tells you plainly why it wins."
            case .learning: "Every group you finish teaches Auslese which details matter to you. The next suggestions get better."
            case .privacy: "Auslese needs access to your Photos library to find similar shots. Here's what it promises."
            }
        }

        /// Three colors the background mesh flows between.
        var palette: [Color] {
            switch self {
            case .welcome: [Color(red: 0.29, green: 0.24, blue: 0.94), Color(red: 0.56, green: 0.27, blue: 0.96), Color(red: 0.12, green: 0.39, blue: 0.94)]
            case .grouping: [Color(red: 0.04, green: 0.42, blue: 0.94), Color(red: 0.02, green: 0.62, blue: 0.72), Color(red: 0.23, green: 0.22, blue: 0.84)]
            case .best: [Color(red: 0.91, green: 0.35, blue: 0.05), Color(red: 0.84, green: 0.2, blue: 0.42), Color(red: 0.44, green: 0.28, blue: 0.91)]
            case .learning: [Color(red: 0.44, green: 0.28, blue: 0.91), Color(red: 0.05, green: 0.6, blue: 0.47), Color(red: 0.11, green: 0.49, blue: 0.84)]
            case .privacy: [Color(red: 0.11, green: 0.12, blue: 0.37), Color(red: 0.23, green: 0.36, blue: 0.86), Color(red: 0.37, green: 0.24, blue: 0.77)]
            }
        }
    }

    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var page: Page
    @State private var forward = true
    @State private var finishing = false

    init(startingAt page: Page = .welcome) { _page = State(initialValue: page) }

    private var isLast: Bool { page == Page.allCases.last }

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
                    if !isLast {
                        Button("Skip") { go(to: .privacy) }
                            .buttonStyle(.plain)
                            .foregroundStyle(.white.opacity(0.75))
                    }
                }
                .frame(height: 24)

                Spacer(minLength: 12)
                PageContent(page: page)
                    .id(page)
                    .transition(reduceMotion ? .opacity : .push(from: forward ? .trailing : .leading))
                Spacer(minLength: 12)

                HStack {
                    Button("Back") { go(to: Page(rawValue: page.rawValue - 1) ?? .welcome) }
                        .buttonStyle(.glass)
                        .controlSize(.large)
                        .keyboardShortcut(.leftArrow, modifiers: [])
                        .opacity(page == .welcome ? 0 : 1)
                        .disabled(page == .welcome)
                    Spacer()
                    PageDots(count: Page.allCases.count, current: page.rawValue)
                    Spacer()
                    Button(action: next) {
                        Text(isLast ? (model.canAskForAccess ? "Allow Access to Photos" : "Get Started") : "Continue")
                            .font(.headline)
                            .foregroundStyle(.black)
                            .padding(.horizontal, 22)
                            .padding(.vertical, 11)
                            .background(.white, in: .capsule)
                            .shadow(color: .black.opacity(0.2), radius: 10, y: 4)
                    }
                    .buttonStyle(.plain)
                    .keyboardShortcut(.defaultAction)
                    .disabled(finishing)
                }
            }
            .padding(.horizontal, 44)
            .padding(.vertical, 28)
        }
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
        .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
        .toolbar(removing: .title)
    }

    private func go(to target: Page) {
        guard target != page else { return }
        forward = target.rawValue > page.rawValue
        withAnimation(reduceMotion ? .easeInOut(duration: 0.2) : .smooth(duration: 0.6)) { page = target }
    }

    private func next() {
        if let following = Page(rawValue: page.rawValue + 1) { return go(to: following) }
        finishing = true
        Task {
            if model.canAskForAccess { await model.requestAccess() }
            withAnimation(.smooth(duration: 0.5)) { model.hasCompletedOnboarding = true }
            finishing = false
        }
    }
}

// MARK: Page layout

private struct PageContent: View {
    let page: OnboardingView.Page

    var body: some View {
        VStack(spacing: 34) {
            Group {
                switch page {
                case .welcome: WelcomeIllustration()
                case .grouping: GroupingIllustration()
                case .best: BestPickIllustration()
                case .learning: LearningIllustration()
                case .privacy: PromisesIllustration()
                }
            }
            .frame(height: 270)

            VStack(spacing: 12) {
                Text(page.title)
                    .font(.system(size: 40, weight: .bold, design: .rounded))
                    .entrance(delay: 0.1)
                Text(page.message)
                    .font(.title3)
                    .foregroundStyle(.white.opacity(0.85))
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 540)
                    .entrance(delay: 0.22)
            }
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
        .accessibilityLabel("Page \(current + 1) of \(count)")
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

private extension View {
    func entrance(delay: Double) -> some View { modifier(Entrance(delay: delay)) }
}

/// A slowly flowing 3×3 mesh gradient.
private struct FlowingBackground: View {
    let colors: [Color]
    let still: Bool

    var body: some View {
        TimelineView(.animation(paused: still)) { context in
            let t = still ? 0 : context.date.timeIntervalSinceReferenceDate
            MeshGradient(width: 3, height: 3, points: points(at: t), colors: [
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

// MARK: Illustrations

/// A stand-in photo: sky gradient, sun and hills in a white print border.
private struct MockPhoto: View {
    let hue: Double
    var width: CGFloat = 150

    var body: some View {
        let sky = LinearGradient(
            colors: [Color(hue: hue, saturation: 0.45, brightness: 1), Color(hue: (hue + 0.06).truncatingRemainder(dividingBy: 1), saturation: 0.75, brightness: 0.8)],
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

private struct Hills: Shape {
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
        Label("Best", systemImage: "star.fill")
            .font(.callout.weight(.bold))
            .foregroundStyle(.black)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(Color(red: 1, green: 0.78, blue: 0.15), in: .capsule)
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
                .frame(width: 230)
                .blur(radius: 30)
                .phaseAnimator(reduceMotion ? [1.0] : [0.9, 1.15]) { view, scale in
                    view.scaleEffect(scale)
                } animation: { _ in .easeInOut(duration: 2.4) }
            Image(nsImage: NSApplication.shared.applicationIconImage)
                .resizable()
                .frame(width: 190, height: 190)
                .shadow(color: .black.opacity(0.3), radius: 24, y: 14)
                .phaseAnimator(reduceMotion ? [0.0] : [-7.0, 7.0]) { view, y in
                    view.offset(y: y)
                } animation: { _ in .easeInOut(duration: 2.2) }
                .scaleEffect(shown ? 1 : 0.5)
                .opacity(shown ? 1 : 0)
        }
        .onAppear { withAnimation(.spring(duration: 0.9, bounce: 0.45)) { shown = true } }
        .accessibilityHidden(true)
    }
}

/// Scattered photos sort themselves into two stacks of similar shots.
private struct GroupingIllustration: View {
    private struct Shot { let hue: Double; let scattered: CGSize; let angle: Double; let stack: Int; let depth: Int }

    private let shots = [
        Shot(hue: 0.03, scattered: CGSize(width: -250, height: -70), angle: -12, stack: 0, depth: 0),
        Shot(hue: 0.55, scattered: CGSize(width: -70, height: -95), angle: 8, stack: 1, depth: 0),
        Shot(hue: 0.06, scattered: CGSize(width: 140, height: -75), angle: -6, stack: 0, depth: 1),
        Shot(hue: 0.58, scattered: CGSize(width: -190, height: 75), angle: 10, stack: 1, depth: 1),
        Shot(hue: 0.09, scattered: CGSize(width: 20, height: 80), angle: -9, stack: 0, depth: 2),
        Shot(hue: 0.61, scattered: CGSize(width: 250, height: 60), angle: 14, stack: 1, depth: 2),
    ]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        PhaseAnimator(reduceMotion ? [true] : [false, true]) { grouped in
            ZStack {
                ForEach(shots.indices, id: \.self) { index in
                    let shot = shots[index]
                    let stackX: CGFloat = shot.stack == 0 ? -140 : 140
                    MockPhoto(hue: shot.hue, width: 140)
                        .rotationEffect(.degrees(grouped ? Double(shot.depth - 1) * 6 : shot.angle))
                        .offset(grouped
                                ? CGSize(width: stackX + CGFloat(shot.depth) * 12 - 12, height: CGFloat(shot.depth) * -8 - 10)
                                : shot.scattered)
                        .zIndex(Double(shot.depth))
                }
                ForEach(0..<2, id: \.self) { stack in
                    Text(stack == 0 ? "Burst · 3 photos" : "Same moment · 3 photos")
                        .font(.callout.weight(.semibold))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .glassEffect(in: .capsule)
                        .offset(x: stack == 0 ? -140 : 140, y: 105)
                        .opacity(grouped ? 1 : 0)
                        .scaleEffect(grouped ? 1 : 0.8)
                }
            }
        } animation: { grouped in
            .spring(duration: 1.1, bounce: 0.25).delay(grouped ? 0.7 : 2.2)
        }
        .accessibilityHidden(true)
    }
}

/// Three takes; the sharpest, best-exposed one rises with a badge and its reasons.
private struct BestPickIllustration: View {
    private enum Phase: CaseIterable { case row, pick, reasons }
    private let reasons = ["Sharper", "Better exposure", "Higher resolution"]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        PhaseAnimator(reduceMotion ? [Phase.reasons] : Phase.allCases) { phase in
            let picked = phase != .row
            VStack(spacing: 30) {
                HStack(spacing: 22) {
                    MockPhoto(hue: 0.55, width: 160).blur(radius: 3)
                        .opacity(picked ? 0.5 : 1)
                        .scaleEffect(picked ? 0.9 : 1)
                    MockPhoto(hue: 0.55, width: 160)
                        .overlay(alignment: .top) {
                            if picked { BestBadge().offset(y: -16).transition(.scale(scale: 0.4).combined(with: .opacity)) }
                        }
                        .scaleEffect(picked ? 1.2 : 1)
                        .offset(y: picked ? -10 : 0)
                        .zIndex(1)
                    MockPhoto(hue: 0.55, width: 160).brightness(-0.35)
                        .opacity(picked ? 0.5 : 1)
                        .scaleEffect(picked ? 0.9 : 1)
                }
                HStack(spacing: 10) {
                    ForEach(reasons.indices, id: \.self) { index in
                        Label(reasons[index], systemImage: "checkmark")
                            .font(.callout.weight(.medium))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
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

/// Signal weights shift toward what the user keeps choosing.
private struct LearningIllustration: View {
    private let signals: [(name: String, before: Double, after: Double)] = [
        ("Faces in focus", 0.55, 0.92), ("Open eyes", 0.6, 0.85), ("Exposure", 0.7, 0.45), ("Resolution", 0.5, 0.28),
    ]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        PhaseAnimator(reduceMotion ? [true] : [false, true]) { learned in
            VStack(alignment: .leading, spacing: 16) {
                Label(learned ? "Learned from your choices" : "Default preferences", systemImage: "sparkles")
                    .font(.headline)
                    .contentTransition(.opacity)
                    .symbolEffect(.bounce, value: learned)
                ForEach(signals.indices, id: \.self) { index in
                    let signal = signals[index]
                    let value = learned ? signal.after : signal.before
                    HStack(spacing: 14) {
                        Text(signal.name).frame(width: 130, alignment: .leading)
                        Capsule()
                            .fill(.white.opacity(0.18))
                            .frame(width: 260, height: 10)
                            .overlay(alignment: .leading) {
                                Capsule().fill(.white).frame(width: 260 * value)
                            }
                        Image(systemName: signal.after > signal.before ? "arrow.up" : "arrow.down")
                            .frame(width: 18)
                            .opacity(learned ? 1 : 0)
                            .scaleEffect(learned ? 1 : 0.5)
                    }
                    .font(.callout)
                }
            }
            .padding(26)
            .glassEffect(in: .rect(cornerRadius: 26))
        } animation: { learned in
            .spring(duration: 1.2, bounce: 0.2).delay(learned ? 1.2 : 2.6)
        }
        .accessibilityHidden(true)
    }
}

private struct PromisesIllustration: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Promise(symbol: "lock.shield.fill", title: "Analyzed on this Mac",
                    detail: "No uploads, no accounts, no tracking.", delay: 0.15)
            Promise(symbol: "icloud.fill", title: "Made for iCloud Photos",
                    detail: "Photos downloads only what you're looking at.", delay: 0.3)
            Promise(symbol: "arrow.uturn.backward.circle.fill", title: "Nothing is lost by accident",
                    detail: "You confirm every deletion, and Recently Deleted keeps photos for 30 days.", delay: 0.45)
        }
        .padding(28)
        .frame(width: 520)
        .glassEffect(in: .rect(cornerRadius: 28))
    }
}

private struct Promise: View {
    let symbol: String
    let title: String
    let detail: String
    let delay: Double
    @State private var bounce = false

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            Image(systemName: symbol)
                .font(.title)
                .frame(width: 36)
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
    OnboardingView().environment(AppModel())
}
