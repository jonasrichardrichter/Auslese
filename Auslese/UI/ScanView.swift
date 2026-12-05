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
        VStack(spacing: 32) {
            VStack(spacing: 10) {
                Image(systemName: "photo.stack")
                    .font(.system(size: 52, weight: .thin))
                    .foregroundStyle(.tint)
                Text("Find Similar Photos")
                    .font(.largeTitle.weight(.semibold))
                Text("Auslese groups similar shots, suggests the best of each and tells you why. Everything is analyzed on this Mac.")
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: 420)
            }

            Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 12, verticalSpacing: 14) {
                GridRow {
                    label("Photos")
                    Picker("Photos", selection: $model.scope.collectionID) {
                        Text("All Photos").tag(String?.none)
                        collections("Smart Albums", smart: true)
                        collections("Albums", smart: false)
                    }
                    .labelsHidden()
                    .fixedSize()
                }
                GridRow {
                    label("Date")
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
                            Text("to").foregroundStyle(.secondary)
                            DatePicker("To", selection: $to, in: from..., displayedComponents: .date).labelsHidden()
                        }
                    }
                }
                GridRow {
                    label("Grouping")
                    VStack(alignment: .leading, spacing: 6) {
                        Picker("Grouping", selection: $model.grouping) {
                            ForEach(GroupingMode.allCases) { Text($0.title).tag($0) }
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .fixedSize()
                        Text(model.grouping.detail)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            HStack(spacing: 12) {
                if model.canResume {
                    Button("Back to Review") { model.showingScanSetup = false }
                        .controlSize(.extraLarge)
                }
                Button("Scan", action: scan)
                    .buttonStyle(.borderedProminent)
                    .controlSize(.extraLarge)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(48)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func label(_ text: String) -> some View {
        Text(text).foregroundStyle(.secondary).gridColumnAlignment(.trailing)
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
