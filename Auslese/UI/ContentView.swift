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
        @Bindable var model = model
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
            // The main window, also when Settings is in front (Help → Welcome to Auslese).
            NSApp.windows.first { $0.identifier?.rawValue == "main" }?.animateResize(to: onboarding ? WindowSize.onboarding : WindowSize.app)
        }
        .logExporter(isPresented: $model.exportingLogs)
        .alert(.errorTitle, item: $model.errorMessage) { _ in
        } message: { message in
            Text(message)
        }
    }
}

struct AccessView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL

    var body: some View {
        ContentUnavailableView {
            Label(.accessTitle, systemImage: "photo.on.rectangle.angled")
        } description: {
            Text(.accessMessage)
        } actions: {
            if model.canAskForAccess {
                Button(.actionContinue, systemImage: "photo.badge.checkmark") { Task { await model.requestAccess() } }
                    .buttonStyle(VividButtonStyle())
            } else {
                Button(.accessOpenSettings, systemImage: "gearshape") {
                    openURL(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Photos")!)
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
