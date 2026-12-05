import SwiftUI

/// The only place anything leaves the library: a final look before photos move to Recently Deleted.
/// Fully keyboard driven: arrows move, Space flips, K keeps, D deletes, Return confirms, Escape cancels.
struct ConfirmView: View {
    private static let columns = 6

    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var candidates: [String] = []
    @State private var cursor = 0
    @State private var working = false
    @FocusState private var gridFocused: Bool

    var body: some View {
        let removing = candidates.filter { model.decisions[$0]?.keep == false }
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 14) {
                Image(systemName: removing.isEmpty ? "checkmark.circle.fill" : "trash.circle.fill")
                    .font(.system(size: 40))
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(.white, removing.isEmpty ? Color.green : Color.red)
                VStack(alignment: .leading, spacing: 4) {
                    Text(removing.isEmpty ? "Finish Review?" : "Move \(removing.count) Photos to Recently Deleted?")
                        .font(.title2.weight(.bold).width(.expanded))
                    if !removing.isEmpty {
                        Label("Frees about \(model.bytes(removing).fileSize)", systemImage: "internaldrive")
                            .foregroundStyle(.secondary)
                    }
                }
            }

            Text(removing.isEmpty
                 ? "You're keeping every photo in the groups you reviewed. Finishing saves your choices so they won't be suggested again."
                 : "You can restore them from Recently Deleted in Photos for 30 days. With iCloud Photos, they're also removed from your other devices.")
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            if !candidates.isEmpty {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: Self.columns), spacing: 8) {
                            ForEach(Array(candidates.enumerated()), id: \.element) { index, id in
                                thumbnail(id, focused: gridFocused && index == cursor)
                                    .id(id)
                                    .onTapGesture {
                                        cursor = index
                                        model.setStaged(id)
                                    }
                            }
                        }
                        .padding(4)
                    }
                    .frame(minHeight: 100, maxHeight: 300)
                    .onChange(of: cursor) { _, index in
                        withAnimation { proxy.scrollTo(candidates[index]) }
                    }
                }
                .focusable()
                .focused($gridFocused)
                .focusEffectDisabled()
                .onKeyPress(.leftArrow) { move(-1) }
                .onKeyPress(.rightArrow) { move(1) }
                .onKeyPress(.upArrow) { move(-Self.columns) }
                .onKeyPress(.downArrow) { move(Self.columns) }
                .onKeyPress(.space) { decide(nil) }
                .onKeyPress(characters: CharacterSet(charactersIn: "kK")) { _ in decide(true) }
                .onKeyPress(characters: CharacterSet(charactersIn: "dD")) { _ in decide(false) }

                HStack(spacing: 16) {
                    KeyHint(keys: ["←", "→", "↑", "↓"], action: "Move")
                    KeyHint(keys: ["Space"], action: "Keep or delete")
                    KeyHint(keys: ["K"], action: "Keep")
                    KeyHint(keys: ["D"], action: "Delete")
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }

            HStack {
                if working { ProgressView().controlSize(.small) }
                Spacer()
                Button(role: .cancel) { dismiss() } label: {
                    HStack(spacing: 8) {
                        Text("Cancel")
                        KeyCap("esc")
                    }
                }
                .keyboardShortcut(.cancelAction)
                Button(role: removing.isEmpty ? nil : .destructive) {
                    working = true
                    Task {
                        await model.commit()
                        working = false
                    }
                } label: {
                    HStack(spacing: 8) {
                        Label(removing.isEmpty ? "Finish" : "Move to Recently Deleted", systemImage: removing.isEmpty ? "checkmark" : "trash")
                        KeyCap("↩")
                    }
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
                .tint(removing.isEmpty ? Color.brand : .red)
            }
            .controlSize(.large)
            .disabled(working)
        }
        .padding(24)
        .frame(width: 640)
        .onAppear {
            candidates = model.pendingRemoval
            gridFocused = true
        }
    }

    private func thumbnail(_ id: String, focused: Bool) -> some View {
        let keep = model.decisions[id]?.keep == true
        return PhotoImage(id: id, maxPixel: 240, cornerRadius: 4)
            .frame(height: 76)
            .opacity(keep ? 0.3 : 1)
            .overlay(alignment: .bottomTrailing) {
                Image(systemName: keep ? "checkmark.circle.fill" : "trash.circle.fill")
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(.white, keep ? Color.green : Color.red)
                    .padding(4)
            }
            .padding(3)
            .overlay { RoundedRectangle(cornerRadius: 7).strokeBorder(Color.brand, lineWidth: focused ? 3 : 0) }
            .contentShape(.rect)
            .help(keep ? "Keeping. Click or press D to delete." : "Click or press K to keep this photo instead.")
            .accessibilityLabel(keep ? "Keeping" : "Deleting")
            .accessibilityAddTraits(.isButton)
    }

    private func move(_ delta: Int) -> KeyPress.Result {
        guard !candidates.isEmpty else { return .ignored }
        cursor = min(max(0, cursor + delta), candidates.count - 1)
        return .handled
    }

    private func decide(_ keep: Bool?) -> KeyPress.Result {
        guard candidates.indices.contains(cursor) else { return .ignored }
        model.setStaged(candidates[cursor], keep: keep)
        return .handled
    }
}
