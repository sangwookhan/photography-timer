// Copyright © 2026 Sangwook Han
// SPDX-License-Identifier: Apache-2.0

import PTimerCore
import XCTest
@testable import PTimerKit

/// One exposure time notation on every timer surface (PTIMER-256), and a
/// time left that stays outside it (EXPOSURE-066).
final class TimerExposureTimeNotationTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_000)

    // MARK: Exposure time

    @MainActor
    func testTimerSurfacesUseOneNotation() throws {
        for (seconds, short, full) in [(0.0687, "1/15", "1/15 (0.069s)"), (200, "03:20", "03:20 (200s)")] {
            let item = timer(duration: seconds, base: 1.0 / 30, adjusted: seconds)
            let snapshot = snapshot(item)

            let large = try XCTUnwrap(snapshot.sections.first?.items.first)
            XCTAssertEqual(large.exposureSourceLabel, "Reciprocity")
            XCTAssertEqual(large.exposureNotation?.fullText, full)
            XCTAssertEqual(large.contextText, "Base 1/30 · 3 stops · Adj \(short)")
            XCTAssertEqual(snapshot.compactItems.first?.secondaryTotalText, short)

            let target = try XCTUnwrap(lockScreenTarget(item))
            XCTAssertEqual(target.timerName, "T-MAX 100")
            XCTAssertEqual(target.exposureSeconds, seconds)
        }
    }

    /// The name keeps the shape it has in a saved timer, less its time.
    @MainActor
    func testLockScreenNameLeavesTimeToItsOwnField() throws {
        let cases: [(ExposureTimerSource?, String?, String?, String)] = [
            (.filmCorrectedExposure, "T-MAX 100", nil, "T-MAX 100"),
            (.filmCorrectedExposure, "T-MAX 100", "App formula", "T-MAX 100 · App formula"),
            (.filmCorrectedExposure, nil, nil, "Timer"),
            (.filmAdjustedShutter, "T-MAX 100", nil, "Timer"),
            (.digitalResult, nil, nil, "Timer"),
            (.targetShutter, "T-MAX 100", nil, "T-MAX 100 · Target"),
            (.targetShutter, nil, nil, "Target"),
            (nil, nil, nil, "Timer - 8s"),
        ]
        for (source, film, model, name) in cases {
            let item = timer(name: "Timer - 8s", duration: 8, source: source, film: film, model: model)
            let target = try XCTUnwrap(lockScreenTarget(item))
            XCTAssertEqual(target.timerName, name)
            XCTAssertEqual(target.exposureSeconds, source == nil ? nil : 8)
        }
    }

    func testLockScreenTargetFromEarlierVersionDecodesWithoutTime() throws {
        let json = """
        {"timerID": "00000000-0000-0000-0000-000000000001", "timerName": "Timer - 8s", "endDate": 0}
        """
        let target = try JSONDecoder().decode(ScheduledTimerTarget.self, from: Data(json.utf8))
        XCTAssertEqual(target.timerName, "Timer - 8s")
        XCTAssertNil(target.exposureSeconds)
    }

    func testTargetShutterUsesFullNotation() throws {
        guard case .available(let card) = TargetShutterPresenter.makeDisplayState(
            targetSeconds: 200,
            comparisonSource: .unavailable
        ) else { return XCTFail("A set target must be available") }
        XCTAssertEqual(card.targetNotation.fullText, "03:20 (200s)")

        var sheet = TargetShutterInputState.initial(seedSeconds: 200, quickPresets: [])
        XCTAssertEqual(sheet.displayNotation.fullText, "03:20 (200s)")
        sheet.applyLiveFine(hours: 0, minutes: 0, seconds: 0)
        XCTAssertEqual(sheet.displayNotation.fullText, "0s", "Zero on the wheels is a value")
    }

    // MARK: Saved timers

    @MainActor
    func testEarlierSavedTimersKeepTextAndShowNewNotation() throws {
        let film = "00000000-0000-0000-0000-000000000001"
        let nameOnly = "00000000-0000-0000-0000-000000000002"
        let saved = """
        {"nextTimerOrder": 3, "timers": [
          {"id": "\(film)", "order": 1, "name": "T-MAX 100 - 200s",
           "basisSummary": "Base 1/30s · 3 stops · Adjusted 0.267s · T-MAX 100 · Corrected 200s",
           "filmDisplayName": "T-MAX 100", "exposureSourceRaw": "\(ExposureTimerSource.filmCorrectedExposure.rawValue)",
           "ndStops": 3, "baseShutterSeconds": 0.03333333333333333, "adjustedShutterSeconds": 0.26666666666666666},
          {"id": "\(nameOnly)", "order": 2, "name": "Timer - 200s", "basisSummary": "Manual timer"}
        ]}
        """
        let store = SavedMetadataStore(
            initial: try JSONDecoder().decode(PersistentTimerMetadataCollection.self, from: Data(saved.utf8))
        )
        let start = now
        let manager = RuntimeBackedTimerManaging(tickInterval: 60, dateProvider: { start })
        for id in [film, nameOnly] {
            _ = manager.start(id: try XCTUnwrap(UUID(uuidString: id)), duration: 200)
        }
        let model = TimerWorkspaceModel(
            timerManager: manager,
            metadataPersistenceStore: store,
            defaultName: TimerStartComposer.defaultName(seconds:)
        )
        _ = model.startTimer(duration: 8, name: "New", basisSummary: "")

        // Saved again with a new timer beside them: every byte they had stays.
        let resaved = try XCTUnwrap(store.saved.last)
        for original in try XCTUnwrap(store.loadSnapshot()).timers {
            let copy = try XCTUnwrap(resaved.timers.first { $0.id == original.id })
            XCTAssertEqual(try sortedJSON(copy), try sortedJSON(original))
        }

        let items = snapshot(of: model.timers).sections.flatMap(\.items)
        let filmItem = try XCTUnwrap(items.first { $0.id.uuidString == film })
        XCTAssertEqual(filmItem.title, "T-MAX 100")
        XCTAssertEqual(filmItem.exposureNotation?.fullText, "03:20 (200s)")
        XCTAssertEqual(filmItem.contextText, "Base 1/30 · 3 stops · Adj 1/4")
        let filmTimer = try XCTUnwrap(model.timers.first { $0.id.uuidString == film })
        XCTAssertEqual(lockScreenTarget(filmTimer)?.timerName, "T-MAX 100")
        XCTAssertEqual(lockScreenTarget(filmTimer)?.exposureSeconds, 200)

        // Only the saved name holds this one's time, so it shows once.
        let nameOnlyItem = try XCTUnwrap(items.first { $0.id.uuidString == nameOnly })
        XCTAssertEqual(nameOnlyItem.title, "Timer - 200s")
        XCTAssertNil(nameOnlyItem.exposureSourceLabel)
        XCTAssertNil(nameOnlyItem.exposureNotation)
    }

    // MARK: Time left

    func testTimeLeftTextIsUnchanged() throws {
        let day: TimeInterval = 86_400
        // (time left, full-screen card, compact card)
        let cases: [(TimeInterval, String, String)] = [
            (0.069, "0.069s left", "0.1s"),
            (0.25, "0.25s left", "0.3s"),
            (9.64, "9.64s left", "9.6s"),
            (45, "45s left", "45s"),
            (200, "03:20 left", "03:20"),
            (100.617, "01:40.617 left", "01:40"),
            (3_661, "01:01:01 left", "1h 1m"),
            (4 * day + 6 * 3_600, "4d 06:00:00 left", "4d 6h"),
            (388 * day, "1y 23d 00:00:00 left", "1y 23d"),
        ]
        for (timeLeft, large, compact) in cases {
            let snapshot = snapshot(timer(duration: 400 * day, timeLeft: timeLeft))
            XCTAssertEqual(snapshot.sections.first?.items.first?.remainingText, large)
            XCTAssertEqual(snapshot.compactItems.first?.primaryRemainingText, compact)
        }

        let paused = snapshot(timer(duration: 200, timeLeft: 45, status: .paused))
        let pausedItem = try XCTUnwrap(paused.sections.first?.items.first)
        XCTAssertEqual(pausedItem.resumeCountdownText, "Resume in 2:00 · auto-cancel")
        XCTAssertEqual(
            pausedItem.resumeNoticeText,
            "Resume within 2:00 or this timer will be canceled."
        )

        let canceled = snapshot(timer(duration: 400, timeLeft: 200, status: .canceled))
        XCTAssertEqual(canceled.sections.first?.items.first?.remainingAtCancellationText, "03:20 left")
    }

    func testCompactCardDistinguishesMonthsFromMinutes() throws {
        let days60: TimeInterval = 60 * 86_400
        let running = try XCTUnwrap(snapshot(timer(duration: days60)).compactItems.first)
        XCTAssertEqual(running.secondaryTotalText, "≈2mo")
        XCTAssertEqual(running.primaryRemainingText, "2mo")

        // The time left on a canceled full-screen card uses the same units.
        let canceled = snapshot(timer(duration: days60, timeLeft: days60, status: .canceled))
        XCTAssertEqual(canceled.sections.first?.items.first?.remainingAtCancellationText, "2mo left")
    }

    // MARK: Basis line

    func testBasisLineKeepsSelectedBaseLabel() throws {
        // The ladder's 25s entry calculates as 23.8 s.
        let base = try XCTUnwrap(
            zip(ExposureScale.oneThirdStop.shutterSteps, ExposureScale.oneThirdStopShutterCameraLabels)
                .first { $0.1 == "25s" }?.0.seconds
        )
        let item = timer(duration: 600, base: base, adjusted: base * 8)
        XCTAssertEqual(
            snapshot(item).sections.first?.items.first?.contextText,
            "Base 25s · 3 stops · Adj 03:10"
        )
    }

    // MARK: New timers

    @MainActor
    func testNewTimerNameUsesFullNotation() throws {
        let viewModel = makeViewModel()
        viewModel.baseShutter = 25 * 8
        viewModel.ndStop = 0
        viewModel.startTimer()
        XCTAssertEqual(viewModel.timers.first?.name, "Timer - 03:20 (200s)")

        viewModel.selectPresetFilm(try tMax100())
        viewModel.startFilmAdjustedShutterTimer()
        XCTAssertEqual(viewModel.timers.first?.name, "Timer - 03:20 (200s)")

        viewModel.startTimer()
        let corrected = try XCTUnwrap(viewModel.timers.first)
        let duration = ExposureTimeNotation(seconds: corrected.duration).fullText
        XCTAssertEqual(corrected.name, "T-MAX 100 - \(duration)")
        XCTAssertEqual(
            corrected.basisSummary,
            "Base 03:20 · 0 stops · Adjusted 03:20 (200s) · T-MAX 100 · Corrected \(duration)"
        )

        viewModel.setTargetShutter(200)
        viewModel.startTargetShutterTimer()
        XCTAssertEqual(viewModel.timers.first?.name, "T-MAX 100 · Target - 03:20 (200s)")

        viewModel.startTimer(from: 0.0687)
        XCTAssertEqual(viewModel.timers.first?.name, "Timer - 1/15 (0.069s)")

        // Repeating a timer copies its saved name, whatever notation it holds.
        let earlier = timer(name: "T-MAX 100 - 0.069s", duration: 0.0687)
        let id = try XCTUnwrap(viewModel.cloneTimer(from: earlier))
        XCTAssertEqual(viewModel.timers.first { $0.id == id }?.name, "T-MAX 100 - 0.069s")
    }

    @MainActor
    func testSubsecondTimerKeepsPreciseDuration() throws {
        let viewModel = makeViewModel()
        viewModel.baseShutter = 1.0 / 125
        viewModel.ndStop = 3
        let result = try viewModel.calculationResult.get().resultShutterSeconds
        XCTAssertLessThan(result, 1)
        viewModel.startTimer()

        let started = try XCTUnwrap(viewModel.timers.first)
        XCTAssertEqual(started.duration, result)
        XCTAssertEqual(started.name, "Timer - \(ExposureTimeNotation(seconds: result).fullText)")
    }

    // MARK: Helpers

    @MainActor
    private func makeViewModel() -> ExposureCalculatorViewModel {
        let start = now
        return ExposureCalculatorViewModel(
            calculator: ExposureCalculator(),
            timerManager: RuntimeBackedTimerManaging(tickInterval: 60, dateProvider: { start })
        )
    }

    private func tMax100() throws -> FilmIdentity {
        try XCTUnwrap(LaunchPresetFilmCatalogV2.films.first { $0.canonicalStockName == "T-MAX 100" })
    }

    private func timer(
        name: String = "Timer - 8s",
        duration: TimeInterval,
        timeLeft: TimeInterval? = nil,
        status: TimerStatus = .running,
        source: ExposureTimerSource? = .filmCorrectedExposure,
        film: String? = "T-MAX 100",
        model: String? = nil,
        base: TimeInterval? = nil,
        adjusted: TimeInterval? = nil
    ) -> RunningTimerItem {
        let timeLeft = timeLeft ?? duration
        return RunningTimerItem(
            id: UUID(),
            order: 1,
            name: name,
            basisSummary: "",
            duration: duration,
            startDate: now.addingTimeInterval(timeLeft - duration),
            endDate: now.addingTimeInterval(timeLeft),
            pausedRemainingTime: status == .paused ? timeLeft : nil,
            pausedAt: status == .paused ? now : nil,
            status: status,
            referenceDate: now,
            filmDisplayName: film,
            exposureSource: source,
            selectedModelLabel: model,
            ndStops: base == nil ? nil : 3,
            baseShutterSeconds: base,
            adjustedShutterSeconds: adjusted,
            canceledRemainingTime: status == .canceled ? timeLeft : nil
        )
    }

    private func snapshot(_ timers: RunningTimerItem...) -> BottomSheetWorkspaceSnapshot {
        snapshot(of: timers)
    }

    private func snapshot(of timers: [RunningTimerItem]) -> BottomSheetWorkspaceSnapshot {
        BottomSheetWorkspaceSnapshot.make(
            from: timers,
            ndNotationMode: .stops,
            timeContext: { _ in nil },
            compactCompletedSupplementaryText: { _ in nil }
        )
    }

    @MainActor
    private func lockScreenTarget(_ timer: RunningTimerItem) -> ScheduledTimerTarget? {
        LockScreenTimerCoordinator.selectRepresentativeTarget(from: [timer])?.scheduledTargets.first
    }

    private func sortedJSON(_ snapshot: PersistentTimerMetadataSnapshot) throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return String(decoding: try encoder.encode(snapshot), as: UTF8.self)
    }
}

private final class SavedMetadataStore: TimerMetadataPersistenceStoring {
    private let initial: PersistentTimerMetadataCollection
    private(set) var saved: [PersistentTimerMetadataCollection] = []

    init(initial: PersistentTimerMetadataCollection) {
        self.initial = initial
    }

    func loadSnapshot() -> PersistentTimerMetadataCollection? { initial }
    func saveSnapshot(_ snapshot: PersistentTimerMetadataCollection) { saved.append(snapshot) }
    func clearSnapshot() {}
}
