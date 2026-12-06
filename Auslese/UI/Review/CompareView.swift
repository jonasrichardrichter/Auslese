//
//  CompareView.swift
//  Auslese
//
//  Created by Jonas Richard Richter on 05.12.26.
//  Copyright © 2026 Jonas Richard Richter.
//  SPDX-License-Identifier: GPL-3.0-or-later
//

import SwiftUI

/// The current pick next to the focused photo, both undimmed and as large as possible, and a filmstrip
/// for the rest when the group has more than these two. Both photos zoom and pan together.
struct CompareView: View {
    let group: PhotoGroup
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        let pick = group.photos.first { model.keeps($0.id, in: group) } ?? group.photos[0]
        let other =
            group.photos.first { $0.id == model.focusedPhoto && $0.id != pick.id }
            ?? group.photos.first { $0.id != pick.id } ?? pick

        VStack(spacing: 0) {
            MosaicView(
                photos: pick.id == other.id ? [pick] : [pick, other], group: group, rowCounts: 1...1, dims: false, zoom: $model.zoom)

            if group.photos.count > 2 { filmstrip }
        }
    }

    private var filmstrip: some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 8) {  // large groups: thumbnails load and cancel as they scroll
                ForEach(Array(group.photos.enumerated()), id: \.element.id) { index, photo in
                    let keep = model.keeps(photo.id, in: group)
                    PhotoImage(id: photo.id, maxPixel: 200, cornerRadius: 5, fill: true)
                        .frame(width: 56 * model.aspectRatio(of: photo.id), height: 56)
                        .dimmed(!keep)
                        .padding(3)
                        .overlay {
                            RoundedRectangle(cornerRadius: 7)
                                .strokeBorder(Color.brand, lineWidth: model.focusedPhoto == photo.id ? 2 : 0)
                        }
                        .contentShape(.rect)
                        .onTapGesture { model.focusedPhoto = photo.id }
                        .help(photo.standingTitle)
                        .accessibilityElement()
                        .accessibilityLabel(
                            photo.spokenDescription(
                                rank: index + 1, of: group.photos.count, keep: keep, learned: model.preferences.learned, fun: model.showsFun(photo))
                        )
                        .accessibilityAddTraits(model.focusedPhoto == photo.id ? [.isButton, .isSelected] : .isButton)
                        .accessibilityAction { model.focusedPhoto = photo.id }
                }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 12)
        }
        .scrollIndicators(.hidden)
        .defaultScrollAnchor(.center, for: .alignment)  // centered while it fits, else scrolls from the leading edge
        .fixedSize(horizontal: false, vertical: true)  // only as tall as the thumbnails; the photos get the rest
    }
}

#Preview("Compare", traits: .fixedLayout(width: 960, height: 640)) {
    CompareView(group: PreviewSource.groups[0]).environment(AppModel.preview())
}

#Preview("Compare, two photos", traits: .fixedLayout(width: 960, height: 640)) {
    CompareView(group: PreviewSource.groups[2]).environment(AppModel.preview())
}
