// Copyright © 2026 Sangwook Han
// SPDX-License-Identifier: Apache-2.0

import PTimerKit
import SwiftUI

struct ShootingSessionDetailView: View {
    let title: String
    let sections: [TimerWorkspaceSection]
    /// Starts typing at once, at the end of any saved text (SESSION-NOTE-016).
    let startsEditing: Bool
    @StateObject private var noteModel: ShootingSessionNoteModel
    @FocusState private var isEditingNote: Bool
    private static let noteFieldID = "note-field"

    init(
        title: String,
        sections: [TimerWorkspaceSection],
        startsEditing: Bool = false,
        noteModel: @autoclosure @escaping () -> ShootingSessionNoteModel
    ) {
        self.title = title
        self.sections = sections
        self.startsEditing = startsEditing
        _noteModel = StateObject(wrappedValue: noteModel())
    }

    var body: some View {
        ScrollViewReader { proxy in
            List {
                noteSection
                ForEach(sections) { section in
                    Section(section.title) {
                        ForEach(section.items) { item in
                            VStack(alignment: .leading, spacing: 6) {
                                Text(item.title ?? String(localized: "Timer"))
                                    .font(.headline)
                                if item.exposureSourceLabel != nil {
                                    TimerExposureLine(item: item, font: .subheadline, secondsFont: .caption)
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
            .onChange(of: noteModel.text) { old, new in
                // A growing list row does not follow the cursor by itself.
                // The last character may be replaced while composing.
                guard isEditingNote, new.hasPrefix(old.dropLast()) else { return }
                proxy.scrollTo(Self.noteFieldID, anchor: .bottom)
            }
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("shooting-session-detail")
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if isEditingNote || noteModel.canSave { saveBar }
        }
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
        .alert("Note was not saved", isPresented: isPresenting(.sessionUnavailable)) {
            Button("OK") { noteModel.acknowledgeFailure() }
        } message: {
            Text("Session data could not be read. Copy your text, close this note, and open it again.")
        }
        .onAppear {
            if startsEditing, noteModel.failure == nil { isEditingNote = true }
        }
    }

    private func isPresenting(_ failure: ShootingSessionNoteModel.Failure) -> Binding<Bool> {
        Binding(
            get: { noteModel.failure == failure },
            set: { if !$0 { noteModel.acknowledgeFailure() } }
        )
    }

    private var noteSection: some View {
        Section {
            TextField("Write a note", text: $noteModel.text, axis: .vertical)
                .lineLimit(3...)
                .focused($isEditingNote)
                .id(Self.noteFieldID)
                .accessibilityIdentifier("session-note-input")
        } header: {
            Text("Session note")
        } footer: {
            if let enteredAt = noteModel.note?.enteredAt {
                Text("Entered \(enteredAt.formatted(date: .abbreviated, time: .shortened))")
                    .accessibilityIdentifier("session-note-entered-at")
            }
        }
    }

    /// Stays above the keyboard so a long note cannot hide it, and present
    /// for the whole edit so that it never appears over the cursor.
    private var saveBar: some View {
        Button {
            noteModel.save()
            isEditingNote = noteModel.failure != nil
        } label: {
            Text("Save note")
                .fontWeight(.semibold)
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.borderedProminent)
        .buttonBorderShape(.capsule)
        .controlSize(.large)
        .disabled(!noteModel.canSave)
        // The system's disabled fill is nearly invisible on this bar.
        .background(noteModel.canSave ? .clear : Color(.systemFill), in: .capsule)
        .accessibilityIdentifier("session-note-save")
        .padding(.horizontal)
        .padding(.vertical, 8)
        .background(.bar)
    }
}

/// The note opened from the shooting screen without choosing a session.
struct ShootingNoteSheet: View {
    @ObservedObject var noteModel: ShootingSessionNoteModel
    let sessions: ShootingSessionLedger
    let snapshot: BottomSheetWorkspaceSnapshot
    let onClose: () -> Void

    var body: some View {
        NavigationStack {
            ShootingSessionDetailView(
                title: title,
                sections: sessions.sections(for: noteModel.sessionID, from: snapshot),
                startsEditing: true,
                noteModel: noteModel
            )
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Close", systemImage: "xmark", action: onClose)
                        .accessibilityIdentifier("shooting-note-close-button")
                }
            }
        }
        // A downward swipe must not discard unsaved text; Close still does.
        .interactiveDismissDisabled(noteModel.canSave)
    }

    private var title: String {
        switch noteModel.sessionState {
        case .existing: sessions.title(for: noteModel.sessionID)
        case .new: String(localized: "New session")
        case .unavailable: String(localized: "Session note")
        }
    }
}
