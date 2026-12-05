//
//  CompareView.swift
//  Auslese
//
//  Created by Jonas Richard Richter on 05.12.26.
//  Copyright © 2026 Jonas Richard Richter.
//  SPDX-License-Identifier: GPL-3.0-or-later
//

import SwiftUI

/// The current pick next to the focused photo, both as large as possible, and a filmstrip for the rest.
struct CompareView: View {
    let group: PhotoGroup
    @Environment(AppModel.self) private var model

    var body: some View {
        let pick = group.photos.first { model.keeps($0.id, in: group) } ?? group.photos[0]
        let other =
            group.photos.first { $0.id == model.focusedPhoto && $0.id != pick.id }
            ?? group.photos.first { $0.id != pick.id } ?? pick

        VStack(spacing: 0) {
            MosaicView(photos: pick.id == other.id ? [pick] : [pick, other], group: group, rowCounts: 1...1)

            ScrollView(.horizontal) {
                LazyHStack(spacing: 8) {  // large groups: thumbnails load and cancel as they scroll
                    ForEach(group.photos) { photo in
                        let keep = model.keeps(photo.id, in: group)
                        PhotoImage(id: photo.id, maxPixel: 200, cornerRadius: 5, fill: true)
                            .frame(width: 56 * model.aspectRatio(of: photo.id), height: 56)
                            .opacity(keep ? 1 : 0.35)
                            .padding(3)
                            .overlay {
                                RoundedRectangle(cornerRadius: 7)
                                    .strokeBorder(Color.brand, lineWidth: model.focusedPhoto == photo.id ? 2 : 0)
                            }
                            .contentShape(.rect)
                            .onTapGesture { model.focusedPhoto = photo.id }
                            .help(photo.standingTitle)
                    }
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 12)
            }
            .scrollIndicators(.hidden)
        }
    }
}

#Preview("Compare", traits: .fixedLayout(width: 960, height: 640)) {
    CompareView(group: PreviewSource.groups[0]).environment(AppModel.preview())
}
