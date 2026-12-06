//
//  ConfirmView.swift
//  Auslese
//
//  Created by Jonas Richard Richter on 05.12.26.
//  Copyright © 2026 Jonas Richard Richter.
//  SPDX-License-Identifier: GPL-3.0-or-later
//

import SwiftUI

/// The only place anything leaves the library (or goes to the review album): one look at what goes, then Delete.
/// Click (or arrows + Space/K/D) keeps a photo instead; Return confirms, Escape cancels.
struct ConfirmView: View {
    private static let columns = 6

    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var candidates: [String] = []
    @State private var cursor = 0
    @State private var working = false
    @FocusState private var gridFocused: Bool

    var body: some View {
        let removing = candidates.filter { model.decisions[$0]?.keep == false }
        let toAlbum = model.settings.removalTarget == .album
        let saving = removing.isEmpty || model.isTestRun  // a test run keeps every photo
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 4) {
                Text(
                    saving
                        ? .confirmTitleSave : toAlbum ? .confirmTitleAlbum(count: removing.count) : .confirmTitleDelete(count: removing.count)
                )
                .font(.title2.weight(.bold).width(.expanded))
                .contentTransition(.numericText(value: Double(removing.count)))
                Text(
                    saving
                        ? .confirmMessageSave
                        : toAlbum
                            ? .confirmMessageAlbum(album: String(localized: .albumTitle))
                            : .confirmMessageDelete(size: model.bytes(removing).fileSize)
                )
                .foregroundStyle(.secondary)
                .contentTransition(.numericText(value: Double(removing.count)))
            }
            // Keeping a photo here rolls the count and the size down, so the change is seen where it matters.
            .animation(reduceMotion ? nil : .snappy(duration: 0.3), value: removing.count)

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
                                    .accessibilityLabel(
                                        model.decisions[id]?.keep == true
                                            ? .accessibilityConfirmKeeping(position: index + 1, count: candidates.count)
                                            : .accessibilityConfirmDeleting(position: index + 1, count: candidates.count)
                                    )
                                    .accessibilityAction {
                                        cursor = index
                                        model.setStaged(id)
                                    }
                            }
                        }
                    }
                    .frame(minHeight: 90, maxHeight: 280)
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
            }

            HStack {
                if working { ProgressView().controlSize(.small) }
                Spacer()
                Button(.actionCancel, role: .cancel) { dismiss() }
                    .buttonStyle(.glass)
                    .tint(nil)  // on macOS a glass button takes the window's tint; Cancel stays neutral and readable
                    .keyboardShortcut(.cancelAction)
                Button(
                    saving ? .actionSave : toAlbum ? .actionMoveToAlbum : .actionDelete,
                    role: saving || toAlbum ? nil : .destructive
                ) {
                    working = true
                    Task {
                        await model.commit()
                        working = false
                    }
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.glassProminent)
                .tint(saving || toAlbum ? Color.brand : .red)
            }
            .controlSize(.large)
            .buttonBorderShape(.capsule)
            .disabled(working)
        }
        .padding(24)
        .frame(width: 600)
        .onAppear {
            // The sheet opens with its count; only later changes roll.
            withTransaction(\.disablesAnimations, true) { candidates = model.pendingRemoval }
            gridFocused = true
        }
        // Anything staged while the sheet is open shows up here too: Delete never removes a photo that isn't on screen.
        .onChange(of: model.pendingRemoval) { _, staged in
            candidates += staged.filter { !candidates.contains($0) }
        }
    }

    /// Photos to delete look normal; one you keep instead fades and shows a check.
    private func thumbnail(_ id: String, focused: Bool) -> some View {
        let keep = model.decisions[id]?.keep == true
        return PhotoImage(id: id, maxPixel: 240, cornerRadius: 6, fill: true)
            .aspectRatio(1, contentMode: .fit)
            .dimmed(keep)  // here the photos being kept instead fade
            .overlay(alignment: .bottomTrailing) {
                if keep {
                    Image(systemName: "checkmark")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.white)
                        .frame(width: 22, height: 22)
                        .glassEffect(.regular.tint(.green), in: .circle)
                        .padding(4)
                        .transition(.scale(scale: 0.4).combined(with: .opacity))
                }
            }
            .animation(reduceMotion ? .easeOut(duration: 0.15) : .spring(duration: 0.3, bounce: 0.4), value: keep)  // the check pops, the photo fades
            .overlay { RoundedRectangle(cornerRadius: 6).strokeBorder(Color.brand, lineWidth: focused ? 3 : 0) }
            .contentShape(.rect)
            .help(keep ? .confirmPhotoKeepingHelp : .confirmPhotoDeletingHelp)
            .accessibilityElement()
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

#Preview("Confirm") {
    ConfirmView()
        .tint(Color.brand)  // as ContentView sets it for the app
        .environment(AppModel.preview(staged: true))
}

#Preview("Confirm, test run") {
    let model = AppModel.preview(staged: true)
    model.isTestRun = true
    return ConfirmView().tint(Color.brand).environment(model)
}
