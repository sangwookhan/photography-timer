// Copyright © 2026 Sangwook Han
// SPDX-License-Identifier: Apache-2.0

import Foundation
import os
import PTimerKit
import PTimerCore

/// Feature flags. A feature still in development lives on the main branch
/// and stays out of every release build behind its flag until it is complete:
/// a flag is on in debug builds and off in release builds. To add a flag, add
/// one line here; nothing else decides what a build provides.
enum FeatureFlags {
    /// Feature flag for the whole shooting record capability (sessions and
    /// notes today): on in development builds, off in every release build
    /// (SESSION-AVAIL-001). Every part added to the capability later is put
    /// behind this same flag (SESSION-AVAIL-009).
    #if DEBUG
    static let shootingRecord = true
    #else
    static let shootingRecord = false
    #endif
}

@MainActor
enum ViewModelDependencyFactory {
    /// `recordsDirectory` holds the timer archive and session notes. With
    /// `shootingSessionsEnabled` off, stored sessions and notes are neither
    /// read nor written and stay as they are. Tests replace `writeRecords` to
    /// make saving the timer archive fail.
    static func production(
        recordsDirectory: URL = .applicationSupportDirectory.appending(path: "PTimer", directoryHint: .isDirectory),
        shootingSessionsEnabled: Bool = FeatureFlags.shootingRecord,
        writeRecords: @escaping (Data, URL) throws -> Void = { try $0.write(to: $1, options: .atomic) }
    ) -> ViewModelDependencies {
        // The shared audio coordinator: the completion feedback (foreground
        // alarm) and the UI (observing soundingTimerID to offer stop-alarm) use
        // one instance and one AVAudioSession (PTIMER-73).
        let timerAudio = AVAudioTimerAlarmPlayer.shared
        let records = makeTimerRecords(directory: recordsDirectory, writeRecords: writeRecords)
        #if DEBUG
        let sessionTiming: ShootingSessionTimingStoring = UserDefaultsShootingSessionTimingStore()
        #else
        let sessionTiming: ShootingSessionTimingStoring = NoOpShootingSessionTimingStore()
        #endif
        return ViewModelDependencies(
            calculator: ExposureCalculator(),
            timerManager: TimerManager(
                completionAlertService: ForegroundTimerCompletionAlertService(
                    feedbackPlayer: SystemTimerCompletionFeedbackPlayer(alarmPlayer: timerAudio)
                ),
                completionNotificationScheduler: UserNotificationTimerCompletionScheduler(),
                persistenceStore: TimerRecordRuntimeStore(repository: records)
            ),
            presetFilms: LaunchPresetFilmCatalogV2.userSelectableFilms,
            contextPersistenceStore: UserDefaultsCalculatorContextStore(),
            cameraSlotSessionPersistenceStore: UserDefaultsCameraSlotSessionStore(),
            cameraNameSequenceStore: UserDefaultsCameraNameSequenceStore(),
            metadataPersistenceStore: TimerRecordMetadataStore(repository: records),
            displaySettingStore: UserDefaultsDisplaySettingStore(),
            lockScreenTargetExposer: ActivityKitLockScreenTimerTargetExposer(),
            customFilmLibrary: CustomFilmLibrary(
                store: UserDefaultsCustomFilmLibraryStore()
            ),
            filterInventoryStore: UserDefaultsFilterInventoryStore(),
            initialFilterInventory: .samples(),
            shootingSessionStore: shootingSessionsEnabled ? records : NoOpShootingSessionStore(),
            shootingSessionTimingStore: sessionTiming,
            shootingSessionNoteStore: shootingSessionsEnabled
                ? makeSessionNotes(
                    directory: recordsDirectory.appending(path: "session-notes", directoryHint: .isDirectory)
                )
                : NoOpShootingSessionNoteStore(),
            shootingSessionsEnabled: shootingSessionsEnabled
        )
    }

    private static func makeTimerRecords(
        directory: URL,
        writeRecords: @escaping (Data, URL) throws -> Void
    ) -> TimerRecordRepository {
        let url = directory.appending(path: "timer-records.json")
        let needsMigration = !FileManager.default.fileExists(atPath: url.path)
        return TimerRecordRepository(
            read: {
                do { return try Data(contentsOf: url) } catch let error as CocoaError where error.code == .fileReadNoSuchFile { return nil }
            },
            write: { data in
                do {
                    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                    try writeRecords(data, url)
                    // Retire the migration source only after the complete archive
                    // is retained, so later absence cannot replay stale History.
                    UserDefaultsTimerPersistenceStore().clearSnapshot()
                    UserDefaultsTimerMetadataStore().clearSnapshot()
                    return .saved
                } catch let error as CocoaError where error.code == .fileWriteOutOfSpace {
                    // An atomic write that ran out of space never replaced the file.
                    return .outOfSpace
                } catch { return .uncertain }
            },
            quarantine: { data in
                try? data.write(to: directory.appending(path: "timer-records.quarantine.json"), options: .atomic)
                Logger(subsystem: "com.sangwook.ptimer", category: "persistence")
                    .error("Timer record archive recovery required; original data quarantined.")
            },
            legacyTimers: needsMigration ? UserDefaultsTimerPersistenceStore().loadSnapshot() : nil,
            legacyMetadata: needsMigration ? UserDefaultsTimerMetadataStore().loadSnapshot() : nil
        )
    }

    /// One file per session, so an unreadable note cannot affect another session.
    static func makeSessionNotes(directory: URL) -> ShootingSessionNoteStoring {
        func url(_ sessionID: UUID) -> URL { directory.appending(path: "\(sessionID.uuidString).json") }
        return ShootingSessionNoteRepository(
            read: { sessionID in
                do {
                    return try Data(contentsOf: url(sessionID))
                } catch let error as CocoaError where error.code == .fileReadNoSuchFile { return nil }
            },
            write: { sessionID, data in
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                try data.write(to: url(sessionID), options: .atomic)
            }
        )
    }

    static func test() -> ViewModelDependencies {
        ViewModelDependencies(
            calculator: ExposureCalculator(),
            timerManager: TimerManager(),
            presetFilms: LaunchPresetFilmCatalogV2.userSelectableFilms,
            contextPersistenceStore: NoOpCalculatorContextStore(),
            cameraSlotSessionPersistenceStore: NoOpCameraSlotSessionPersistenceStore(),
            metadataPersistenceStore: NoOpTimerMetadataPersistenceStore(),
            lockScreenTargetExposer: NoOpLockScreenTimerTargetExposer(),
            customFilmLibrary: CustomFilmLibrary(
                store: NoOpCustomFilmLibraryStore()
            )
        )
    }
}
