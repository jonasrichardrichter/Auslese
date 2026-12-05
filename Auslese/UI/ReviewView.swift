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
            } else if model.progress != nil {
                ContentUnavailableView("Looking for Similar Photos", systemImage: "sparkle.magnifyingglass",
                                       description: Text("Groups appear here as they're found."))
            } else if model.groups.isEmpty {
                ContentUnavailableView {
                    Label("No Similar Photos", systemImage: "checkmark.circle")
                } description: {
                    Text("Nothing here needs review. Try another album or a broader grouping.")
                } actions: {
                    Button("New Scan") { model.showingScanSetup = true }
                }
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
        .animation(.easeOut(duration: 0.15), value: model.inspecting)
        .sheet(isPresented: $model.confirming) { ConfirmView() }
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
            Button("New Scan", systemImage: "plus.magnifyingglass") { model.showingScanSetup = true }
                .help("New Scan (⌘N)")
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
                Label("\(group.photos.count) · \(group.kind.title)", systemImage: group.kind.symbol)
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
                    Button("Stop", systemImage: "xmark.circle.fill", action: model.stopScan)
                        .labelStyle(.iconOnly)
                        .buttonStyle(.plain)
                        .foregroundStyle(.secondary)
                        .help("Stop scanning")
                }
                ProgressView(value: Double(progress.done), total: Double(max(progress.total, 1)))
                if !model.groups.isEmpty {
                    Text("\(model.groups.count.formatted()) groups found so far").font(.caption).foregroundStyle(.secondary)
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
        VStack(spacing: 0) {
            switch model.layout {
            case .grid: GroupGrid(group: group)
            case .compare: CompareView(group: group)
            }
            DecisionBar(group: group)
        }
        .navigationTitle(group.date?.formatted(date: .long, time: .shortened) ?? "Undated")
        .navigationSubtitle("\(group.photos.count) photos · \(group.kind.title)")
        .toolbar {
            ToolbarItem {
                Picker("Layout", selection: $model.layout) {
                    Label("Grid", systemImage: "square.grid.2x2").tag(AppModel.Layout.grid)
                    Label("Compare", systemImage: "rectangle.split.2x1").tag(AppModel.Layout.compare)
                }
                .pickerStyle(.segmented)
                .help("Grid (⌘1) or side-by-side (⌘2)")
            }
            ToolbarItem {
                Menu("Grouping", systemImage: "square.stack.3d.up") {
                    Picker("Grouping", selection: $model.grouping) {
                        ForEach(GroupingMode.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.inline)
                }
                .help("Grouping: \(model.grouping.title)")
            }
            ToolbarSpacer(.fixed)
            ToolbarItem {
                let count = model.pendingRemoval.count
                Button(count > 0 ? "Review \(count) Deletions" : "Review Deletions", systemImage: "trash") { model.confirming = true }
                    .labelStyle(.titleAndIcon)
                    .buttonStyle(.borderedProminent)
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

struct DecisionBar: View {
    let group: PhotoGroup
    @Environment(AppModel.self) private var model

    var body: some View {
        let removing = group.photos.filter { !model.keeps($0.id, in: group) }.map(\.id)
        let keeping = group.photos.count - removing.count
        let focusedKeeps = model.focusedPhoto.map { model.keeps($0, in: group) } ?? true
        let bytes = model.bytes(removing)

        VStack(spacing: 10) {
            HStack(spacing: 10) {
                // Acts on the focused photo.
                Button { model.setKeep(true) } label: {
                    HStack(spacing: 8) {
                        Label("Keep", systemImage: "checkmark.circle.fill")
                        KeyCap("K")
                    }
                }
                .buttonStyle(.borderedProminent)
                .tint(focusedKeeps ? .green : .gray.opacity(0.35))
                Button { model.setKeep(false) } label: {
                    HStack(spacing: 8) {
                        Label("Delete", systemImage: "trash.fill")
                        KeyCap("D")
                    }
                }
                .buttonStyle(.borderedProminent)
                .tint(focusedKeeps ? .gray.opacity(0.35) : .red)

                Spacer()
                if keeping == 0 {
                    Label("Every photo in this group will be deleted", systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                } else {
                    HStack(spacing: 14) {
                        Label("\(keeping)", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                        Label("\(removing.count)", systemImage: "trash.circle.fill").foregroundStyle(.red)
                        if bytes > 0 {
                            Label(bytes.fileSize, systemImage: "internaldrive").foregroundStyle(.secondary)
                        }
                    }
                    .monospacedDigit()
                    .help("Keep \(keeping), delete \(removing.count)")
                }
                Spacer()

                Button(action: model.reset) {
                    HStack(spacing: 8) {
                        Label("Reset", systemImage: "arrow.counterclockwise")
                        KeyCap("R")
                    }
                }
                .help("Back to the suggestion")
                Button(action: model.accept) {
                    HStack(spacing: 8) {
                        Label(model.isDone(group) ? "Next Group" : "Done", systemImage: "arrow.right.circle.fill")
                        KeyCap("↩")
                    }
                }
                .buttonStyle(.borderedProminent)
                .tint(Color.brand)
            }
            .controlSize(.large)

            HStack(spacing: 18) {
                KeyHint(keys: ["←", "→"], action: "Photo")
                KeyHint(keys: ["↑", "↓"], action: "Group")
                KeyHint(keys: ["Space"], action: "Inspect")
                KeyHint(keys: ["⌘", "Z"], action: "Undo")
                KeyHint(keys: ["⌘", "⌫"], action: "Review deletions")
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(.bar)
    }
}
