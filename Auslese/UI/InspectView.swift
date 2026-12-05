import SwiftUI

/// Full-window inspection. Click to toggle between fit and 100 %, Escape or Space to close.
struct InspectView: View {
    let photo: RankedPhoto
    let rank: Int
    let group: PhotoGroup

    @Environment(AppModel.self) private var model
    @Environment(\.displayScale) private var displayScale
    @State private var image: CGImage?
    @State private var zoomed = false

    var body: some View {
        let keep = model.keeps(photo.id, in: group)
        ZStack {
            Rectangle().fill(.black).ignoresSafeArea()

            if let image {
                if zoomed {
                    ScrollView([.horizontal, .vertical]) {
                        Image(decorative: image, scale: displayScale)
                            .onTapGesture { zoomed = false }
                    }
                    .defaultScrollAnchor(.center)
                } else {
                    Image(decorative: image, scale: 1)
                        .resizable()
                        .scaledToFit()
                        .padding(24)
                        .onTapGesture { zoomed = true }
                }
            } else if case .downloading(let progress) = model.availability[photo.id] {
                ProgressView(value: progress) { Text("Downloading from iCloud…") }
                    .frame(width: 220)
            } else {
                ProgressView()
            }

            VStack {
                HStack(alignment: .top, spacing: 12) {
                    RankBadge(rank: rank)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(photo.standingTitle).font(.headline)
                        Text(photo.explanation).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text(status).foregroundStyle(.secondary)
                    Button("Close", systemImage: "xmark") { model.inspecting = false }
                        .labelStyle(.iconOnly)
                        .keyboardShortcut(.cancelAction)
                }
                .padding(14)
                .glassEffect(in: .rect(cornerRadius: 18))

                Spacer()

                HStack(spacing: 16) {
                    Button("Keep", systemImage: "checkmark.circle") { model.setKeep(true) }
                        .tint(keep ? .green : nil)
                    Button("Delete", systemImage: "trash") { model.setKeep(false) }
                        .tint(keep ? nil : .red)
                    Divider().frame(height: 20)
                    Text(zoomed ? "100 %" : "Fit").monospacedDigit().foregroundStyle(.secondary)
                }
                .buttonStyle(.glass)
                .controlSize(.large)
                .padding(10)
                .glassEffect(in: .capsule)
            }
            .padding(20)
        }
        .environment(\.colorScheme, .dark)
        .task(id: photo.id) {
            (image, zoomed) = (nil, false)
            image = await model.image(photo.id, maxPixel: AppModel.inspectPixel)
        }
    }

    private var status: String {
        switch model.availability[photo.id] {
        case .iCloud: "In iCloud"
        case .downloading(let progress): "Downloading \(progress.formatted(.percent.precision(.fractionLength(0))))"
        case .failed: "Couldn't download"
        case .local, nil: "On this Mac"
        }
    }
}
