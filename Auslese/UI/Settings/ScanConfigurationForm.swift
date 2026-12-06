//
//  ScanConfigurationForm.swift
//  Auslese
//
//  Created by Jonas Richard Richter on 05.12.26.
//  Copyright © 2026 Jonas Richard Richter.
//  SPDX-License-Identifier: GPL-3.0-or-later
//

import SwiftUI

/// What Auslese scans: album, time range and grouping, as cards on onboarding's vivid gradient.
/// Album and time range start folded to their current choice (all photos, any time), so the step fits
/// without scrolling; only grouping is open. Settings → Scanning shows the same choices as a grouped form.
/// Changes apply on their own.
struct ScanConfigurationForm: View {
    private enum Part { case photos, time }

    /// Selection color: white on the onboarding gradient, brand indigo elsewhere.
    var accent = Color.brand
    var collapsedCount = 7

    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showAllCollections = false
    @State private var expanded: Set<Part> = []

    var body: some View {
        @Bindable var model = model
        VStack(alignment: .leading, spacing: 26) {
            let album = model.settings.collectionID.flatMap { id in model.collections.first { $0.id == id }?.title }
            section(
                .scanOptionsSectionPhotos, systemImage: "photo.on.rectangle", folding: .photos,
                choice: album ?? String(localized: .scanOptionsAllPhotos)
            ) {
                let visible = showAllCollections ? model.collections : Array(model.collections.prefix(collapsedCount))
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 170), spacing: 10)], spacing: 10) {
                    ChoiceCard(
                        title: Text(.scanOptionsAllPhotos), subtitle: Text(.scanOptionsAllPhotosDetail), symbol: "photo.on.rectangle.angled",
                        selected: model.settings.collectionID == nil, accent: accent
                    ) { model.settings.collectionID = nil }
                    ForEach(visible) { collection in
                        ChoiceCard(
                            title: Text(collection.title), subtitle: Text(.scanOptionsAlbumPhotoCount(count: collection.count)),
                            symbol: collection.symbol, selected: model.settings.collectionID == collection.id, accent: accent
                        ) {
                            model.settings.collectionID = collection.id
                        }
                    }
                }
                if model.collections.count > collapsedCount {
                    Button(showAllCollections ? .scanOptionsAlbumsShowFewer : .scanOptionsAlbumsShowAll(count: model.collections.count)) {
                        withAnimation(reduceMotion ? nil : .snappy) { showAllCollections.toggle() }
                    }
                    .buttonStyle(.glass)
                    .tint(nil)
                    .controlSize(.small)
                }
            }

            section(.scanOptionsSectionTime, systemImage: "calendar", folding: .time, choice: String(localized: model.settings.dateRange.title)) {
                HStack(spacing: 8) {
                    ForEach(AppSettings.DateRange.allCases) { range in
                        Chip(title: range.title, selected: model.settings.dateRange == range, accent: accent) {
                            withAnimation(reduceMotion ? nil : .snappy) { model.settings.dateRange = range }
                        }
                    }
                }
                if model.settings.dateRange == .custom {
                    HStack(spacing: 10) {
                        DatePicker(.scanOptionsDateFrom, selection: $model.settings.customStart, displayedComponents: .date)
                        DatePicker(
                            .scanOptionsDateTo, selection: $model.settings.customEnd, in: model.settings.customStart..., displayedComponents: .date)
                    }
                    .datePickerStyle(.field)
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }

            section(.groupingHeader, systemImage: "square.stack.3d.up") {
                HStack(spacing: 10) {
                    ForEach(GroupingMode.allCases) { mode in
                        ChoiceCard(
                            title: Text(mode.title), subtitle: Text(mode.detail), symbol: mode.symbol,
                            selected: model.settings.grouping == mode, accent: accent, minHeight: 84
                        ) { model.settings.grouping = mode }
                    }
                }
            }
        }
    }

    /// A titled section; with `folding`, a row with the current `choice` that opens to the choices.
    private func section(
        _ title: LocalizedStringResource, systemImage: String, folding part: Part? = nil, choice: String = "",
        @ViewBuilder content: () -> some View
    ) -> some View {
        let open = part.map(expanded.contains) ?? true
        let header = Label(title, systemImage: systemImage)
            .font(.headline.width(.expanded))
            .foregroundStyle(accent)
        return VStack(alignment: .leading, spacing: 12) {
            if let part {
                Button {
                    withAnimation(reduceMotion ? nil : .snappy) { expanded.formSymmetricDifference([part]) }
                } label: {
                    HStack(spacing: 10) {
                        header
                        Spacer(minLength: 12)
                        Text(verbatim: choice)
                            .lineLimit(1)
                            .foregroundStyle(.secondary)
                        Image(systemName: "chevron.right")
                            .foregroundStyle(.secondary)
                            .rotationEffect(.degrees(open ? 90 : 0))
                    }
                    .padding(12)
                    .background(Color.secondary.opacity(0.08), in: .rect(cornerRadius: 12))
                    .contentShape(.rect(cornerRadius: 12))
                }
                .buttonStyle(.plain)
            } else {
                header
            }
            if open {
                content().transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A selectable card: icon, title, detail and a check when chosen.
private struct ChoiceCard: View {
    let title: Text
    let subtitle: Text
    let symbol: String
    let selected: Bool
    var accent = Color.brand
    var minHeight: CGFloat = 60
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: symbol)
                    .font(.title3)
                    .foregroundStyle(selected ? accent : .secondary)
                    .frame(width: 26)
                VStack(alignment: .leading, spacing: 2) {
                    title.font(.headline).lineLimit(1)
                    subtitle.font(.caption).foregroundStyle(.secondary).lineLimit(3)
                }
                Spacer(minLength: 0)
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(selected ? accent : Color.secondary.opacity(0.4))
                    .contentTransition(.symbolEffect(.replace))
            }
            .padding(12)
            .frame(maxWidth: .infinity, minHeight: minHeight, alignment: .topLeading)
            .background(selected ? accent.opacity(0.12) : Color.secondary.opacity(0.08), in: .rect(cornerRadius: 12))
            .overlay {
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(selected ? accent : Color.secondary.opacity(0.25), lineWidth: selected ? 2 : 1)
            }
            .contentShape(.rect(cornerRadius: 12))
        }
        .buttonStyle(.plain)
        .animation(.snappy(duration: 0.2), value: selected)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

private struct Chip: View {
    let title: LocalizedStringResource
    let selected: Bool
    var accent = Color.brand
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.callout.weight(.medium))
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .foregroundStyle(selected ? (accent == .white ? Color.black : .white) : .primary)
                .glassEffect(selected ? .regular.tint(accent).interactive() : .regular.interactive(), in: .capsule)
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

#Preview("Scan configuration", traits: .fixedLayout(width: 640, height: 400)) {
    ScanConfigurationForm().padding(24).environment(AppModel.preview())
}
