import SwiftUI

struct ReviewView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        NavigationSplitView {
            GroupList()
                .navigationSplitViewColumnWidth(min: 240, ideal: 280, max: 360)
        } detail: {
            if let group = model.currentGroup {
                GroupDetail(group: group)
            } else if model.groups.isEmpty, model.isUpdating || model.progress != nil {
                LoadingView()
            } else if model.groups.isEmpty {
                AllClearView()
            } else {
                ContentUnavailableView("Select a Group", systemImage: "square.stack")
            }
        }
        .overlay {
            if model.inspecting, let group = model.currentGroup,
               let index = group.photos.firstIndex(where: { $0.id == model.focusedPhoto }) {
                InspectView(photo: group.photos[index], rank: index + 1, group: group)
                    .transition(.opacity)
            }
        }
        .overlay {
            if let summary = model.celebration {
                CelebrationView(summary: summary).transition(.opacity.combined(with: .scale(scale: 0.96)))
            }
        }
        .animation(.easeOut(duration: 0.15), value: model.inspecting)
        .animation(.easeOut(duration: 0.2), value: model.celebration)
        .sheet(isPresented: $model.confirming) { ConfirmView() }
    }
}

/// Spins until the library is read and the first groups are ready.
struct LoadingView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(spacing: 16) {
            ProgressView()
                .controlSize(.large)
            VStack(spacing: 4) {
                Text("Looking for Similar Photos")
                    .font(.title3.weight(.semibold).width(.expanded))
                Text(model.progress.map { "Analyzing \($0.done.formatted()) of \($0.total.formatted())" } ?? "Reading your library…")
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: Sidebar

struct GroupList: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        List(selection: Binding(get: { model.selection }, set: { model.select($0) })) {
            ForEach(model.groups) { GroupRow(group: $0) }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { ScanStatus() }
        .toolbar {
            ConfigureScanningButton()
                .help("Configure Scanning (⌘,)")
        }
    }
}

struct GroupRow: View {
    let group: PhotoGroup
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: 10) {
            PhotoImage(id: group.photos[0].id, maxPixel: 120, cornerRadius: 4)
                .frame(width: 44, height: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(group.date?.formatted(date: .abbreviated, time: .shortened) ?? "Undated")
                    .lineLimit(1)
                Label(group.summary, systemImage: group.kind.symbol)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            if model.isDone(group) {
                Image(systemName: "checkmark.circle.fill")
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(.white, .green)
                    .help("Reviewed")
            }
        }
        .padding(.vertical, 2)
    }
}

struct ScanStatus: View {
    @Environment(AppModel.self) private var model

    /// An opaque card, so rows scrolling underneath never bleed through.
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let progress = model.progress {
                HStack(spacing: 8) {
                    Image(systemName: progress.downloading ? "icloud.and.arrow.down" : "sparkle.magnifyingglass")
                        .foregroundStyle(Color.brand)
                        .symbolEffect(.pulse)
                    Text(progress.total == 0 ? "Reading library…"
                         : progress.downloading ? "Downloading \(progress.remainingInCloud.formatted()) from iCloud…"
                         : "Analyzing \(progress.done.formatted()) of \(progress.total.formatted())")
                        .font(.callout.weight(.medium))
                    Spacer(minLength: 0)
                    Button("Stop", systemImage: "xmark", action: model.stopScan)
                        .labelStyle(.iconOnly)
                        .buttonStyle(.glass)
                        .buttonBorderShape(.circle)
                        .controlSize(.small)
                        .help("Stop scanning")
                }
                ProgressView(value: Double(progress.done), total: Double(max(progress.total, 1)))
                if !model.groups.isEmpty {
                    Text("\(model.groups.count.formatted()) groups found so far").font(.caption).foregroundStyle(.secondary)
                }
            } else if model.isUpdating {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("Loading library…").font(.callout.weight(.medium))
                }
            } else {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                    Text("\(model.reviewedCount.formatted()) of \(model.groups.count.formatted()) reviewed")
                        .font(.callout.weight(.medium))
                }
                ProgressView(value: Double(model.reviewedCount), total: Double(max(model.groups.count, 1)))
                    .tint(.green)
                if model.reclaimableBytes > 0 {
                    Label("About \(model.reclaimableBytes.fileSize) can be freed", systemImage: "internaldrive")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                if model.skippedInCloud > 0 {
                    Label("\(model.skippedInCloud.formatted()) iCloud-only photos not analyzed", systemImage: "icloud.slash")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.regularMaterial, in: .rect(cornerRadius: 14))
        .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(.separator, lineWidth: 0.5) }
        .shadow(color: .black.opacity(0.12), radius: 8, y: 2)
        .padding(10)
    }
}

// MARK: Detail

struct GroupDetail: View {
    let group: PhotoGroup
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        Group {
            switch model.layout {
            case .grid: GroupGrid(group: group)
            case .compare: CompareView(group: group)
            }
        }
        .safeAreaBar(edge: .bottom) { DecisionBar(group: group) }
        .navigationTitle(group.date?.formatted(date: .long, time: .shortened) ?? "Undated")
        .navigationSubtitle(group.summary)
        .toolbar {
            ToolbarItem {
                Picker("Layout", selection: $model.layout) {
                    Label("Grid", systemImage: "square.grid.2x2").tag(AppModel.Layout.grid)
                    Label("Compare", systemImage: "rectangle.split.2x1").tag(AppModel.Layout.compare)
                }
                .pickerStyle(.segmented)
                .help("Grid (⌘1) or side-by-side (⌘2)")
            }
            ToolbarSpacer(.fixed)
            ToolbarItem {
                let count = model.pendingRemoval.count
                Button(count > 0 ? "Review \(count) Deletions" : "Review Deletions", systemImage: "trash") { model.confirming = true }
                    .labelStyle(.titleAndIcon)
                    .buttonStyle(.glassProminent)
                    .tint(Color.brand)
                    .disabled(!model.hasStagedDecisions)
                    .help("Review and apply your choices (⌘⌫)")
            }
        }
    }
}

/// Every photo of the group at its own aspect ratio, as large as the window allows.
/// Very large groups keep a readable size and scroll.
struct GroupGrid: View {
    let group: PhotoGroup
    @Environment(AppModel.self) private var model

    var body: some View {
        MosaicView(photos: group.photos, group: group, minRowHeight: 120)
    }
}

/// Positions photo cards using `Mosaic`; scrolls only when the photos can't fit.
struct MosaicView: View {
    let photos: [RankedPhoto]
    let group: PhotoGroup
    var minRowHeight: CGFloat = 0
    var rowCounts: ClosedRange<Int>?
    private let padding: CGFloat = 24
    private let spacing: CGFloat = 20

    @Environment(AppModel.self) private var model

    var body: some View {
        GeometryReader { geometry in
            let area = CGSize(width: max(0, geometry.size.width - padding * 2), height: max(0, geometry.size.height - padding * 2))
            let frames = Mosaic.frames(
                aspects: photos.map { model.aspectRatio(of: $0.id) }, in: area, spacing: spacing,
                caption: PhotoCard.captionHeight, minRowHeight: minRowHeight, rowCounts: rowCounts)
            let height = max(area.height, frames.map(\.maxY).max() ?? 0)
            ScrollViewReader { proxy in
                ScrollView {
                    ZStack(alignment: .topLeading) {
                        ForEach(Array(zip(photos, frames)), id: \.0.id) { photo, frame in
                            PhotoCard(photo: photo, rank: (group.photos.firstIndex { $0.id == photo.id } ?? 0) + 1, group: group,
                                      maxPixel: max(frame.width, frame.height) > 600 ? AppModel.fullPixel : 1024)
                                .frame(width: frame.width, height: frame.height)
                                .id(photo.id)
                                .position(x: frame.midX, y: frame.midY)
                        }
                    }
                    .frame(width: area.width, height: height, alignment: .topLeading)
                    .padding(padding)
                }
                .scrollDisabled(height <= area.height + 1)
                .onChange(of: model.focusedPhoto) { _, id in
                    if let id { withAnimation { proxy.scrollTo(id) } }
                }
            }
        }
    }
}

/// Floating Liquid Glass controls for the current group. The only place keyboard hints are shown.
/// One neutral control for the verdict, a neutral reset and a single accent: Done.
struct DecisionBar: View {
    let group: PhotoGroup
    @Environment(AppModel.self) private var model

    var body: some View {
        let keep = model.focusedPhoto.map { model.keeps($0, in: group) } ?? true
        let deletesAll = group.photos.allSatisfy { !model.keeps($0.id, in: group) }

        GlassEffectContainer(spacing: 10) {
            HStack(spacing: 12) {
                ViewThatFits(in: .horizontal) {
                    VerdictSwitch(keep: keep, compact: false) { model.setKeep($0) }
                    VerdictSwitch(keep: keep, compact: true) { model.setKeep($0) }
                }
                Spacer(minLength: 12)
                if deletesAll {  // safety: easy to miss in a large group
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                        .help("Every photo in this group will be deleted")
                        .accessibilityLabel("Every photo in this group will be deleted")
                }
                Button(action: model.reset) {
                    HStack(spacing: 6) {
                        Image(systemName: "arrow.counterclockwise")
                        KeyCap("R")
                    }
                }
                .buttonStyle(.glass)
                .tint(nil)  // neutral, not the app-wide brand tint
                .help("Back to the suggestion")
                .accessibilityLabel("Reset")
                Button(action: model.accept) {
                    HStack(spacing: 8) {
                        Text(model.isDone(group) ? "Next Group" : "Done").fontWeight(.semibold)
                        KeyCap("↩")
                    }
                }
                .buttonStyle(.glassProminent)
                .tint(Color.brand)
                .fixedSize()
            }
        }
        .controlSize(.large)
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
    }
}

/// Keep / Delete for the focused photo as one glass capsule with a sliding selection.
/// Never squeezes: the compact variant drops the words. Keys show only in the decision bar.
struct VerdictSwitch: View {
    let keep: Bool
    var compact = false
    var showsKeys = true
    let set: (Bool) -> Void
    @Namespace private var selection

    var body: some View {
        HStack(spacing: 2) {
            option("Keep", symbol: "checkmark", key: "K", selected: keep) { set(true) }
            option("Delete", symbol: "trash", key: "D", selected: !keep) { set(false) }
        }
        .padding(3)
        .glassEffect(in: .capsule)
        .fixedSize()
        .animation(.snappy(duration: 0.25), value: keep)
    }

    private func option(_ title: String, symbol: String, key: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: symbol)
                if !compact { Text(title) }
                if showsKeys { KeyCap(key) }
            }
            .lineLimit(1)
            .fontWeight(selected ? .semibold : .regular)
            .foregroundStyle(selected ? .primary : .secondary)
            .padding(.horizontal, compact ? 10 : 12)
            .padding(.vertical, 6)
            .background {
                if selected {
                    Capsule().fill(.primary.opacity(0.1)).matchedGeometryEffect(id: "selection", in: selection)
                }
            }
            .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .help(title)
        .accessibilityLabel(title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

#Preview("Decision bar", traits: .fixedLayout(width: 900, height: 90)) {
    let group = PhotoGroup(id: "p0", kind: .burst, date: .now, photos: (0..<3).map {
        RankedPhoto(id: "p\($0)", score: Double(3 - $0), standing: $0 == 0 ? .best : .good, reasons: [])
    })
    ZStack(alignment: .bottom) {
        Color(nsColor: .windowBackgroundColor)
        DecisionBar(group: group)
    }
    .environment(AppModel())
    .tint(Color.brand)  // like the app
}

#Preview("Decision bar, narrow", traits: .fixedLayout(width: 440, height: 90)) {
    let group = PhotoGroup(id: "p0", kind: .burst, date: .now, photos: (0..<3).map {
        RankedPhoto(id: "p\($0)", score: Double(3 - $0), standing: $0 == 0 ? .best : .good, reasons: [])
    })
    DecisionBar(group: group)
        .environment(AppModel())
        .tint(Color.brand)
}
