//
//  LearningPane.swift
//  Auslese
//
//  Created by Jonas Richard Richter on 05.12.26.
//  Copyright © 2026 Jonas Richard Richter.
//  SPDX-License-Identifier: GPL-3.0-or-later
//

import SwiftUI

/// What Auslese learned from finished groups: the personal style first, then the signals, in words.
struct LearningPane: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let learned = Signal.allCases.filter { $0.isLearned && model.preferences.emphasis($0) != .usual }
        let bias = model.preferences.groupingBias
        let nothingLearned = model.preferences.learnedGroups == 0 && model.preferences.misfireStrictness == 0

        Form {
            Section { StyleCard() }
            AgreementSection()
            Section {
                if nothingLearned {
                    Text(.settingsLearningEmpty)
                        .foregroundStyle(.secondary)
                } else {
                    if learned.isEmpty {
                        Text(.settingsLearningMatchesDefaults).foregroundStyle(.secondary)
                    }
                    ForEach(learned) { signal in
                        let emphasis = model.preferences.emphasis(signal)
                        LabeledContent {
                            Label(emphasis.title, systemImage: emphasis == .more ? "arrow.up" : "arrow.down")
                                .foregroundStyle(emphasis == .more ? Color.green : Color.orange)
                        } label: {
                            Label(signal.title, systemImage: signal.symbol)
                        }
                    }
                    if abs(bias) > 0.02 {
                        LabeledContent {
                            Text(bias > 0 ? .settingsLearningGroupsMore : .settingsLearningGroupsLess)
                        } label: {
                            Label(.groupingHeader, systemImage: "square.stack.3d.up")
                        }
                    }
                    if model.preferences.misfireStrictness > 0 {
                        LabeledContent {
                            Text(.settingsLearningMisfiresStricter)
                        } label: {
                            Label(GroupKind.misfire.title, systemImage: GroupKind.misfire.symbol)
                        }
                    }
                }
            } header: {
                Label(.settingsLearningHeader, systemImage: "sparkles")
            } footer: {
                HStack(alignment: .firstTextBaseline) {
                    if model.preferences.learnedGroups > 0 {
                        Text(.settingsLearningBasedOn(count: model.preferences.learnedGroups))
                    }
                    Spacer()
                    Button(.settingsLearningReset, systemImage: "arrow.counterclockwise", action: model.resetLearning)
                        .buttonStyle(.glass)
                        .disabled(nothingLearned)
                }
            }
        }
        .settingsPane()
    }
}

/// The personal style, large: what it does, and how far it is from starting or what it learned from.
private struct StyleCard: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let needed = StyleModel.minimumGroups
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                Image(systemName: Signal.style.symbol)
                    .font(.system(size: 28, weight: .semibold))
                    .foregroundStyle(Color.brand)
                    .frame(width: 60, height: 60)
                    .glassEffect(.regular.tint(Color.brand.opacity(0.2)), in: .rect(cornerRadius: 16))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(.settingsLearningStyle)
                        .font(.title2.weight(.bold).width(.expanded))
                    Group {
                        if let style = model.style {
                            Text(.settingsLearningStyleActive(count: style.groups))
                        } else {
                            Text(.settingsLearningStyleWaiting(count: max(1, needed - model.styleGroups)))
                        }
                    }
                    .font(.headline)
                    .foregroundStyle(model.style == nil ? Color.secondary : Color.brand)
                }
            }
            if model.style == nil, model.styleGroups > 0 {  // at 0 the bar is a lone dot
                ProgressView(value: Double(min(model.styleGroups, needed)), total: Double(needed))
                    .tint(Color.brand)
                    .accessibilityHidden(true)  // the line above says how many groups are left
            }
            Text(.settingsLearningStyleExplanation)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 10)
        .accessibilityElement(children: .combine)
    }
}

/// Whether learning works, in the user's own numbers: how often the latest photo groups kept exactly the suggestion.
private struct AgreementSection: View {
    @Environment(AppModel.self) private var model
    /// Fewer groups make a share that jumps around.
    static let minimumGroups = 10

    var body: some View {
        let (latest, before) = model.agreement
        if latest.groups >= Self.minimumGroups {
            Section {
                LabeledContent {
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(.settingsLearningAgreementValue(count: latest.agreed, groups: latest.groups))
                            .monospacedDigit()
                        if before.groups >= Self.minimumGroups {
                            Text(.settingsLearningAgreementBefore(count: before.agreed, groups: before.groups))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                    }
                } label: {
                    Label(.settingsLearningAgreementTitle, systemImage: "checkmark.circle")
                }
            } footer: {
                Text(.settingsLearningAgreementFooter)
            }
        }
    }
}

#Preview("Learning") {
    LearningPane().environment(AppModel.preview())
}

#Preview("Learned") {
    LearningPane().environment(AppModel.preview(learned: true))
}
