//
//  Filmstrip.swift
//  Auslese
//
//  Created by Jonas Richard Richter on 05.12.26.
//  Copyright © 2026 Jonas Richard Richter.
//  SPDX-License-Identifier: GPL-3.0-or-later
//

import SwiftUI

/// Every photo of the group as a thumbnail under Compare; clicking one puts it next to the pick.
struct Filmstrip: View {
    let group: PhotoGroup
    @Environment(AppModel.self) private var model

    var body: some View {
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

#Preview("Filmstrip", traits: .fixedLayout(width: 480, height: 90)) {
    Filmstrip(group: PreviewSource.groups[0]).environment(AppModel.preview())
}
