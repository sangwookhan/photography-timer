// Copyright © 2026 Sangwook Han
// SPDX-License-Identifier: Apache-2.0

import XCTest
import PTimerCore
@testable import PTimerKit

/// ND off (FILTER-ND-OFF-001…010, SHELL-064): the result, Total, timer
/// and record leave the ND wheels out while the wheels keep their
/// selections; every input but Start turns ND on again.
@MainActor
final class NDOffTests: XCTestCase {
    private struct Fixture: Decodable {
        struct Case: Decodable {
            let description: String
            let baseShutterSeconds: Double
            let wheelStops: [Double]
            let auxiliaryStops: [Double]
            let canTurnOff: Bool
            let expectedOffSeconds: Double?
            let expectedOffNotation: String?
            let expectedOffTotalStopsText: String?
            let tolerance: Double
        }

        let cases: [Case]
    }

    private struct Scene {
        let viewModel: ExposureCalculatorViewModel
        let inventory: FilterInventoryModel
    }

    private let thirtieth = 1.0 / 30.0

    // MARK: S1 — shared examples

    func testNDOffMatchesSharedExamples() throws {
        let url = SharedFixtureLocator.fixturesRoot().appendingPathComponent("nd-off-golden.json")
        let fixture = try JSONDecoder().decode(Fixture.self, from: Data(contentsOf: url))
        XCTAssertEqual(fixture.cases.count, 6)

        for example in fixture.cases {
            let viewModel = try makeScene(
                base: example.baseShutterSeconds, wheels: example.wheelStops, auxiliary: example.auxiliaryStops
            ).viewModel
            let slotID = try XCTUnwrap(viewModel.activeCameraSlotID)
            let onSeconds = try seconds(viewModel)
            let onTotal = viewModel.ndStackTotalDisplayState
            let onPageNDStep = viewModel.cameraSlotPageState(for: slotID).ndStep

            XCTAssertEqual(viewModel.canTurnNDOff, example.canTurnOff, example.description)
            XCTAssertEqual(viewModel.cameraSlotPageState(for: slotID).canTurnNDOff, example.canTurnOff, example.description)
            XCTAssertFalse(viewModel.cameraSlotPageState(for: slotID).isNDOffShown, example.description)

            viewModel.toggleNDOff()

            guard example.canTurnOff else {
                XCTAssertFalse(viewModel.isNDOffApplied, example.description)
                XCTAssertEqual(try seconds(viewModel), onSeconds, example.description)
                continue
            }
            let expectedSeconds = try XCTUnwrap(example.expectedOffSeconds)
            let zeroWheels = try makeScene(
                base: example.baseShutterSeconds,
                wheels: example.wheelStops.map { _ in 0 },
                auxiliary: example.auxiliaryStops
            ).viewModel

            XCTAssertTrue(viewModel.isNDOffApplied, example.description)
            XCTAssertTrue(viewModel.cameraSlotPageState(for: slotID).isNDOffShown, example.description)
            let offSeconds = try seconds(viewModel)
            XCTAssertEqual(offSeconds, expectedSeconds, accuracy: example.tolerance, example.description)
            XCTAssertEqual(offSeconds, try seconds(zeroWheels), accuracy: 1e-12, example.description)
            XCTAssertEqual(ExposureTimeNotation(seconds: offSeconds).fullText, example.expectedOffNotation, example.description)
            XCTAssertEqual(wheelStops(viewModel), example.wheelStops, "The wheels keep their selections: \(example.description)")
            XCTAssertEqual(viewModel.cameraSlotPageState(for: slotID).ndStep, onPageNDStep, example.description)
            XCTAssertEqual(viewModel.ndStackTotalDisplayState.totalStopsText, example.expectedOffTotalStopsText, example.description)
            XCTAssertFalse(viewModel.ndStackTotalDisplayState.isAtMaximum, example.description)

            viewModel.toggleNDOff()
            XCTAssertFalse(viewModel.isNDOffApplied, example.description)
            XCTAssertEqual(try seconds(viewModel), onSeconds, example.description)
            XCTAssertEqual(viewModel.ndStackTotalDisplayState, onTotal, example.description)
        }

        let atLimit = try XCTUnwrap(fixture.cases.last)
        let limited = try makeScene(
            base: atLimit.baseShutterSeconds, wheels: atLimit.wheelStops, auxiliary: atLimit.auxiliaryStops
        ).viewModel
        XCTAssertTrue(limited.ndStackTotalDisplayState.isAtMaximum, "The last example sits on the 30-stop limit while ND is on.")
    }

    // MARK: S2 — record

    func testTimerStartedWithNDOffRecordsAuxiliaryOnly() throws {
        let viewModel = try makeScene(base: thirtieth, wheels: [10, 6], auxiliary: [2.5]).viewModel
        let onSeconds = try seconds(viewModel)

        viewModel.toggleNDOff()
        viewModel.startTimer()

        let timer = try XCTUnwrap(viewModel.timers.first)
        XCTAssertEqual(try XCTUnwrap(timer.ndStops), 2.5, accuracy: 1e-9)
        XCTAssertEqual(timer.duration, thirtieth * pow(2, 2.5), accuracy: 1e-9)
        XCTAssertEqual(timer.filterReferenceText, "Kit: Red 1 2.5 stops", "The reference names the auxiliary filter and no ND wheel.")
        XCTAssertEqual(timer.filterSummary?.count, 1)

        viewModel.toggleNDOff()
        XCTAssertFalse(viewModel.isNDOffApplied)
        XCTAssertEqual(try seconds(viewModel), onSeconds)
        let later = try XCTUnwrap(viewModel.timers.first)
        XCTAssertEqual(later.ndStops, timer.ndStops)
        XCTAssertEqual(later.duration, timer.duration)
        XCTAssertEqual(later.filterReferenceText, timer.filterReferenceText)
    }

    /// A film timer started from the Adjusted Shutter row names its
    /// source by whether ND contributed to its record.
    func testFilmTimerSourceLabelTellsWhetherNDContributed() throws {
        let viewModel = try makeScene(base: 1, wheels: [10, 6], auxiliary: [2.5]).viewModel
        viewModel.selectPresetFilm(try XCTUnwrap(viewModel.availablePresetFilms.first { $0.canonicalStockName == "Tri-X 400" }))

        viewModel.startFilmAdjustedShutterTimer()
        let withND = try XCTUnwrap(viewModel.timers.first)
        viewModel.toggleNDOff()
        viewModel.startFilmAdjustedShutterTimer()
        let withoutND = try XCTUnwrap(viewModel.timers.first { $0.id != withND.id })

        XCTAssertEqual(TimerCardIdentityPresenter.sourceLabel(for: withND), "Adjusted Exposure")
        XCTAssertEqual(TimerCardIdentityPresenter.sourceLabel(for: withoutND), "Exposure without ND")
    }

    // MARK: S3 — film

    func testNDOffFilmMatchesZeroNDWheels() throws {
        let viewModel = try makeScene(base: 1, wheels: [10, 6], auxiliary: [2.5]).viewModel
        let zeroWheels = try makeScene(base: 1, wheels: [0, 0], auxiliary: [2.5]).viewModel
        for model in [viewModel, zeroWheels] {
            let film = try XCTUnwrap(model.availablePresetFilms.first { $0.canonicalStockName == "Tri-X 400" })
            model.selectPresetFilm(film)
            model.setTargetShutter(60)
        }

        viewModel.toggleNDOff()

        let off = try XCTUnwrap(viewModel.filmModeExposureResultState)
        let reference = try XCTUnwrap(zeroWheels.filmModeExposureResultState)
        let corrected = try XCTUnwrap(off.correctedExposure.correctedExposureSeconds)
        // Everything but the wording of the Adjusted Shutter timer
        // button, which names the row (FILTER-ND-OFF-005).
        XCTAssertEqual(off.adjustedShutterSeconds, reference.adjustedShutterSeconds)
        XCTAssertEqual(off.adjustedShutterAction.targetSeconds, reference.adjustedShutterAction.targetSeconds)
        XCTAssertEqual(off.adjustedShutterAction.canStartTimer, reference.adjustedShutterAction.canStartTimer)
        XCTAssertEqual(off.reciprocityState, reference.reciprocityState)
        XCTAssertEqual(off.correctedExposure, reference.correctedExposure, "Reciprocity and Corrected Exposure equal the zero-wheel result.")
        XCTAssertEqual(off.correctedExposureAction, reference.correctedExposureAction)
        XCTAssertEqual(off.adjustedShutterSeconds, pow(2, 2.5), accuracy: 1e-9)
        XCTAssertGreaterThan(corrected, off.adjustedShutterSeconds, "The film applies a numeric correction here.")
        XCTAssertEqual(viewModel.targetShutterDisplayState, zeroWheels.targetShutterDisplayState)

        viewModel.startFilmCorrectedExposureTimer()

        let timer = try XCTUnwrap(viewModel.timers.first)
        XCTAssertEqual(timer.duration, corrected, accuracy: 1e-9)
        XCTAssertEqual(try XCTUnwrap(timer.adjustedShutterSeconds), pow(2, 2.5), accuracy: 1e-9)
        XCTAssertEqual(try XCTUnwrap(timer.ndStops), 2.5, accuracy: 1e-9)
    }

    // MARK: S4 — per camera, not persisted

    func testNDOffIsPerCameraAndNotPersisted() throws {
        let contextStore = InMemoryNDOffContextStore()
        let sessionStore = InMemoryCameraListSessionStore()
        let scene = try makeScene(
            base: thirtieth, wheels: [10, 6], auxiliary: [2.5], contextStore: contextStore, sessionStore: sessionStore
        )
        let viewModel = scene.viewModel
        let first = try XCTUnwrap(viewModel.activeCameraSlotID)
        let second = try XCTUnwrap(viewModel.addCamera())
        viewModel.selectCameraSlot(second)
        viewModel.baseShutter = 1
        viewModel.setNDFilterStep(NDStep(stops: 3), at: 0)
        viewModel.selectCameraSlot(first)

        viewModel.toggleNDOff()

        XCTAssertTrue(viewModel.cameraSlotPageState(for: first).isNDOffShown)
        let secondPage = viewModel.cameraSlotPageState(for: second)
        XCTAssertFalse(secondPage.isNDOffShown)
        XCTAssertFalse(secondPage.canTurnNDOff, "Only the active page carries the values.")
        guard case .success(let secondResult) = viewModel.calculationResult(forPage: secondPage) else {
            return XCTFail("Expected the second camera's result")
        }
        XCTAssertEqual(secondResult.resultShutterSeconds, 8, accuracy: 1e-9)

        let relaunched = ExposureCalculatorViewModel(
            calculator: ExposureCalculator(),
            timerManager: FakeTimerManaging(),
            contextPersistenceStore: contextStore,
            cameraSlotSessionPersistenceStore: sessionStore,
            filterInventoryModel: scene.inventory
        )
        XCTAssertEqual(relaunched.activeCameraSlotID, first)
        XCTAssertFalse(relaunched.isNDOffApplied)
        XCTAssertFalse(relaunched.cameraSlotPageState(for: first).isNDOffShown)
        XCTAssertFalse(relaunched.cameraSlotPageState(for: second).isNDOffShown)
        XCTAssertEqual(wheelStops(relaunched), [10, 6])
        XCTAssertEqual(try seconds(relaunched), thirtieth * pow(2, 18.5), accuracy: 1e-6)

        XCTAssertTrue(viewModel.isNDOffApplied)
        viewModel.selectCameraSlot(second)
        XCTAssertFalse(viewModel.isNDOffApplied)
        viewModel.selectCameraSlot(first)
        XCTAssertFalse(viewModel.isNDOffApplied, "Leaving the page turned ND on.")
        XCTAssertEqual(wheelStops(viewModel), [10, 6])
        XCTAssertEqual(try seconds(viewModel), thirtieth * pow(2, 18.5), accuracy: 1e-6)
    }

    // MARK: S5 — everything but Start turns ND on

    func testEverythingButStartTurnsNDOn() throws {
        var now = Date(timeIntervalSince1970: 100)
        let timerManager = RuntimeBackedTimerManaging(tickInterval: 60, dateProvider: { now })
        let viewModel = try makeScene(
            base: thirtieth, wheels: [10, 6], auxiliary: [2.5], timerManager: timerManager
        ).viewModel
        let onSeconds = try seconds(viewModel)

        // Counterexamples: Start, a timer finishing, Start again.
        viewModel.toggleNDOff()
        viewModel.startTimer()
        XCTAssertTrue(viewModel.isNDOffApplied)
        now = now.addingTimeInterval(5)
        viewModel.reconcileTimersAfterAppBecomesActive()
        XCTAssertEqual(viewModel.timers.first?.status, .completed)
        XCTAssertTrue(viewModel.isNDOffApplied, "A timer finishing is not an operation.")
        viewModel.startTimer()
        XCTAssertTrue(viewModel.isNDOffApplied)
        XCTAssertEqual(viewModel.timers.count, 2)
        for timer in viewModel.timers {
            XCTAssertEqual(try XCTUnwrap(timer.ndStops), 2.5, accuracy: 1e-9)
        }

        // A wheel's first touch only turns ND on.
        viewModel.filterWheelDidSelect(
            .standard(NDStep(stops: 8)), wheelID: viewModel.ndFilterWheelIDs[0], generation: viewModel.ndWheelGeneration
        )
        XCTAssertFalse(viewModel.isNDOffApplied)
        XCTAssertEqual(wheelStops(viewModel), [10, 6])
        XCTAssertEqual(try seconds(viewModel), onSeconds)

        // Base Shutter: turned on, then handled as usual.
        viewModel.toggleNDOff()
        viewModel.baseShutter = 1.0 / 15.0
        XCTAssertFalse(viewModel.isNDOffApplied)
        XCTAssertEqual(try seconds(viewModel), pow(2, 18.5) / 15, accuracy: 1e-6)
        viewModel.baseShutter = thirtieth

        // Adding a wheel returns the result to its value with ND on.
        viewModel.toggleNDOff()
        viewModel.addFilterWheel()
        XCTAssertFalse(viewModel.isNDOffApplied)
        XCTAssertEqual(wheelStops(viewModel), [10, 6, 0])
        XCTAssertEqual(try seconds(viewModel), onSeconds)

        // Starting a timer again from its record is a timer-list
        // operation, not Start: it turns ND on.
        viewModel.toggleNDOff()
        viewModel.cloneTimer(from: try XCTUnwrap(viewModel.timers.first))
        XCTAssertFalse(viewModel.isNDOffApplied)

        // An edit on another screen turns ND on too.
        viewModel.toggleNDOff()
        viewModel.deleteCustomFilm(id: "none")
        XCTAssertFalse(viewModel.isNDOffApplied)
        viewModel.toggleNDOff()
        viewModel.renameFilterSet(id: try XCTUnwrap(viewModel.filterInventory.filterSets.first?.id), name: "Renamed")
        XCTAssertFalse(viewModel.isNDOffApplied)
        XCTAssertEqual(try seconds(viewModel), onSeconds)
    }

    // MARK: S6 — preview

    func testNDOffPreviewShowsOppositeAndYieldsToOtherInput() throws {
        let viewModel = try makeScene(base: thirtieth, wheels: [10, 6], auxiliary: [2.5]).viewModel
        let onSeconds = try seconds(viewModel)
        let offSeconds = thirtieth * pow(2, 2.5)

        // On: the preview shows off; cancelling restores.
        viewModel.beginNDOffPreview()
        XCTAssertTrue(viewModel.isNDOffShown)
        XCTAssertFalse(viewModel.isNDOffApplied)
        XCTAssertEqual(try seconds(viewModel), offSeconds, accuracy: 1e-9)
        XCTAssertEqual(viewModel.ndStackTotalDisplayState.totalStopsText, "2.5")
        viewModel.cancelNDOffPreview()
        XCTAssertFalse(viewModel.isNDOffShown)
        XCTAssertEqual(try seconds(viewModel), onSeconds)
        XCTAssertEqual(viewModel.ndStackTotalDisplayState.totalStopsText, "18.5")

        // Off: the preview shows on.
        viewModel.toggleNDOff()
        viewModel.beginNDOffPreview()
        XCTAssertFalse(viewModel.isNDOffShown)
        XCTAssertTrue(viewModel.isNDOffApplied)
        XCTAssertEqual(try seconds(viewModel), onSeconds)

        // Start ends the preview and uses the applied state.
        viewModel.startTimer()
        XCTAssertFalse(viewModel.isNDOffPreviewing)
        XCTAssertTrue(viewModel.isNDOffApplied)
        viewModel.toggleNDOff()
        XCTAssertTrue(viewModel.isNDOffApplied, "Releasing the label after Start interrupted it changes nothing.")
        let timer = try XCTUnwrap(viewModel.timers.first)
        XCTAssertEqual(timer.duration, offSeconds, accuracy: 1e-9)
        XCTAssertEqual(try XCTUnwrap(timer.ndStops), 2.5, accuracy: 1e-9)

        // Any other input ends the preview and turns ND on.
        viewModel.beginNDOffPreview()
        viewModel.resetFilmModeWorkingContext()
        XCTAssertFalse(viewModel.isNDOffPreviewing)
        XCTAssertFalse(viewModel.isNDOffApplied)

        // A preview ends Required ND guidance.
        let guided = try makeScene(base: 1, wheels: [10, 6], auxiliary: [2.5]).viewModel
        guided.setTargetShutter(1024)
        guided.beginBaseShutterInteraction()
        guided.updateLiveBaseShutter(2)
        guided.beginNDOffPreview()
        XCTAssertFalse(guided.isNDOffShown, "The label waits for the Base Shutter wheel.")
        guided.finishBaseShutterInteraction()
        XCTAssertNotEqual(guided.requiredNDGuidancePhase, .ordinary)
        guided.beginNDOffPreview()
        XCTAssertEqual(guided.requiredNDGuidancePhase, .ordinary)
        XCTAssertTrue(guided.isNDOffShown)
    }

    /// A wheel that is still settling keeps its value: the label does
    /// not respond until the wheel stops (FILTER-ND-OFF-002).
    func testNDOffWaitsForMovingWheel() async throws {
        let viewModel = try makeScene(base: thirtieth, wheels: [10, 6], auxiliary: [2.5]).viewModel
        // Setting the scene's wheels starts their reshaping window.
        for _ in 0..<40 where !viewModel.isNDWheelInteractionQuiet {
            try await Task.sleep(nanoseconds: 50_000_000)
        }
        let wheelID = viewModel.ndFilterWheelIDs[0]
        viewModel.filterWheelDidObserveRow(.standard(NDStep(stops: 9)), wheelID: wheelID, generation: viewModel.ndWheelGeneration)

        viewModel.beginNDOffPreview()
        viewModel.toggleNDOff()
        XCTAssertFalse(viewModel.isNDOffShown)

        viewModel.filterWheelDidSelect(.standard(NDStep(stops: 9)), wheelID: wheelID, generation: viewModel.ndWheelGeneration)
        XCTAssertEqual(viewModel.ndFilterSteps.map(\.stops), [9, 6])
    }

    func testNDOffPressBegunWhileWheelMovesChangesNothing() throws {
        let viewModel = try makeScene(base: thirtieth, wheels: [10, 6], auxiliary: [2.5]).viewModel
        viewModel.beginBaseShutterInteraction()
        viewModel.beginNDOffPreview()
        viewModel.finishBaseShutterInteraction()
        viewModel.toggleNDOff()
        XCTAssertFalse(viewModel.isNDOffApplied)

        viewModel.beginNDOffPreview()
        viewModel.toggleNDOff()
        XCTAssertTrue(viewModel.isNDOffApplied, "The next press works as usual.")
    }

    // MARK: V1 — wording

    func testAdjustedShutterWordingFollowsShownNDState() throws {
        let viewModel = try makeScene(base: thirtieth, wheels: [10, 6], auxiliary: [2.5]).viewModel
        let slotID = try XCTUnwrap(viewModel.activeCameraSlotID)
        viewModel.setTargetShutter(60)
        func label() -> AdjustedShutterLabelState { viewModel.cameraSlotPageState(for: slotID).adjustedShutterLabel }
        func comparisonName() -> String? {
            guard case .available(let state) = viewModel.targetShutterDisplayState else { return nil }
            return state.comparison?.label
        }
        let on = AdjustedShutterLabelState(isNDOffShown: false, isPressable: true)
        let off = AdjustedShutterLabelState(isNDOffShown: true, isPressable: true)
        XCTAssertEqual([on.rowTitle, on.name, on.accessibilityValue], ["Adjusted\nShutter", "Adjusted Shutter", "ND on"])
        XCTAssertEqual([off.rowTitle, off.name, off.accessibilityValue], ["Shutter\nwithout ND", "Shutter without ND", "ND off"])

        // On, previewing, off: the row, the Target comparison and the
        // text for assistive technology change together.
        XCTAssertEqual(label(), on)
        XCTAssertEqual(comparisonName(), "Adjusted Shutter")
        viewModel.beginNDOffPreview()
        XCTAssertEqual(label(), off)
        XCTAssertEqual(comparisonName(), "Shutter without ND")
        viewModel.cancelNDOffPreview()
        XCTAssertEqual(label(), on)
        viewModel.toggleNDOff()
        XCTAssertEqual(label(), off)
        XCTAssertEqual(comparisonName(), "Shutter without ND")

        // The same switch through assistive technology turns ND on.
        viewModel.toggleNDOff()
        XCTAssertEqual(label(), on)
        XCTAssertEqual(comparisonName(), "Adjusted Shutter")

        // Film: the Adjusted Shutter row's timer button follows.
        viewModel.selectPresetFilm(try XCTUnwrap(viewModel.availablePresetFilms.first { $0.canonicalStockName == "Tri-X 400" }))
        XCTAssertEqual(viewModel.filmModeExposureResultState?.adjustedShutterAction.accessibilityLabel, "Start timer from adjusted shutter")
        viewModel.toggleNDOff()
        XCTAssertEqual(viewModel.filmModeExposureResultState?.adjustedShutterAction.accessibilityLabel, "Start timer from shutter without ND")

        // ND wheels summing to zero: plain text, ordinary wording.
        let zero = try makeScene(base: thirtieth, wheels: [0], auxiliary: [2.5]).viewModel
        let zeroLabel = zero.cameraSlotPageState(for: try XCTUnwrap(zero.activeCameraSlotID)).adjustedShutterLabel
        XCTAssertEqual(zeroLabel, AdjustedShutterLabelState(isNDOffShown: false, isPressable: false))

        // Korean, from the app's string catalog.
        let catalog = SharedFixtureLocator.fixturesRoot()
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("ios/PTimer/Resources/Localizable.xcstrings")
        let strings = try XCTUnwrap(
            (JSONSerialization.jsonObject(with: Data(contentsOf: catalog)) as? [String: Any])?["strings"] as? [String: Any]
        )
        func korean(_ key: String) -> String? {
            (((strings[key] as? [String: Any])?["localizations"] as? [String: Any])?["ko"] as? [String: Any])
                .flatMap { ($0["stringUnit"] as? [String: Any])?["value"] as? String }
        }
        XCTAssertEqual([on.rowTitle, on.name].map(korean), ["ND 적용 셔터", "ND 적용 셔터"])
        XCTAssertEqual([off.rowTitle, off.name].map(korean), ["ND 제외 셔터", "ND 제외 셔터"])
    }

    // MARK: V5 — Shooting Filters

    func testShutterWithoutNDFollowsWorkingSelection() throws {
        let scene = try makeScene(base: thirtieth, wheels: [10, 6], auxiliary: [2.5])
        let viewModel = scene.viewModel
        viewModel.selectPresetFilm(try XCTUnwrap(viewModel.availablePresetFilms.first { $0.canonicalStockName == "Tri-X 400" }))
        let working = viewModel.mountedAuxiliaryFilters.map(\.mount)
        XCTAssertEqual(working.count, 1)

        // It follows the working selection, whatever is committed, and
        // is the value before reciprocity even with a film.
        XCTAssertEqual(viewModel.shutterWithoutND(mounts: [])?.fullText, "1/30 (0.033s)")
        XCTAssertEqual(viewModel.shutterWithoutND(mounts: working)?.fullText, "1/5 (0.189s)")

        // Main's row of that name shows the same value.
        viewModel.toggleNDOff()
        XCTAssertEqual(
            viewModel.filmModeExposureResultState.map { ExposureTimeNotation(seconds: $0.adjustedShutterSeconds).fullText },
            "1/5 (0.189s)"
        )
        XCTAssertEqual(viewModel.shutterWithoutND(mounts: working)?.fullText, "1/5 (0.189s)", "It does not depend on the ND state.")
    }

    // MARK: - Helpers

    private func makeScene(
        base: Double,
        wheels: [Double],
        auxiliary: [Double],
        timerManager: (any TimerManaging)? = nil,
        contextStore: ExposureCalculatorContextStoring = NoOpCalculatorContextStore(),
        sessionStore: CameraSlotSessionPersistenceStoring = NoOpCameraSlotSessionPersistenceStore()
    ) throws -> Scene {
        let inventory = FilterInventoryModel()
        let set = try XCTUnwrap(inventory.createFilterSet(name: "Kit", color: .red))
        let auxiliaryItems = auxiliary.enumerated().map { index, stops in
            stops > 0
                ? FilterItem(name: "Red \(index + 1)", behavior: .color(FilterExposureLoss(stops: stops), .red))
                : FilterItem(name: "GND \(index + 1)", behavior: .gnd(FilterRegisteredValue(value: 2, unit: .stops)))
        }
        // The Standard ladder holds whole stops; a non-whole wheel is a
        // Filter Set ND item.
        let wheelItems = wheels.map { stops in
            stops == stops.rounded()
                ? nil
                : FilterItem(name: "ND \(stops)", behavior: .fixed(FilterRegisteredValue(value: stops, unit: .stops)))
        }
        for item in auxiliaryItems + wheelItems.compactMap({ $0 }) {
            inventory.addItem(item, to: set.id)
        }
        let viewModel = ExposureCalculatorViewModel(
            calculator: ExposureCalculator(),
            timerManager: timerManager ?? FakeTimerManaging(),
            contextPersistenceStore: contextStore,
            cameraSlotSessionPersistenceStore: sessionStore,
            filterInventoryModel: inventory
        )
        viewModel.assignAllFilterSetsAsCandidates()
        viewModel.baseShutter = base
        for (index, stops) in wheels.enumerated() {
            if let item = wheelItems[index] {
                viewModel.selectFilterSource(.filterSet(set.id))
                viewModel.addFilterWheel()
                viewModel.setWheelSelection(.item(FilterRowSelection(itemID: item.id, choice: .fixed)), at: index)
            } else {
                if index > 0 {
                    viewModel.selectFilterSource(.standard)
                    viewModel.addFilterWheel()
                }
                viewModel.setNDFilterStep(NDStep(stops: stops), at: index)
            }
        }
        XCTAssertNil(viewModel.applyMounts(auxiliaryItems.map { .mount($0, in: set) }))
        XCTAssertEqual(wheelStops(viewModel), wheels)
        XCTAssertFalse(viewModel.isNDOffApplied)
        return Scene(viewModel: viewModel, inventory: inventory)
    }

    private func wheelStops(_ viewModel: ExposureCalculatorViewModel) -> [Double] {
        viewModel.filterRows.map(\.contributionStops)
    }

    private func seconds(
        _ viewModel: ExposureCalculatorViewModel,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws -> Double {
        guard case .success(let result) = viewModel.calculationResult else {
            XCTFail("Expected a successful calculation result", file: file, line: line)
            throw CocoaError(.featureUnsupported)
        }
        return result.resultShutterSeconds
    }
}

private final class InMemoryNDOffContextStore: ExposureCalculatorContextStoring {
    private var snapshot: PersistentCalculatorContextSnapshot?

    func loadSnapshot() -> PersistentCalculatorContextSnapshot? { snapshot }

    func saveSnapshot(_ snapshot: PersistentCalculatorContextSnapshot) { self.snapshot = snapshot }

    func clearSnapshot() { snapshot = nil }
}
