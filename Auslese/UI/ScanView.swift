import SwiftUI

/// Scan configuration: shown on first launch and on request. Scanning itself runs continuously.
struct ScanView: View {
    private static let collapsedCount = 7

    @Environment(AppModel.self) private var model
    @State private var showAllCollections = false

    var body: some View {
        @Bindable var model = model
        ScrollView {
            VStack(spacing: 32) {
                VStack(spacing: 10) {
                    Image(.appIconArtwork)
                        .resizable()
                        .frame(width: 72, height: 72)
                        .shadow(color: .black.opacity(0.2), radius: 10, y: 5)
                    Text("Configure Scanning")
                        .font(.system(size: 28, weight: .bold).width(.expanded))
                    Text("Choose which photos Auslese keeps an eye on. Groups stay up to date as your library changes, all on this Mac.")
                        .foregroundStyle(.secondary)
                }
                .multilineTextAlignment(.center)

                section("Photos", systemImage: "photo.on.rectangle") {
                    let visible = showAllCollections ? model.collections : Array(model.collections.prefix(Self.collapsedCount))
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 170), spacing: 10)], spacing: 10) {
                        ChoiceCard(title: "All Photos", subtitle: "Your whole library", symbol: "photo.on.rectangle.angled",
                                   selected: model.collectionID == nil) { model.collectionID = nil }
                        ForEach(visible) { collection in
                            ChoiceCard(title: collection.title, subtitle: "\(collection.count.formatted()) photos",
                                       symbol: collection.symbol, selected: model.collectionID == collection.id) {
                                model.collectionID = collection.id
                            }
                        }
                    }
                    if model.collections.count > Self.collapsedCount {
                        Button(showAllCollections ? "Show Fewer" : "Show All \(model.collections.count) Albums") {
                            withAnimation(.snappy) { showAllCollections.toggle() }
                        }
                        .buttonStyle(.link)
                    }
                }

                section("Time", systemImage: "calendar") {
                    HStack(spacing: 8) {
                        ForEach(AppModel.DateRange.allCases) { range in
                            Chip(title: range.title, selected: model.dateRange == range) {
                                withAnimation(.snappy) { model.dateRange = range }
                            }
                        }
                    }
                    if model.dateRange == .custom {
                        HStack(spacing: 10) {
                            DatePicker("From", selection: $model.customStart, displayedComponents: .date)
                            DatePicker("To", selection: $model.customEnd, in: model.customStart..., displayedComponents: .date)
                        }
                        .datePickerStyle(.field)
                        .transition(.opacity.combined(with: .move(edge: .top)))
                    }
                }

                section("Grouping", systemImage: "square.stack.3d.up") {
                    HStack(spacing: 10) {
                        ForEach(GroupingMode.allCases) { mode in
                            ChoiceCard(title: mode.title, subtitle: mode.detail, symbol: mode.symbol,
                                       selected: model.grouping == mode, minHeight: 84) { model.grouping = mode }
                        }
                    }
                }

                HStack(spacing: 12) {
                    if model.canResume {
                        Button("Cancel") { model.showingScanSetup = false }
                    }
                    Button(model.canResume ? "Apply" : "Start Scanning", systemImage: "sparkle.magnifyingglass", action: model.scan)
                        .buttonStyle(.borderedProminent)
                        .keyboardShortcut(.defaultAction)
                }
                .controlSize(.extraLarge)
            }
            .frame(maxWidth: 720)
            .padding(40)
            .frame(maxWidth: .infinity)
        }
    }

    private func section(_ title: String, systemImage: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(title, systemImage: systemImage)
                .font(.headline.width(.expanded))
                .foregroundStyle(Color.brand)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A selectable card: icon, title, detail and a check when chosen.
private struct ChoiceCard: View {
    let title: String
    let subtitle: String
    let symbol: String
    let selected: Bool
    var minHeight: CGFloat = 60
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: symbol)
                    .font(.title3)
                    .foregroundStyle(selected ? Color.brand : .secondary)
                    .frame(width: 26)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.headline).lineLimit(1)
                    Text(subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                }
                Spacer(minLength: 0)
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(selected ? Color.brand : Color.secondary.opacity(0.4))
                    .contentTransition(.symbolEffect(.replace))
            }
            .padding(12)
            .frame(maxWidth: .infinity, minHeight: minHeight, alignment: .topLeading)
            .background(selected ? Color.brand.opacity(0.1) : Color.secondary.opacity(0.06), in: .rect(cornerRadius: 12))
            .overlay {
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(selected ? Color.brand : Color.secondary.opacity(0.2), lineWidth: selected ? 2 : 1)
            }
            .contentShape(.rect(cornerRadius: 12))
        }
        .buttonStyle(.plain)
        .animation(.snappy(duration: 0.2), value: selected)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

private struct Chip: View {
    let title: String
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.callout.weight(.medium))
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .foregroundStyle(selected ? Color.white : .primary)
                .background(selected ? Color.brand : Color.secondary.opacity(0.1), in: .capsule)
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
