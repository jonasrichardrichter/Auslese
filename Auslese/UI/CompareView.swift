import SwiftUI

/// The current pick on the left, the focused photo on the right, a filmstrip to move through the rest.
struct CompareView: View {
    let group: PhotoGroup
    @Environment(AppModel.self) private var model

    var body: some View {
        let ranks = Dictionary(uniqueKeysWithValues: group.photos.enumerated().map { ($1.id, $0 + 1) })
        let pick = group.photos.first { model.keeps($0.id, in: group) } ?? group.photos[0]
        let other = group.photos.first { $0.id == model.focusedPhoto && $0.id != pick.id }
            ?? group.photos.first { $0.id != pick.id } ?? pick

        VStack(spacing: 0) {
            HStack(spacing: 20) {
                PhotoCard(photo: pick, rank: ranks[pick.id] ?? 1, group: group, maxPixel: AppModel.fullPixel)
                PhotoCard(photo: other, rank: ranks[other.id] ?? 1, group: group, maxPixel: AppModel.fullPixel)
            }
            .padding(24)

            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(group.photos) { photo in
                        let keep = model.keeps(photo.id, in: group)
                        PhotoImage(id: photo.id, maxPixel: 200, cornerRadius: 4)
                            .frame(width: 76, height: 56)
                            .opacity(keep ? 1 : 0.35)
                            .padding(3)
                            .overlay {
                                RoundedRectangle(cornerRadius: 6)
                                    .strokeBorder(.tint, lineWidth: model.focusedPhoto == photo.id ? 2 : 0)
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
