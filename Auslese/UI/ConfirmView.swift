import SwiftUI

/// The only place anything leaves the library: a final look before photos move to Recently Deleted.
struct ConfirmView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var candidates: [String] = []
    @State private var working = false

    var body: some View {
        let removing = candidates.filter { model.decisions[$0]?.keep == false }
        VStack(alignment: .leading, spacing: 16) {
            Text(removing.isEmpty ? "Finish Review?" : "Move \(removing.count) Photos to Recently Deleted?")
                .font(.title2.weight(.semibold))

            Text(removing.isEmpty
                 ? "You're keeping every photo in the groups you reviewed. Finishing saves your choices so they won't be suggested again."
                 : "This frees about \(model.bytes(removing).fileSize). You can restore them from Recently Deleted in Photos for 30 days. With iCloud Photos, they're also removed from your other devices.")
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            if !candidates.isEmpty {
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 92), spacing: 8)], spacing: 8) {
                        ForEach(candidates, id: \.self) { id in
                            let keep = model.decisions[id]?.keep == true
                            PhotoImage(id: id, maxPixel: 240, cornerRadius: 4)
                                .frame(height: 80)
                                .opacity(keep ? 0.3 : 1)
                                .overlay(alignment: .bottomTrailing) {
                                    if keep {
                                        Image(systemName: "checkmark.circle.fill")
                                            .symbolRenderingMode(.palette)
                                            .foregroundStyle(.white, .green)
                                            .padding(4)
                                    }
                                }
                                .contentShape(.rect)
                                .onTapGesture { model.toggleStaged(id) }
                                .help(keep ? "Keeping. Click to delete." : "Click to keep this photo instead.")
                        }
                    }
                }
                .frame(minHeight: 100, maxHeight: 320)
                Text("Click a photo to keep it instead.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            HStack {
                if working { ProgressView().controlSize(.small) }
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(removing.isEmpty ? "Finish" : "Move to Recently Deleted", role: removing.isEmpty ? nil : .destructive) {
                    working = true
                    Task {
                        await model.commit()
                        working = false
                    }
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
            }
            .disabled(working)
        }
        .padding(24)
        .frame(width: 620)
        .onAppear { candidates = model.pendingRemoval }
    }
}
