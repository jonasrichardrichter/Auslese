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
                    Button("Configure Scanning", systemImage: "slider.horizontal.3") { model.showingScanSetup = true }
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
            Button("Configure Scanning", systemImage: "slider.horizontal.3") { model.showingScanSetup = true }
                .help("Configure Scanning (⌘N)")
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
        Group {
            switch model.layout {
            case .grid: GroupGrid(group: group)
            case .compare: CompareView(group: group)
            }
        }
        .safeAreaBar(edge: .bottom) { DecisionBar(group: group) }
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

/// Floating Liquid Glass controls for the current group. The only place keyboard hints are shown.
struct DecisionBar: View {
    let group: PhotoGroup
    @Environment(AppModel.self) private var model

    var body: some View {
        let removing = group.photos.filter { !model.keeps($0.id, in: group) }.map(\.id)
        let keeping = group.photos.count - removing.count
        let focusedKeeps = model.focusedPhoto.map { model.keeps($0, in: group) } ?? true

        VStack(spacing: 10) {
            GlassEffectContainer(spacing: 12) {
                ViewThatFits(in: .horizontal) {
                    controls(keeping: keeping, removing: removing, focusedKeeps: focusedKeeps, compact: false)
                    controls(keeping: keeping, removing: removing, focusedKeeps: focusedKeeps, compact: true)
                }
            }
            .controlSize(.large)
            .animation(.snappy(duration: 0.25), value: focusedKeeps)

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
        .padding(.top, 8)
        .padding(.bottom, 14)
    }

    private func controls(keeping: Int, removing: [String], focusedKeeps: Bool, compact: Bool) -> some View {
        HStack(spacing: 12) {
            // Acts on the focused photo; the current verdict is the prominent one.
            HStack(spacing: 8) {
                verdict("Keep", symbol: "checkmark", key: "K", active: focusedKeeps, tint: .green) { model.setKeep(true) }
                verdict("Delete", symbol: "trash", key: "D", active: !focusedKeeps, tint: .red) { model.setKeep(false) }
            }
            Spacer(minLength: 12)
            summary(keeping: keeping, removing: removing, compact: compact)
            Spacer(minLength: 12)
            Button(action: model.reset) { keyed("Reset", symbol: "arrow.counterclockwise", key: "R", iconOnly: compact) }
                .buttonStyle(.glass)
                .help("Back to the suggestion (R)")
            Button(action: model.accept) {
                keyed(model.isDone(group) ? "Next Group" : "Done", symbol: "arrow.right", key: "↩")
            }
            .buttonStyle(.glassProminent)
            .tint(Color.brand)
        }
    }

    @ViewBuilder
    private func verdict(_ title: String, symbol: String, key: String, active: Bool, tint: Color, action: @escaping () -> Void) -> some View {
        if active {
            Button(action: action) { keyed(title, symbol: symbol, key: key) }
                .buttonStyle(.glassProminent)
                .tint(tint)
        } else {
            Button(action: action) { keyed(title, symbol: symbol, key: key) }
                .buttonStyle(.glass)
        }
    }

    private func keyed(_ title: String, symbol: String, key: String, iconOnly: Bool = false) -> some View {
        HStack(spacing: 8) {
            Label(title, systemImage: symbol)
                .labelStyle(iconOnly ? AnyLabelStyle.iconOnly : .titleAndIcon)
            KeyCap(key)
        }
    }

    private func summary(keeping: Int, removing: [String], compact: Bool) -> some View {
        let bytes = model.bytes(removing)
        return HStack(spacing: 14) {
            if keeping == 0 {
                Label("Deleting the whole group", systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
            } else {
                Label("\(keeping)", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                Label("\(removing.count)", systemImage: "trash.circle.fill").foregroundStyle(.red)
                if bytes > 0, !compact { Text(bytes.fileSize).foregroundStyle(.secondary) }
            }
        }
        .font(.callout.weight(.semibold))
        .monospacedDigit()
        .padding(.horizontal, 16)
        .padding(.vertical, 9)
        .glassEffect(keeping == 0 ? .regular.tint(.orange.opacity(0.25)) : .regular, in: .capsule)
        .help("Keep \(keeping), delete \(removing.count)")
    }
}

/// Lets `keyed` switch label styles with one expression.
private struct AnyLabelStyle: LabelStyle {
    static let iconOnly = AnyLabelStyle(iconOnly: true)
    static let titleAndIcon = AnyLabelStyle(iconOnly: false)
    let iconOnly: Bool

    func makeBody(configuration: Configuration) -> some View {
        if iconOnly {
            configuration.icon
        } else {
            HStack(spacing: 6) { configuration.icon; configuration.title }
        }
    }
}

#Preview("Decision bar", traits: .fixedLayout(width: 900, height: 150)) {
    let group = PhotoGroup(id: "p0", kind: .burst, date: .now, photos: (0..<3).map {
        RankedPhoto(id: "p\($0)", score: Double(3 - $0), standing: $0 == 0 ? .best : .good, reasons: [])
    })
    ZStack(alignment: .bottom) {
        Color(nsColor: .windowBackgroundColor)
        DecisionBar(group: group)
    }
    .environment(AppModel())
}
