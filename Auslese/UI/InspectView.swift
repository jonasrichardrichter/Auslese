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
                HStack(spacing: 12) {
                    RankBadge(rank: rank)
                    Explanation(photo: photo)
                    Label(status, systemImage: statusSymbol)
                        .foregroundStyle(.secondary)
                        .fixedSize()
                    Button("Close", systemImage: "xmark") { model.inspecting = false }
                        .labelStyle(.iconOnly)
                        .keyboardShortcut(.cancelAction)
                }
                .padding(14)
                .glassEffect(in: .rect(cornerRadius: 18))

                Spacer()

                HStack(spacing: 16) {
                    Button { model.setKeep(true) } label: { KeyHint(keys: ["K"], action: "Keep") }
                        .tint(keep ? .green : nil)
                    Button { model.setKeep(false) } label: { KeyHint(keys: ["D"], action: "Delete") }
                        .tint(keep ? nil : .red)
                    Divider().frame(height: 20)
                    KeyHint(keys: ["←", "→"], action: "Photo").foregroundStyle(.secondary)
                    KeyHint(keys: ["esc"], action: "Close").foregroundStyle(.secondary)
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

    private var statusSymbol: String {
        switch model.availability[photo.id] {
        case .iCloud: "icloud"
        case .downloading: "icloud.and.arrow.down"
        case .failed: "exclamationmark.icloud"
        case .local, nil: "desktopcomputer"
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
