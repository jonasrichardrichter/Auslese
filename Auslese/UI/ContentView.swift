//
//  ContentView.swift
//  Auslese
//
//  Created by Jonas Richard Richter on 05.12.26.
//  Copyright © 2026 Jonas Richard Richter.
//  SPDX-License-Identifier: GPL-3.0-or-later
//

import SwiftUI

struct ContentView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Group {
            switch model.screen {
            case .onboarding: OnboardingView()
            case .access: AccessView()
            case .review: ReviewView()
            }
        }
        .frame(minWidth: model.screen == .onboarding ? 720 : 920, minHeight: model.screen == .onboarding ? 520 : 620)
        .tint(Color.brand)
        .onChange(of: model.screen == .onboarding) { _, onboarding in
            NSApp.keyWindow?.animateResize(to: onboarding ? WindowSize.onboarding : WindowSize.app)
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            model.refreshAccess()
        }
        .alert("Something Went Wrong", isPresented: Binding(get: { model.errorMessage != nil }, set: { if !$0 { model.errorMessage = nil } })) {
        } message: {
            Text(model.errorMessage ?? "")
        }
    }
}

struct AccessView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ContentUnavailableView {
            Label("Access to Photos", systemImage: "photo.on.rectangle.angled")
        } description: {
            Text("Auslese looks for similar shots in your Photos library, including iCloud Photos. Everything is analyzed on this Mac.")
        } actions: {
            if model.canAskForAccess {
                Button("Continue", systemImage: "photo.badge.checkmark") { Task { await model.requestAccess() } }
                    .buttonStyle(VividButtonStyle())
            } else {
                Button("Open Privacy Settings", systemImage: "gearshape") {
                    NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Photos")!)
                }
                .buttonStyle(VividButtonStyle())
            }
        }
        .vividBackground()
    }
}

extension NSWindow {
    /// Resizes around the current center and stays on screen; leaves full-screen windows alone.
    func animateResize(to size: CGSize) {
        guard !styleMask.contains(.fullScreen), let visible = screen?.visibleFrame else { return }
        let (width, height) = (min(size.width, visible.width), min(size.height, visible.height))
        let x = min(max(frame.midX - width / 2, visible.minX), visible.maxX - width)
        let y = min(max(frame.midY - height / 2, visible.minY), visible.maxY - height)
        setFrame(NSRect(x: x, y: y, width: width, height: height), display: true, animate: true)
    }
}

#Preview("Access", traits: .fixedLayout(width: 1000, height: 640)) {
    AccessView().environment(AppModel.preview())
}

#Preview("Content", traits: .fixedLayout(width: 1240, height: 820)) {
    ContentView().environment(AppModel.preview())
}
