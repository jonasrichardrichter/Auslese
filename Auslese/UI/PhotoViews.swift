import SwiftUI

/// Loads a photo through the model (local first, iCloud when needed).
/// `fill` is for frames that already have the photo's aspect ratio: no letterboxing, rounded cell.
struct PhotoImage: View {
    let id: String
    let maxPixel: Int
    var cornerRadius: CGFloat = 6
    var fill = false

    @Environment(AppModel.self) private var model
    @State private var image: CGImage?
    @State private var failed = false

    var body: some View {
        Color.clear
            .overlay {
                if let image {
                    Image(decorative: image, scale: 1)
                        .resizable()
                        .aspectRatio(contentMode: fill ? .fill : .fit)
                        .clipShape(.rect(cornerRadius: fill ? 0 : cornerRadius))
                } else if failed {
                    Image(systemName: "photo.badge.exclamationmark").foregroundStyle(.tertiary).font(.title2)
                } else {
                    ProgressView().controlSize(.small)
                }
            }
            .background(fill ? Color.secondary.opacity(0.08) : .clear)
            .clipShape(.rect(cornerRadius: fill ? cornerRadius : 0))
            .task(id: "\(id)@\(maxPixel)") {
                (image, failed) = (nil, false)
                image = await model.image(id, maxPixel: maxPixel)
                failed = image == nil
            }
    }
}

/// Rank number: gold with a star for the winner, quiet glass for the rest.
struct RankBadge: View {
    let rank: Int

    var body: some View {
        if rank == 1 {
            Image(systemName: "star.fill")
                .font(.caption.weight(.bold))
                .foregroundStyle(.black)
                .frame(width: 26, height: 26)
                .background(Color.gold, in: .circle)
                .shadow(color: .black.opacity(0.25), radius: 4, y: 2)
                .accessibilityLabel("Rank 1")
        } else {
            Text(rank, format: .number)
                .font(.caption.weight(.semibold))
                .monospacedDigit()
                .frame(minWidth: 26, minHeight: 26)
                .glassEffect(in: .circle)
                .accessibilityLabel("Rank \(rank)")
        }
    }
}

/// "★ Best", "👍 Good" or "↘ Weaker" as a colored tag.
struct StandingTag: View {
    let standing: Standing
    let title: String

    var body: some View {
        Label(title, systemImage: standing.symbol)
            .font(.caption.weight(.bold))
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .foregroundStyle(standing == .best ? Color.black : standing.color)
            .background(standing == .best ? standing.color : standing.color.opacity(0.18), in: .capsule)
    }
}

/// Shown only when a photo isn't fully on this Mac.
struct AvailabilityBadge: View {
    let id: String
    @Environment(AppModel.self) private var model

    var body: some View {
        switch model.availability[id] {
        case .iCloud:
            icon("icloud").help("In iCloud. Downloads when you look closer.")
        case .downloading(let progress):
            ProgressView(value: progress)
                .progressViewStyle(.circular)
                .controlSize(.mini)
                .padding(6)
                .glassEffect(in: .circle)
                .help("Downloading from iCloud…")
        case .failed:
            icon("exclamationmark.icloud").help("Couldn't download from iCloud.")
        case .local, nil:
            EmptyView()
        }
    }

    private func icon(_ name: String) -> some View {
        Image(systemName: name)
            .font(.caption.weight(.semibold))
            .frame(width: 24, height: 24)
            .glassEffect(in: .circle)
    }
}

/// Keep or delete; click to flip.
struct VerdictBadge: View {
    let keep: Bool
    let toggle: () -> Void

    var body: some View {
        Button(action: toggle) {
            Image(systemName: keep ? "checkmark.circle.fill" : "trash.circle.fill")
                .font(.title2)
                .symbolRenderingMode(.palette)
                .foregroundStyle(.white, keep ? Color.green : Color.red)
                .contentTransition(.symbolEffect(.replace))
        }
        .buttonStyle(.plain)
        .help(keep ? "Keeping. Click to delete (D)." : "Deleting. Click to keep (K).")
        .accessibilityLabel(keep ? "Keep" : "Delete")
    }
}

/// Standing tag plus reasons as glass chips (the onboarding's design). Chips drop from the end when space is tight.
struct Explanation: View {
    let photo: RankedPhoto

    var body: some View {
        HStack(spacing: 8) {
            StandingTag(standing: photo.standing, title: photo.standingTitle)
            if photo.reasons.isEmpty {
                Text(photo.fallbackReason).font(.callout).foregroundStyle(.secondary).lineLimit(1)
            } else {
                ViewThatFits(in: .horizontal) {
                    ForEach((1...photo.reasons.count).reversed(), id: \.self) { count in
                        chips(Array(photo.reasons.prefix(count)))
                    }
                    Color.clear.frame(width: 0, height: 0)
                }
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }

    private func chips(_ reasons: [Reason]) -> some View {
        GlassEffectContainer(spacing: 6) {
            HStack(spacing: 6) {
                ForEach(reasons, id: \.self) { reason in
                    Label(reason.text, systemImage: photo.standing == .best ? "checkmark" : "xmark")
                        .font(.caption.weight(.medium))
                        .lineLimit(1)
                        .fixedSize()
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .glassEffect(in: .capsule)
                        .help(reason.text)
                }
            }
        }
    }
}

/// A photo at its own aspect ratio with rank, verdict, iCloud status and reasons.
/// The parent sizes it from `Mosaic`: image height plus `captionHeight`.
struct PhotoCard: View {
    static let captionHeight: CGFloat = 34

    let photo: RankedPhoto
    let rank: Int
    let group: PhotoGroup
    var maxPixel = 1024

    @Environment(AppModel.self) private var model

    var body: some View {
        let keep = model.keeps(photo.id, in: group)
        let focused = model.focusedPhoto == photo.id
        VStack(alignment: .leading, spacing: 8) {
            PhotoImage(id: photo.id, maxPixel: maxPixel, cornerRadius: 10, fill: true)
                .opacity(keep ? 1 : 0.35)
                .overlay(alignment: .topLeading) { RankBadge(rank: rank).padding(10) }
                .overlay(alignment: .topTrailing) { AvailabilityBadge(id: photo.id).padding(10) }
                .overlay(alignment: .bottomTrailing) {
                    VerdictBadge(keep: keep) { model.setKeep(!keep, photo: photo.id) }.padding(10)
                }
                .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(Color.brand, lineWidth: focused ? 3 : 0) }
                .shadow(color: .black.opacity(focused ? 0.25 : 0.1), radius: focused ? 12 : 5, y: 3)
                .contentShape(.rect)
                .onTapGesture(count: 2) {
                    model.focusedPhoto = photo.id
                    model.inspecting = true
                }
                .onTapGesture { model.focusedPhoto = photo.id }
            Explanation(photo: photo)
                .frame(height: Self.captionHeight - 8)
        }
        .animation(.snappy(duration: 0.2), value: keep)
        .contextMenu {
            Button("Keep") { model.setKeep(true, photo: photo.id) }
            Button("Delete") { model.setKeep(false, photo: photo.id) }
            Divider()
            Button("Inspect") { model.focusedPhoto = photo.id; model.inspecting = true }
        }
    }
}

#Preview("Captions", traits: .fixedLayout(width: 420, height: 150)) {
    VStack(alignment: .leading, spacing: 14) {
        Explanation(photo: RankedPhoto(id: "a", score: 3, standing: .best, reasons: [
            Reason(signal: .eyesOpen, text: "Eyes open"), Reason(signal: .faceSharpness, text: "Sharper face"),
            Reason(signal: .exposure, text: "Better exposure"),
        ]))
        Explanation(photo: RankedPhoto(id: "b", score: 2.8, standing: .good, reasons: []))
        Explanation(photo: RankedPhoto(id: "c", score: 1, standing: .weaker, reasons: [
            Reason(signal: .eyesOpen, text: "Eyes closed"), Reason(signal: .sharpness, text: "Less sharp"),
        ]))
    }
    .padding()
}
