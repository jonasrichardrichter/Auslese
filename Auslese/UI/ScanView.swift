import SwiftUI

struct ScanView: View {
    enum DateRange: String, CaseIterable, Identifiable {
        case any = "Any Time"
        case month = "Last 30 Days"
        case year = "Last 12 Months"
        case custom = "Custom Range"
        var id: Self { self }
    }

    @Environment(AppModel.self) private var model
    @State private var range = DateRange.any
    @State private var from = Calendar.current.date(byAdding: .month, value: -1, to: .now) ?? .now
    @State private var to = Date.now

    var body: some View {
        @Bindable var model = model
        VStack(spacing: 28) {
            VStack(spacing: 12) {
                Image(.appIconArtwork)
                    .resizable()
                    .frame(width: 96, height: 96)
                    .shadow(color: .black.opacity(0.3), radius: 16, y: 8)
                    .entrance(delay: 0)
                Text("Find Similar Photos")
                    .font(.system(size: 30, weight: .bold).width(.expanded))
                    .entrance(delay: 0.08)
                Text("Auslese groups similar shots, suggests the best of each and tells you why. Everything is analyzed on this Mac.")
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.white.opacity(0.85))
                    .frame(maxWidth: 420)
                    .entrance(delay: 0.16)
            }

            Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 14, verticalSpacing: 16) {
                GridRow {
                    label("Photos", systemImage: "photo.on.rectangle")
                    Picker("Photos", selection: $model.scope.collectionID) {
                        Text("All Photos").tag(String?.none)
                        collections("Smart Albums", smart: true)
                        collections("Albums", smart: false)
                    }
                    .labelsHidden()
                    .fixedSize()
                }
                GridRow {
                    label("Date", systemImage: "calendar")
                    Picker("Date", selection: $range) {
                        ForEach(DateRange.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .labelsHidden()
                    .fixedSize()
                }
                if range == .custom {
                    GridRow {
                        Color.clear.gridCellUnsizedAxes([.horizontal, .vertical])
                        HStack {
                            DatePicker("From", selection: $from, displayedComponents: .date).labelsHidden()
                            Text("to").foregroundStyle(.white.opacity(0.7))
                            DatePicker("To", selection: $to, in: from..., displayedComponents: .date).labelsHidden()
                        }
                    }
                }
                GridRow {
                    label("Grouping", systemImage: "square.stack.3d.up")
                    VStack(alignment: .leading, spacing: 6) {
                        Picker("Grouping", selection: $model.grouping) {
                            ForEach(GroupingMode.allCases) { Text($0.title).tag($0) }
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .fixedSize()
                        Text(model.grouping.detail)
                            .font(.callout)
                            .foregroundStyle(.white.opacity(0.7))
                    }
                }
            }
            .padding(24)
            .glassEffect(in: .rect(cornerRadius: 24))
            .entrance(delay: 0.24)

            HStack(spacing: 14) {
                if model.canResume {
                    Button("Back to Review", systemImage: "chevron.left") { model.showingScanSetup = false }
                        .buttonStyle(.glass)
                        .controlSize(.large)
                }
                Button(action: scan) {
                    HStack(spacing: 8) {
                        Image(systemName: "sparkle.magnifyingglass")
                        Text("Scan")
                        KeyCap("↩").environment(\.colorScheme, .light)
                    }
                }
                .buttonStyle(VividButtonStyle())
                .keyboardShortcut(.defaultAction)
            }
            .entrance(delay: 0.32)
        }
        .padding(48)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .vividBackground()
    }

    private func label(_ text: String, systemImage: String) -> some View {
        Label(text, systemImage: systemImage)
            .foregroundStyle(.white.opacity(0.85))
            .gridColumnAlignment(.trailing)
    }

    @ViewBuilder
    private func collections(_ title: String, smart: Bool) -> some View {
        let items = model.collections.filter { $0.isSmart == smart }
        if !items.isEmpty {
            Section(title) {
                ForEach(items) { Text($0.title).tag(String?.some($0.id)) }
            }
        }
    }

    private func scan() {
        let calendar = Calendar.current
        switch range {
        case .any: (model.scope.start, model.scope.end) = (nil, nil)
        case .month: (model.scope.start, model.scope.end) = (calendar.date(byAdding: .day, value: -30, to: .now), nil)
        case .year: (model.scope.start, model.scope.end) = (calendar.date(byAdding: .year, value: -1, to: .now), nil)
        case .custom:
            model.scope.start = calendar.startOfDay(for: from)
            model.scope.end = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: to))
        }
        model.scan()
    }
}
