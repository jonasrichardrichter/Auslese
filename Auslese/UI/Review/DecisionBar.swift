//
//  DecisionBar.swift
//  Auslese
//
//  Created by Jonas Richard Richter on 05.12.26.
//  Copyright © 2026 Jonas Richard Richter.
//  SPDX-License-Identifier: GPL-3.0-or-later
//

import SwiftUI

/// Floating Liquid Glass controls for the current group. The only place keyboard hints are shown.
/// One neutral control for the verdict, a neutral reset and a single accent: Done.
struct DecisionBar: View {
    let group: PhotoGroup
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var warnings = 0

    var body: some View {
        let keep = model.focusedPhoto.map { model.keeps($0, in: group) } ?? true
        let deletesAll = group.photos.allSatisfy { !model.keeps($0.id, in: group) }

        GlassEffectContainer(spacing: 10) {
            HStack(spacing: 12) {
                ViewThatFits(in: .horizontal) {
                    VerdictSwitch(keep: keep, compact: false) { model.setKeep($0) }
                    VerdictSwitch(keep: keep, compact: true) { model.setKeep($0) }
                }
                Spacer(minLength: 12)
                if deletesAll {  // safety: easy to miss in a large group
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                        .symbolEffect(.wiggle, options: .nonRepeating, value: warnings)  // pops in, then wiggles once
                        .transition(.scale(scale: 0.4).combined(with: .opacity))
                        .onAppear { if !reduceMotion { warnings += 1 } }
                        .help(.decisionAllDeleted)
                        .accessibilityLabel(.decisionAllDeleted)
                }
                Button(action: model.reset) {
                    HStack(spacing: 6) {
                        Image(systemName: "arrow.counterclockwise")
                        KeyCap("R")
                    }
                }
                .buttonStyle(.glass)
                .tint(nil)  // neutral, not the app-wide brand tint
                .help(.decisionResetHelp)
                .accessibilityLabel(.actionReset)
                Button(action: model.accept) {
                    HStack(spacing: 8) {
                        Text(model.isDone(group) ? .actionNextGroup : .actionDone).fontWeight(.semibold)
                        KeyCap("↩")
                    }
                }
                .buttonStyle(.glassProminent)
                .tint(Color.brand)
                .fixedSize()
            }
            .animation(reduceMotion ? nil : .spring(duration: 0.35, bounce: 0.45), value: deletesAll)
        }
        .controlSize(.large)
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
    }
}

/// Keep / Delete for the focused photo as one glass capsule with a sliding selection.
/// Never squeezes: the compact variant drops the words. Keys show only in the decision bar.
struct VerdictSwitch: View {
    let keep: Bool
    var compact = false
    var showsKeys = true
    let set: (Bool) -> Void
    @Namespace private var selection

    var body: some View {
        HStack(spacing: 2) {
            option(.actionKeep, symbol: "checkmark", key: "K", selected: keep) { set(true) }
            option(.actionDelete, symbol: "trash", key: "D", selected: !keep) { set(false) }
        }
        .padding(3)
        .glassEffect(in: .capsule)
        .fixedSize()
        .animation(.snappy(duration: 0.25), value: keep)
    }

    private func option(_ title: LocalizedStringResource, symbol: String, key: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: symbol)
                if !compact { Text(title) }
                if showsKeys { KeyCap(key) }
            }
            .lineLimit(1)
            .fontWeight(selected ? .semibold : .regular)
            .foregroundStyle(selected ? .primary : .secondary)
            .padding(.horizontal, compact ? 10 : 12)
            .padding(.vertical, 6)
            .background {
                if selected {
                    Capsule().fill(.primary.opacity(0.1)).matchedGeometryEffect(id: "selection", in: selection)
                }
            }
            .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .help(title)
        .accessibilityLabel(title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

#Preview("Decision bar", traits: .fixedLayout(width: 900, height: 90)) {
    ZStack(alignment: .bottom) {
        Color(nsColor: .windowBackgroundColor)
        DecisionBar(group: PreviewSource.groups[0])
    }
    .environment(AppModel.preview())
    .tint(Color.brand)  // like the app
}

#Preview("Decision bar, narrow", traits: .fixedLayout(width: 440, height: 90)) {
    DecisionBar(group: PreviewSource.groups[0])
        .environment(AppModel.preview())
        .tint(Color.brand)
}
