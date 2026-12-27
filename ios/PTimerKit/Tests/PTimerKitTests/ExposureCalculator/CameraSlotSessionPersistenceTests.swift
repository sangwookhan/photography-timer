// Copyright © 2026 Sangwook Han
// SPDX-License-Identifier: Apache-2.0

import XCTest
import PTimerKit
import PTimerCore

/// End-to-end tests for the multi-slot persistence layer:
/// `CameraSlotSessionPersistenceController`, the
/// `PersistentCameraSlotSessionSnapshot` schema, and the ViewModel's
/// restore/save wiring. Covers the four scenarios called out in the
/// PTIMER-120 follow-up spec: 4-slot save+restore, active-slot
/// restore, inactive-slot restore, legacy-context migration, and
/// safe fallback for invalid stored film references.
@MainActor
final class CameraSlotSessionPersistenceTests: XCTestCase {

    // MARK: - 4-slot save and restore

    func testAllFourCameraSlotsSaveAndRestore() throws {
        let sessionStore = InMemorySessionStore()
        let viewModel = makeViewModel(sessionStore: sessionStore)
        let triX = try XCTUnwrap(
            viewModel.availablePresetFilms.first { $0.canonicalStockName == "Tri-X 400" }
        )
        let portra = try XCTUnwrap(
            viewModel.availablePresetFilms.first { $0.canonicalStockName.contains("Portra 400") }
        )

        // Configure each slot with its own state.
        viewModel.selectPresetFilm(triX)
        viewModel.baseShutter = 1.0 / 60.0
        viewModel.ndStop = 4

        viewModel.selectCameraSlot(.camera2)
        viewModel.selectPresetFilm(portra)
        viewModel.baseShutter = 1.0 / 15.0
        viewModel.ndStop = 6

        viewModel.selectCameraSlot(.camera3)
        viewModel.baseShutter = 1.0 / 8.0
        viewModel.ndStop = 10

        viewModel.selectCameraSlot(.camera4)
        viewModel.baseShutter = 1.0
        viewModel.ndStop = 0

        // Bring the persisted snapshot up by activating Camera 1
        // again so its state is captured into the inactive map and
        // the session save reflects all four slots.
        viewModel.selectCameraSlot(.camera1)

        // Simulate a relaunch: build a fresh ViewModel against the
        // same store. Each slot should restore its own values.
        let restored = makeViewModel(sessionStore: sessionStore)

        XCTAssertEqual(restored.activeCameraSlotID, .camera1)
        XCTAssertEqual(restored.selectedPresetFilm?.id, triX.id)
        XCTAssertEqual(restored.baseShutter, 1.0 / 60.0, accuracy: 1e-9)
        XCTAssertEqual(restored.ndStop, 4)

        let camera2Page = restored.cameraSlotPageState(for: .camera2)
        XCTAssertEqual(camera2Page.selectedFilm?.id, portra.id)
        XCTAssertEqual(camera2Page.baseShutter, 1.0 / 15.0, accuracy: 1e-9)
        XCTAssertEqual(camera2Page.ndStep.stops, 6, accuracy: 1e-9)

        let camera3Page = restored.cameraSlotPageState(for: .camera3)
        XCTAssertNil(camera3Page.selectedFilm)
        XCTAssertEqual(camera3Page.baseShutter, 1.0 / 8.0, accuracy: 1e-9)
        XCTAssertEqual(camera3Page.ndStep.stops, 10, accuracy: 1e-9)

        let camera4Page = restored.cameraSlotPageState(for: .camera4)
        XCTAssertNil(camera4Page.selectedFilm)
        XCTAssertEqual(camera4Page.baseShutter, 1.0, accuracy: 1e-9)
        XCTAssertEqual(camera4Page.ndStep.stops, 0, accuracy: 1e-9)
    }

    /// PTIMER-209: a commercial fractional preset selected on the ND
    /// wheel survives a relaunch as its exact stop value (16.6, not
    /// 16 / 17 / the third-stop-rounded 16 2/3). The persisted entry
    /// carries the exact value in `ndStopsExact`, leaving the
    /// third-stop and whole-stop fields empty.
    func testCommercialFractionalPresetSurvivesRelaunchExactly() throws {
        let sessionStore = InMemorySessionStore()
        let viewModel = makeViewModel(sessionStore: sessionStore)

        viewModel.ndStep = NDStep(stops: 16.6)
        viewModel.selectCameraSlot(.camera2)
        viewModel.ndStep = NDStep(stops: 6.6)
        viewModel.selectCameraSlot(.camera1)

        // On-disk shape: the exact field is populated; the whole and
        // third-stop fields stay nil so pre-PTIMER-209 records are
        // untouched.
        let camera1Entry = try XCTUnwrap(sessionStore.persistedCalculator(of: .camera1))
        XCTAssertEqual(try XCTUnwrap(camera1Entry.ndStopsExact), 16.6, accuracy: 1e-9)
        XCTAssertNil(camera1Entry.ndStop)
        XCTAssertNil(camera1Entry.ndStopThirds)

        let restored = makeViewModel(sessionStore: sessionStore)
        XCTAssertEqual(restored.ndStep.stops, 16.6, accuracy: 1e-9)
        XCTAssertEqual(
            restored.cameraSlotPageState(for: .camera2).ndStep.stops, 6.6, accuracy: 1e-9
        )
    }

    /// Two-relaunch regression. The bug being fenced: on first
    /// relaunch, the restore path used to apply the active
    /// snapshot before loading the inactive map, and the trailing
    /// `persistCalculatorContext()` inside the snapshot apply read
    /// the (still empty) inactive map and overwrote the persisted
    /// session with active-only state. The result was that
    /// inactive slots disappeared on the second relaunch even
    /// though they were persisted before the first one.
    ///
    /// Verifies the fix by relaunching the ViewModel against the
    /// same store twice and checking that inactive slot state
    /// survives both transitions.
    func testInactiveSlotsSurviveTwoRelaunches() throws {
        let sessionStore = InMemorySessionStore()
        let setup = makeViewModel(sessionStore: sessionStore)
        let triX = try XCTUnwrap(
            setup.availablePresetFilms.first { $0.canonicalStockName == "Tri-X 400" }
        )

        // Configure all four slots with distinct state, then leave
        // Camera 4 active so the relaunches restore Camera 1-3 from
        // the inactive map.
        setup.selectPresetFilm(triX)
        setup.baseShutter = 1.0 / 60.0
        setup.ndStop = 4
        setup.selectCameraSlot(.camera2)
        setup.baseShutter = 1.0 / 15.0
        setup.ndStop = 6
        setup.selectCameraSlot(.camera3)
        setup.baseShutter = 1.0 / 8.0
        setup.ndStop = 10
        setup.selectCameraSlot(.camera4)

        // First relaunch.
        let firstRelaunch = makeViewModel(sessionStore: sessionStore)
        XCTAssertEqual(firstRelaunch.activeCameraSlotID, .camera4)
        XCTAssertEqual(
            firstRelaunch.cameraSlotPageState(for: .camera1).selectedFilm?.id,
            triX.id,
            "Camera 1's film must survive the first relaunch."
        )
        XCTAssertEqual(
            firstRelaunch.cameraSlotPageState(for: .camera1).baseShutter,
            1.0 / 60.0,
            accuracy: 1e-9,
            "Camera 1's base shutter must restore independently on the first relaunch."
        )
        XCTAssertEqual(
            firstRelaunch.cameraSlotPageState(for: .camera2).baseShutter,
            1.0 / 15.0,
            accuracy: 1e-9
        )
        XCTAssertEqual(
            firstRelaunch.cameraSlotPageState(for: .camera3).ndStep.stops,
            10,
            accuracy: 1e-9
        )

        // Second relaunch — this is the regression. The first
        // relaunch's restore must not have wiped the inactive
        // slots out of the persistence store.
        let secondRelaunch = makeViewModel(sessionStore: sessionStore)
        XCTAssertEqual(secondRelaunch.activeCameraSlotID, .camera4)
        XCTAssertEqual(
            secondRelaunch.cameraSlotPageState(for: .camera1).selectedFilm?.id,
            triX.id,
            "Camera 1's film must survive a second relaunch — the first relaunch's restore must not have overwritten the persisted session with active-only state."
        )
        XCTAssertEqual(
            secondRelaunch.cameraSlotPageState(for: .camera2).baseShutter,
            1.0 / 15.0,
            accuracy: 1e-9,
            "Camera 2's base shutter must survive a second relaunch."
        )
        XCTAssertEqual(
            secondRelaunch.cameraSlotPageState(for: .camera3).ndStep.stops,
            10,
            accuracy: 1e-9,
            "Camera 3's ND must survive a second relaunch."
        )
    }

    // MARK: - Target Shutter persistence

    /// PTIMER-25 follow-up: per-slot Target Shutter state must round-
    /// trip through the session snapshot. Configure distinct targets
    /// on three slots, leave a fourth without a target, then relaunch
    /// the ViewModel against the same store and confirm each slot
    /// restores its captured target (or absence of one).
    func testTargetShutterRoundTripsAcrossRelaunchPerSlot() throws {
        let sessionStore = InMemorySessionStore()
        let viewModel = makeViewModel(sessionStore: sessionStore)

        viewModel.setTargetShutter(300) // Camera 1 → 5m
        viewModel.selectCameraSlot(.camera2)
        viewModel.setTargetShutter(3600) // Camera 2 → 1h
        viewModel.selectCameraSlot(.camera3)
        viewModel.setTargetShutter(8 * 3600) // Camera 3 → 8h
        viewModel.selectCameraSlot(.camera4)
        // Camera 4 deliberately left without a target.

        // Bring the persisted snapshot up to date by switching back
        // through Camera 1 so its (live) target is captured into the
        // inactive map at session save time.
        viewModel.selectCameraSlot(.camera1)

        let restored = makeViewModel(sessionStore: sessionStore)

        XCTAssertEqual(restored.activeCameraSlotID, .camera1)
        XCTAssertEqual(restored.targetShutterSeconds ?? 0, 300, accuracy: 0.0001,
                       "Camera 1's 5m target must survive the relaunch")

        XCTAssertEqual(
            restored.cameraSlotPageState(for: .camera2).targetShutterSeconds ?? 0,
            3600,
            accuracy: 0.0001,
            "Camera 2's 1h target must persist on its inactive snapshot"
        )
        XCTAssertEqual(
            restored.cameraSlotPageState(for: .camera3).targetShutterSeconds ?? 0,
            8 * 3600,
            accuracy: 0.0001,
            "Camera 3's 8h target must persist on its inactive snapshot"
        )
        XCTAssertNil(
            restored.cameraSlotPageState(for: .camera4).targetShutterSeconds,
            "Camera 4 had no target set — restore must surface nil, not a leaked value"
        )
    }

    /// Sanitises a corrupted target value at decode time. A negative
    /// or non-finite value must be treated as "no target" rather than
    /// resurfacing as an invalid timer duration.
    func testCorruptedPersistedTargetIsSanitisedAtDecodeTime() {
        let snapshot = PersistentCameraSlotSessionSnapshot(
            schemaVersion: PersistentCameraSlotSessionSnapshot.currentSchemaVersion,
            activeSlotIDRaw: CameraSlotID.camera1.rawValue,
            slots: [
                PersistentCameraSlotCalculatorSnapshot(
                    slotIDRaw: CameraSlotID.camera1.rawValue,
                    selectedPresetFilmID: nil,
                    selectedProfileID: nil,
                    baseShutterSeconds: 1,
                    ndStop: 0,
                    targetShutterSeconds: -10
                ),
            ]
        )
        let sessionStore = InMemorySessionStore()
        sessionStore.saveSnapshot(snapshot)

        let restored = makeViewModel(sessionStore: sessionStore)

        XCTAssertNil(restored.targetShutterSeconds,
                     "Negative persisted target must decode as nil")
        XCTAssertFalse(restored.isTargetShutterActive)
    }

    // MARK: - Legacy migration

    func testLegacySingleContextMigratesToSessionOnFirstLaunch() throws {
        // First-launch state: legacy store has Camera 1 data, new
        // session store is empty. The ViewModel must apply the
        // legacy data to the active slot, then write a session
        // snapshot so the next launch reads the new schema.
        let legacyStore = InMemoryContextStore()
        let film = try XCTUnwrap(
            makeViewModel().availablePresetFilms.first { $0.canonicalStockName == "Tri-X 400" }
        )
        legacyStore.saveSnapshot(
            PersistentCalculatorContextSnapshot(
                selectedPresetFilmID: film.id,
                baseShutterSeconds: 1.0 / 60.0,
                ndStop: 6,
                ndStopThirds: nil,
                exposureScaleMode: nil,
                activeCameraSlotIDRaw: nil
            )
        )
        let sessionStore = InMemorySessionStore()

        let viewModel = makeViewModel(sessionStore: sessionStore, legacyStore: legacyStore)

        XCTAssertEqual(viewModel.activeCameraSlotID, .camera1)
        XCTAssertEqual(viewModel.selectedPresetFilm?.id, film.id)
        XCTAssertEqual(viewModel.baseShutter, 1.0 / 60.0, accuracy: 1e-9)
        XCTAssertEqual(viewModel.ndStop, 6)

        // The next launch should NOT touch the legacy store; the
        // session snapshot should be self-sufficient.
        let restored = makeViewModel(
            sessionStore: sessionStore,
            legacyStore: InMemoryContextStore() // empty legacy
        )
        XCTAssertEqual(restored.selectedPresetFilm?.id, film.id)
        XCTAssertEqual(restored.baseShutter, 1.0 / 60.0, accuracy: 1e-9)
        XCTAssertEqual(restored.ndStop, 6)
    }

    // MARK: - Safe fallback for invalid stored film

    func testInvalidFilmReferenceInPersistedSlotRestoresAsNoFilm() throws {
        let sessionStore = InMemorySessionStore()
        sessionStore.saveSnapshot(
            PersistentCameraSlotSessionSnapshot(
                schemaVersion: PersistentCameraSlotSessionSnapshot.currentSchemaVersion,
                activeSlotIDRaw: "camera2",
                slots: [
                    PersistentCameraSlotCalculatorSnapshot(
                        slotIDRaw: "camera1",
                        selectedPresetFilmID: "definitely-not-a-real-film-id",
                        selectedProfileID: nil,
                        baseShutterSeconds: 1.0 / 30.0,
                        ndStop: 0,
                        ndStopThirds: nil,
                        exposureScaleMode: nil
                    ),
                    PersistentCameraSlotCalculatorSnapshot(
                        slotIDRaw: "camera2",
                        selectedPresetFilmID: nil,
                        selectedProfileID: nil,
                        baseShutterSeconds: 1.0 / 60.0,
                        ndStop: 4,
                        ndStopThirds: nil,
                        exposureScaleMode: nil
                    ),
                ]
            )
        )

        let viewModel = makeViewModel(sessionStore: sessionStore)

        // Active slot: camera2, intact.
        XCTAssertEqual(viewModel.activeCameraSlotID, .camera2)
        XCTAssertNil(viewModel.selectedPresetFilm)
        XCTAssertEqual(viewModel.baseShutter, 1.0 / 60.0, accuracy: 1e-9)

        // Camera 1's invalid film id must NOT crash or mislabel —
        // it falls back to "No film".
        let camera1Page = viewModel.cameraSlotPageState(for: .camera1)
        XCTAssertNil(camera1Page.selectedFilm)
        XCTAssertEqual(camera1Page.filmSelectionDisplayState.primaryText, "No film")
    }

    /// PTIMER-168 renamed the migrated default profile ids from
    /// `…-official-formula` to `…-official-table`. A session persisted by
    /// an older build could still carry the stale id as a selected
    /// profile override. Restore must treat the unknown id as a dropped
    /// override and fall back to the film's current default (table)
    /// profile, keeping the film selected rather than crashing or losing
    /// it. (The 8 migrated stocks are single-profile, so in practice
    /// their id is never persisted as an override — but the fallback
    /// guard must hold regardless.)
    func testStaleMigratedProfileIDFallsBackToDefaultTableProfile() throws {
        let film = try XCTUnwrap(
            makeViewModel().availablePresetFilms.first { $0.canonicalStockName == "Tri-X 400" }
        )
        let sessionStore = InMemorySessionStore()
        sessionStore.saveSnapshot(
            PersistentCameraSlotSessionSnapshot(
                schemaVersion: PersistentCameraSlotSessionSnapshot.currentSchemaVersion,
                activeSlotIDRaw: "camera1",
                slots: [
                    PersistentCameraSlotCalculatorSnapshot(
                        slotIDRaw: "camera1",
                        selectedPresetFilmID: film.id,
                        selectedProfileID: "kodak-tri-x-official-formula", // stale pre-PTIMER-168 id
                        baseShutterSeconds: 1,
                        ndStop: 0,
                        ndStopThirds: nil,
                        exposureScaleMode: nil
                    ),
                ]
            )
        )

        let restored = makeViewModel(sessionStore: sessionStore)

        let page = restored.cameraSlotPageState(for: .camera1)
        XCTAssertEqual(
            page.selectedFilm?.id,
            film.id,
            "Tri-X 400 must survive restore despite the stale profile override id."
        )
        XCTAssertNil(
            page.selectedProfileOverride,
            "An unknown stale profile id must be dropped as an override, not retained."
        )
        XCTAssertEqual(
            page.selectedFilm?.profiles.first?.id,
            "kodak-tri-x-official-graph-table",
            "The active profile must fall back to the current default table profile."
        )
        XCTAssertEqual(
            restored.filmModeExposureResultState?.reciprocityState.badgeText,
            "Table-derived",
            "Restored Tri-X must evaluate through the official table model."
        )
    }

    func testPersistedHiddenCommunityProfileNormalizesToOfficialPrimary() throws {
        // PTIMER-158: a persisted community/practical (unofficial) override is
        // hidden for this release, so on restore it must normalize back to the
        // film's official primary profile rather than reappearing as the
        // active model.
        let film = try XCTUnwrap(
            makeViewModel().availablePresetFilms.first { $0.canonicalStockName == "Portra 400" }
        )
        let sessionStore = InMemorySessionStore()
        sessionStore.saveSnapshot(
            PersistentCameraSlotSessionSnapshot(
                schemaVersion: PersistentCameraSlotSessionSnapshot.currentSchemaVersion,
                activeSlotIDRaw: "camera1",
                slots: [
                    PersistentCameraSlotCalculatorSnapshot(
                        slotIDRaw: "camera1",
                        selectedPresetFilmID: film.id,
                        selectedProfileID: "kodak-portra-400-unofficial-practical",
                        baseShutterSeconds: 10,
                        ndStop: 0,
                        ndStopThirds: nil,
                        exposureScaleMode: nil
                    ),
                ]
            )
        )

        let restored = makeViewModel(sessionStore: sessionStore)
        let page = restored.cameraSlotPageState(for: .camera1)
        XCTAssertEqual(page.selectedFilm?.id, film.id, "Portra 400 must survive restore.")
        XCTAssertNil(
            page.selectedProfileOverride,
            "The hidden community override must be dropped, not retained."
        )
        XCTAssertEqual(
            page.selectedFilm?.profiles.first?.id,
            "kodak-portra-400-official-threshold",
            "The active profile must fall back to the film's official primary."
        )
    }

    func testSchemaVersionMismatchIsIgnoredOnLoad() {
        let sessionStore = InMemorySessionStore()
        // Persist a snapshot with a future schema version. The store
        // must reject it on load (returning nil) so the ViewModel
        // falls back to the legacy path / fresh defaults rather
        // than acting on misinterpreted data.
        sessionStore.saveSnapshot(
            PersistentCameraSlotSessionSnapshot(
                schemaVersion: PersistentCameraSlotSessionSnapshot.currentSchemaVersion + 100,
                activeSlotIDRaw: "camera3",
                slots: []
            )
        )

        let viewModel = makeViewModel(sessionStore: sessionStore)
        XCTAssertEqual(viewModel.activeCameraSlotID, .camera1)
    }

    // MARK: - Camera name persistence

    func testRenamedCamerasRoundTripAcrossRelaunch() throws {
        let sessionStore = InMemorySessionStore()
        let viewModel = makeViewModel(sessionStore: sessionStore)

        viewModel.renameCamera(.camera1, to: "Hasselblad 500CM")
        viewModel.renameCamera(.camera3, to: "Mamiya 7")

        let restored = makeViewModel(sessionStore: sessionStore)

        XCTAssertEqual(restored.cameraSlotIdentity(for: .camera1)?.displayName, "Hasselblad 500CM")
        XCTAssertEqual(restored.cameraSlotIdentity(for: .camera3)?.displayName, "Mamiya 7")
        // Untouched cameras keep the frozen default names.
        XCTAssertEqual(restored.cameraSlotIdentity(for: .camera2)?.displayName, "Camera 2")
        XCTAssertEqual(restored.cameraSlotIdentity(for: .camera4)?.displayName, "Camera 4")
    }

    /// Calculator state and names persist together; the four-camera
    /// save/restore keeps working when a subset has been renamed.
    func testFourCameraSaveAndRestoreKeepsRenamesWithCalculatorState() throws {
        let sessionStore = InMemorySessionStore()
        let viewModel = makeViewModel(sessionStore: sessionStore)
        let triX = try XCTUnwrap(
            viewModel.availablePresetFilms.first { $0.canonicalStockName == "Tri-X 400" }
        )

        viewModel.selectPresetFilm(triX)
        viewModel.baseShutter = 1.0 / 60.0
        viewModel.ndStop = 4
        viewModel.renameCamera(.camera1, to: "Hasselblad 500CM")

        viewModel.selectCameraSlot(.camera3)
        viewModel.baseShutter = 1.0 / 8.0
        viewModel.ndStop = 10
        viewModel.renameCamera(.camera3, to: "Mamiya 7")

        viewModel.selectCameraSlot(.camera1)

        let restored = makeViewModel(sessionStore: sessionStore)
        XCTAssertEqual(restored.activeCameraSlotID, .camera1)
        XCTAssertEqual(restored.activeCameraSlot?.displayName, "Hasselblad 500CM")
        XCTAssertEqual(restored.selectedPresetFilm?.id, triX.id)
        XCTAssertEqual(restored.baseShutter, 1.0 / 60.0, accuracy: 1e-9)

        let camera3Page = restored.cameraSlotPageState(for: .camera3)
        XCTAssertEqual(camera3Page.cameraDisplayName, "Mamiya 7")
        XCTAssertEqual(camera3Page.baseShutter, 1.0 / 8.0, accuracy: 1e-9)
        XCTAssertEqual(camera3Page.ndStep.stops, 10, accuracy: 1e-9)
        XCTAssertEqual(restored.cameraSlotIdentity(for: .camera2)?.displayName, "Camera 2")
        XCTAssertEqual(restored.cameraSlotIdentity(for: .camera4)?.displayName, "Camera 4")
    }

    // MARK: - PTIMER-168: film + model selection survives relaunch
    //
    // Regression coverage for the manual-test failure where a film /
    // reciprocity-model selection reverted to a previous or default
    // model after kill/relaunch. Root cause: selection mutations wrote
    // only the legacy single-context snapshot (no profile id); the
    // multi-slot session store — the restore source of truth — was
    // refreshed only when a later calc-input change happened to run.
    // These assert the restored film id AND profile/model id, not just
    // corrected exposure.

    /// Selects `filmStockName` on a fresh ViewModel (optionally flipping
    /// the model to `firstProfileID` then to `profileID`), then
    /// "relaunches" against the same session store and returns the
    /// restored active-slot page. No calc-input change is performed —
    /// the selection itself must be enough to persist the choice.
    private func restoredActiveSlotPage(
        selecting filmStockName: String,
        firstSelectingProfileID firstProfileID: String? = nil,
        thenSelectingProfileID profileID: String? = nil,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws -> CameraSlotPageState {
        let sessionStore = InMemorySessionStore()
        let viewModel = makeViewModel(sessionStore: sessionStore)
        let film = try XCTUnwrap(
            viewModel.availablePresetFilms.first { $0.canonicalStockName == filmStockName },
            "Film '\(filmStockName)' must exist in the catalog.",
            file: file, line: line
        )
        viewModel.selectPresetFilm(film)
        if let firstProfileID {
            viewModel.selectProfileVariant(profileID: firstProfileID)
        }
        if let profileID {
            viewModel.selectProfileVariant(profileID: profileID)
        }
        return makeViewModel(sessionStore: sessionStore).cameraSlotPageState(for: .camera1)
    }

    /// Reported failure: Portra Official reverting to Unofficial after
    /// relaunch. Selecting Unofficial first writes it to the session;
    /// switching back to Official must overwrite that, not leave a
    /// stale Unofficial id behind. Official is the catalog default, so
    /// the restored override clears to nil.
    func testOfficialProfileSurvivesRelaunchAfterPreviouslyChoosingUnofficial() throws {
        let page = try restoredActiveSlotPage(
            selecting: "Portra 400",
            firstSelectingProfileID: "kodak-portra-400-unofficial-practical",
            thenSelectingProfileID: "kodak-portra-400-official-threshold"
        )
        XCTAssertEqual(page.selectedFilm?.canonicalStockName, "Portra 400")
        XCTAssertNil(
            page.selectedProfileOverride,
            "Official is the catalog default; the override must clear instead of restoring a stale Unofficial."
        )
        XCTAssertEqual(page.selectedFilm?.profiles.first?.id, "kodak-portra-400-official-threshold")
    }

    /// Alternate-model persistence path: a selected alternate's profile
    /// id must round-trip through the session store. One representative
    /// (Tri-X App formula) covers every alternate — Tri-X Table,
    /// Fomapan Ohzart/App formula, Portra Unofficial — since they all
    /// flow through the same `selectProfileVariant` → session-save path.
    func testAppFormulaAlternateModelSurvivesRelaunch() throws {
        let page = try restoredActiveSlotPage(
            selecting: "Tri-X 400",
            thenSelectingProfileID: "kodak-tri-x-app-formula"
        )
        XCTAssertEqual(page.selectedFilm?.canonicalStockName, "Tri-X 400")
        XCTAssertEqual(page.selectedProfileOverride?.id, "kodak-tri-x-app-formula")
    }

    /// Film-identity persistence path: a single-profile film must
    /// survive when selecting it is the only mutation (no calc-input
    /// change to incidentally trigger a session write). One
    /// representative (Kentmere) covers the other single-profile films
    /// (T-MAX, RPX, ADOX) — same film-id-only path.
    func testPresetFilmSelectionSurvivesRelaunch() throws {
        let page = try restoredActiveSlotPage(selecting: "Kentmere 400")
        XCTAssertEqual(page.selectedFilm?.canonicalStockName, "Kentmere 400")
        XCTAssertNil(page.selectedProfileOverride)
    }

    // MARK: - Helpers

    private func makeViewModel(
        sessionStore: CameraSlotSessionPersistenceStoring = NoOpCameraSlotSessionPersistenceStore(),
        legacyStore: ExposureCalculatorContextStoring = NoOpCalculatorContextStore(),
        timerManager: TimerManaging? = nil
    ) -> ExposureCalculatorViewModel {
        ExposureCalculatorViewModel(
            calculator: ExposureCalculator(),
            timerManager: timerManager ?? FakeTimerManaging(),
            contextPersistenceStore: legacyStore,
            cameraSlotSessionPersistenceStore: sessionStore
        )
    }
}

// MARK: - Reset survives relaunch

extension CameraSlotSessionPersistenceTests {
    /// PTIMER-260: Reset used to save before it cleared the target, so
    /// quitting right after a reset brought the old target back.
    func testResetThenRelaunchKeepsTargetShutterCleared() throws {
        let sessionStore = InMemorySessionStore()
        let viewModel = makeViewModel(sessionStore: sessionStore)
        let defaults = viewModel.cameraSlotPageState(for: .camera1)
        try configureEveryResettableValue(of: viewModel)
        let configured = makeViewModel(sessionStore: sessionStore).cameraSlotPageState(for: .camera1)
        XCTAssertEqual(configured.targetShutterSeconds, 60, "The target was saved before the reset.")
        XCTAssertEqual(configured.selectedProfileOverride?.id, "kodak-tri-x-app-formula")
        XCTAssertEqual(configured.scaleMode, .fullStop)
        XCTAssertNotEqual(configured.baseShutter, defaults.baseShutter)
        XCTAssertNotEqual(configured.ndStep, defaults.ndStep)

        viewModel.resetFilmModeWorkingContext()

        let restored = makeViewModel(sessionStore: sessionStore)
        XCTAssertNil(restored.targetShutterSeconds, "A cleared target must not return.")
        XCTAssertFalse(restored.isTargetShutterActive)
        let page = restored.cameraSlotPageState(for: .camera1)
        XCTAssertNil(page.selectedFilm)
        XCTAssertNil(page.selectedProfileOverride)
        XCTAssertEqual(page.baseShutter, defaults.baseShutter, accuracy: 1e-9)
        XCTAssertEqual(page.ndStep, defaults.ndStep)
        XCTAssertEqual(page.scaleMode, .oneThirdStop)
    }

    func testSettingChangedAfterResetSurvivesRelaunch() throws {
        let sessionStore = InMemorySessionStore()
        let viewModel = makeViewModel(sessionStore: sessionStore)
        try configureEveryResettableValue(of: viewModel)

        viewModel.resetFilmModeWorkingContext()
        viewModel.ndStop = 3

        let restored = makeViewModel(sessionStore: sessionStore)
        XCTAssertEqual(restored.ndStop, 3)
        XCTAssertNil(restored.targetShutterSeconds)
        XCTAssertNil(restored.selectedPresetFilm)
    }

    func testResetThenRelaunchLeavesOtherCamerasAndNameUnchanged() throws {
        let sessionStore = InMemorySessionStore()
        let viewModel = makeViewModel(sessionStore: sessionStore)
        viewModel.selectCameraSlot(.camera2)
        try configureEveryResettableValue(of: viewModel)
        viewModel.setTargetShutter(300)
        viewModel.selectCameraSlot(.camera1)
        try configureEveryResettableValue(of: viewModel)
        viewModel.renameCamera(.camera1, to: "Field")
        let otherCamera = viewModel.cameraSlotPageState(for: .camera2)
        XCTAssertEqual(otherCamera.targetShutterSeconds, 300)

        viewModel.resetFilmModeWorkingContext()

        let restored = makeViewModel(sessionStore: sessionStore)
        XCTAssertEqual(restored.activeCameraSlotID, .camera1)
        XCTAssertEqual(restored.activeCameraSlot?.displayName, "Field")
        let restoredOther = restored.cameraSlotPageState(for: .camera2)
        XCTAssertEqual(restoredOther.targetShutterSeconds, 300)
        XCTAssertEqual(restoredOther.selectedFilm?.id, otherCamera.selectedFilm?.id)
        XCTAssertEqual(restoredOther.selectedProfileOverride?.id, "kodak-tri-x-app-formula")
        XCTAssertEqual(restoredOther.baseShutter, otherCamera.baseShutter, accuracy: 1e-9)
        XCTAssertEqual(restoredOther.ndStep, otherCamera.ndStep)
        XCTAssertEqual(restoredOther.scaleMode, .fullStop)
        XCTAssertEqual(restoredOther.cameraDisplayName, otherCamera.cameraDisplayName)
    }

    func testResetLeavesRunningTimerUnchanged() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let timerManager = RuntimeBackedTimerManaging(dateProvider: { now })
        let viewModel = makeViewModel(sessionStore: InMemorySessionStore(), timerManager: timerManager)
        try configureEveryResettableValue(of: viewModel)
        viewModel.startTargetShutterTimer()
        let before = timerManager.timers
        XCTAssertEqual(before.count, 1)
        XCTAssertEqual(before.first?.status, .running)

        viewModel.resetFilmModeWorkingContext()

        XCTAssertNil(viewModel.targetShutterSeconds, "The reset ran.")
        XCTAssertEqual(timerManager.timers, before)
    }

    /// Moves every value Reset clears off its default on the active camera.
    private func configureEveryResettableValue(of viewModel: ExposureCalculatorViewModel) throws {
        let triX = try XCTUnwrap(
            viewModel.availablePresetFilms.first { $0.canonicalStockName == "Tri-X 400" }
        )
        viewModel.selectPresetFilm(triX)
        viewModel.selectProfileVariant(profileID: "kodak-tri-x-app-formula")
        viewModel.scaleMode = .fullStop
        viewModel.baseShutter = 1.0 / 8.0
        viewModel.ndStop = 6
        viewModel.setTargetShutter(60)
    }
}

/// Schema-version-aware in-memory session store. Mirrors the
/// `UserDefaultsCameraSlotSessionStore` semantics so the
/// load path under test rejects unknown schema versions even in
/// tests.
private final class InMemorySessionStore: CameraSlotSessionPersistenceStoring {
    /// Managed camera list, kept as the schema-checked payload the
    /// production store would return.
    var managedList: ManagedCameraListLoadResult = .absent

    func loadManagedList() -> ManagedCameraListLoadResult {
        managedList
    }

    func saveManagedList(_ snapshot: PersistentManagedCameraListSnapshot) {
        managedList = .loaded(snapshot)
    }

    /// The calculator state the managed list persisted for `id`.
    func persistedCalculator(of id: CameraSlotID) -> PersistentCameraSlotCalculatorSnapshot? {
        guard case let .loaded(snapshot) = managedList else { return nil }
        return snapshot.cameras.first { $0.idRaw == id.rawValue }?.calculator
    }

    private var stored: PersistentCameraSlotSessionSnapshot?

    func loadSnapshot() -> PersistentCameraSlotSessionSnapshot? {
        guard let snapshot = stored,
              snapshot.schemaVersion == PersistentCameraSlotSessionSnapshot.currentSchemaVersion else {
            return nil
        }
        return snapshot
    }

    func saveSnapshot(_ snapshot: PersistentCameraSlotSessionSnapshot) {
        stored = snapshot
    }

    func clearSnapshot() {
        stored = nil
    }
}

private final class InMemoryContextStore: ExposureCalculatorContextStoring {
    private var stored: PersistentCalculatorContextSnapshot?

    func loadSnapshot() -> PersistentCalculatorContextSnapshot? {
        stored
    }

    func saveSnapshot(_ snapshot: PersistentCalculatorContextSnapshot) {
        stored = snapshot
    }

    func clearSnapshot() {
        stored = nil
    }
}
