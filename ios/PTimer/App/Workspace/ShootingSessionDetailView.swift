// Copyright © 2026 Sangwook Han
// SPDX-License-Identifier: Apache-2.0

import PTimerKit
import SwiftUI

struct ShootingSessionDetailView: View {
    let title: String
    let sections: [TimerWorkspaceSection]
    @StateObject private var noteModel: ShootingSessionNoteModel
    @FocusState private var isEditingNote: Bool

    init(
        title: String,
        sections: [TimerWorkspaceSection],
        noteModel: @autoclosure @escaping () -> ShootingSessionNoteModel
    ) {
        self.title = title
        self.sections = sections
        _noteModel = StateObject(wrappedValue: noteModel())
    }

    var body: some View {
        List {
            noteSection
            ForEach(sections) { section in
                Section(section.title) {
                    ForEach(section.items) { item in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(item.title ?? String(localized: "Timer"))
                                .font(.headline)
                            if let subtitle = item.identitySubtitle {
                                Text(subtitle).font(.subheadline).foregroundStyle(.secondary)
                            }
                            Text(item.remainingText).monospacedDigit()
                            if let total = item.totalDurationText {
                                Text(total).font(.footnote).foregroundStyle(.secondary)
                            }
                            if let timing = item.timingText {
                                Text(timing).font(.footnote).foregroundStyle(.secondary)
                            }
                            if let context = item.contextText {
                                Text(context).font(.footnote).foregroundStyle(.secondary)
                            }
                            if let filters = item.filterReferenceText {
                                Text(filters).font(.footnote).foregroundStyle(.secondary)
                            }
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier("session-timer-\(item.id.uuidString)")
                    }
                }
            }
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("shooting-session-detail")
        .scrollDismissesKeyboard(.interactively)
        .alert("Note could not be loaded", isPresented: isPresenting(.load)) {
            Button("OK") { noteModel.acknowledgeFailure() }
        } message: {
            Text("This session will continue without its saved note. Saving a new note may replace it.")
        }
        .alert("Note was not saved", isPresented: isPresenting(.save)) {
            Button("OK") { noteModel.acknowledgeFailure() }
        } message: {
            Text("Your text is still here. Try saving again.")
        }
    }

    private func isPresenting(_ failure: ShootingSessionNoteModel.Failure) -> Binding<Bool> {
        Binding(
            get: { noteModel.failure == failure },
            set: { if !$0 { noteModel.acknowledgeFailure() } }
        )
    }

    private var noteSection: some View {
        Section("Session note") {
            TextField("Write a note", text: $noteModel.text, axis: .vertical)
                .focused($isEditingNote)
                .accessibilityIdentifier("session-note-input")
            if let enteredAt = noteModel.note?.enteredAt {
                Text("Entered \(enteredAt.formatted(date: .abbreviated, time: .shortened))")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("session-note-entered-at")
            }
            Button("Save note") {
                noteModel.save()
                isEditingNote = noteModel.failure != nil
            }
            .disabled(!noteModel.canSave)
            .accessibilityIdentifier("session-note-save")
        }
    }
}
