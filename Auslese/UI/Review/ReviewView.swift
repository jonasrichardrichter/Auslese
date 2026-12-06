//
//  ReviewView.swift
//  Auslese
//
//  Created by Jonas Richard Richter on 05.12.26.
//  Copyright © 2026 Jonas Richard Richter.
//  SPDX-License-Identifier: GPL-3.0-or-later
//

import SwiftUI

struct ReviewView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        @Bindable var model = model
        NavigationSplitView {
            GroupList()
                .navigationSplitViewColumnWidth(min: 240, ideal: 280, max: 360)
        } detail: {
            if let group = model.currentGroup {
                GroupDetail(group: group)
            } else if model.groups.isEmpty, model.isUpdating || model.progress != nil {
                LoadingView()
            } else if model.groups.isEmpty {
                AllClearView()
            } else {
                ContentUnavailableView(.reviewEmpty, systemImage: "square.stack")
            }
        }
        .overlay {
            if model.inspecting, let group = model.currentGroup,
                let index = group.photos.firstIndex(where: { $0.id == model.focusedPhoto })
            {
                InspectView(photo: group.photos[index], rank: index + 1, group: group)
                    .transition(.opacity)
            }
        }
        .overlay {
            if let summary = model.celebration {
                CelebrationView(summary: summary).transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.96)))
            }
        }
        .animation(.easeOut(duration: 0.15), value: model.inspecting)
        .animation(.easeOut(duration: 0.2), value: model.celebration)
        .sheet(isPresented: $model.confirming) { ConfirmView() }
    }
}

/// Spins until the library is read and the first groups are ready.
struct LoadingView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(spacing: 16) {
            ProgressView()
                .controlSize(.large)
            VStack(spacing: 4) {
                Text(.reviewScanningTitle)
                    .font(.title3.weight(.semibold).width(.expanded))
                Text(
                    model.progress.map { .scanStatusAnalyzing(done: $0.done.formatted(), total: $0.total.formatted()) }
                        ?? .reviewScanningReading
                )
                .foregroundStyle(.secondary)
                .monospacedDigit()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

#Preview("Review", traits: .fixedLayout(width: 1240, height: 820)) {
    ReviewView().environment(AppModel.preview())
}

#Preview("Loading", traits: .fixedLayout(width: 700, height: 500)) {
    LoadingView().environment(AppModel.preview(empty: true))
}
