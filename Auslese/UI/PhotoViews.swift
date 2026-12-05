import SwiftUI

/// Loads a photo through the model (local first, iCloud when needed) and fits it in the frame.
struct PhotoImage: View {
    let id: String
    let maxPixel: Int
    var cornerRadius: CGFloat = 6

    @Environment(AppModel.self) private var model
    @State private var image: CGImage?
    @State private var failed = false

    var body: some View {
        Color.clear
            .overlay {
                if let image {
                    Image(decorative: image, scale: 1)
                        .resizable()
                        .scaledToFit()
                        .clipShape(.rect(cornerRadius: cornerRadius))
                } else if failed {
                    Image(systemName: "photo.badge.exclamationmark").foregroundStyle(.tertiary).font(.title2)
                } else {
                    ProgressView().controlSize(.small)
                }
            }
            .task(id: id) {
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

/// Standing tag plus reasons with icons; reasons collapse to icons when space is tight.
struct Explanation: View {
    let photo: RankedPhoto

    var body: some View {
        HStack(spacing: 10) {
            StandingTag(standing: photo.standing, title: photo.standingTitle)
            ViewThatFits(in: .horizontal) {
                reasons(iconsOnly: false)
                reasons(iconsOnly: true)
            }
            Spacer(minLength: 0)
        }
        .font(.callout)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func reasons(iconsOnly: Bool) -> some View {
        if photo.reasons.isEmpty {
            Text(photo.fallbackReason).foregroundStyle(.secondary).lineLimit(1)
        } else {
            HStack(spacing: iconsOnly ? 8 : 12) {
                ForEach(photo.reasons, id: \.self) { reason in
                    Label {
                        if !iconsOnly { Text(reason.text).foregroundStyle(.secondary) }
                    } icon: {
                        Image(systemName: reason.signal.symbol)
                            .foregroundStyle(photo.standing == .best ? Color.green : Color.orange)
                    }
                    .lineLimit(1)
                    .fixedSize()
                    .help(reason.text)
                }
            }
        }
    }
}

/// A photo with its rank, verdict, iCloud status and reasons. Used in grid and compare layouts.
struct PhotoCard: View {
    let photo: RankedPhoto
    let rank: Int
    let group: PhotoGroup
    var maxPixel = 800

    @Environment(AppModel.self) private var model

    var body: some View {
        let keep = model.keeps(photo.id, in: group)
        let focused = model.focusedPhoto == photo.id
        VStack(alignment: .leading, spacing: 10) {
            PhotoImage(id: photo.id, maxPixel: maxPixel)
                .opacity(keep ? 1 : 0.35)
                .padding(6)
                .overlay(alignment: .topLeading) { RankBadge(rank: rank).padding(14) }
                .overlay(alignment: .topTrailing) { AvailabilityBadge(id: photo.id).padding(14) }
                .overlay(alignment: .bottomTrailing) {
                    VerdictBadge(keep: keep) { model.setKeep(!keep, photo: photo.id) }.padding(14)
                }
                .background(.quinary, in: .rect(cornerRadius: 12))
                .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(.tint, lineWidth: focused ? 3 : 0) }
                .contentShape(.rect)
                .onTapGesture(count: 2) {
                    model.focusedPhoto = photo.id
                    model.inspecting = true
                }
                .onTapGesture { model.focusedPhoto = photo.id }
            Explanation(photo: photo)
                .padding(.horizontal, 4)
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
