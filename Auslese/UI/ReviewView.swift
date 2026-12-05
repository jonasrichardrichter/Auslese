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
                Text("\(group.photos.count) photos · \(group.kind.title)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            if model.isDone(group) {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.secondary)
                    .help("Reviewed")
            }
        }
        .padding(.vertical, 2)
    }
}

struct ScanStatus: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let progress = model.progress {
                ProgressView(value: Double(progress.done), total: Double(max(progress.total, 1)))
                HStack {
                    Text(progress.total == 0 ? "Reading library…"
                         : progress.downloading ? "Downloading \(progress.remainingInCloud.formatted()) previews from iCloud…"
                         : "Analyzing \(progress.done.formatted()) of \(progress.total.formatted())")
                    Spacer()
                    Button("Stop", systemImage: "xmark.circle.fill", action: model.stopScan)
                        .labelStyle(.iconOnly)
                        .buttonStyle(.plain)
                        .help("Stop scanning")
                }
            } else {
                Text("\(model.reviewedCount.formatted()) of \(model.groups.count.formatted()) groups reviewed")
                if model.reclaimableBytes > 0 {
                    Text("About \(model.reclaimableBytes.fileSize) can be freed")
                }
                if model.skippedInCloud > 0 {
                    Label("\(model.skippedInCloud.formatted()) photos only in iCloud weren't analyzed", systemImage: "icloud.slash")
                }
            }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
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
                Button("Review Deletions", systemImage: "trash") { model.confirming = true }
                    .labelStyle(.titleAndIcon)
                    .buttonStyle(.borderedProminent)
                    .disabled(!model.hasStagedDecisions)
                    .help("Review and apply your choices (⌘⌫)")
            }
        }
    }
}

struct GroupGrid: View {
    let group: PhotoGroup
    @Environment(AppModel.self) private var model

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 260, maximum: 460), spacing: 20)], spacing: 28) {
                    ForEach(Array(group.photos.enumerated()), id: \.element.id) { index, photo in
                        PhotoCard(photo: photo, rank: index + 1, group: group)
                            .aspectRatio(0.95, contentMode: .fit)
                            .id(photo.id)
                    }
                }
                .padding(24)
            }
            .onChange(of: model.focusedPhoto) { _, id in
                if let id { withAnimation { proxy.scrollTo(id) } }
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
        HStack(spacing: 12) {
            Button("Reset", action: model.reset)
                .help("Back to the suggestion (R)")
            Spacer()
            if keeping == 0 {
                Label("Every photo in this group will be deleted", systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
            } else {
                Text(summary(keeping: keeping, removing: removing))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            Spacer()
            Button(model.isDone(group) ? "Next Group" : "Done", action: model.accept)
                .buttonStyle(.borderedProminent)
                .help("Return")
        }
        .controlSize(.large)
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(.bar)
    }

    private func summary(keeping: Int, removing: [String]) -> String {
        var parts = ["Keep \(keeping)", "Delete \(removing.count)"]
        let bytes = model.bytes(removing)
        if bytes > 0 { parts.append(bytes.fileSize) }
        return parts.joined(separator: " · ")
    }
}
