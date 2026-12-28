// Copyright © 2026 Sangwook Han
// SPDX-License-Identifier: Apache-2.0

import XCTest
import PTimerKit
import PTimerCore

final class ExposureCalculatorViewModelFormatTests: XCTestCase {
    @MainActor
    func testCanStartTimerDependsOnValidCalculationInputs() {
        let viewModel = ExposureCalculatorViewModel(
            calculator: ExposureCalculator(),
            timerManager: FakeTimerManaging()
        )
        viewModel.scaleMode = .fullStop

        viewModel.baseShutter = 1.0 / 30.0
        viewModel.ndStop = 6
        XCTAssertTrue(viewModel.canStartTimer)
    }

    @MainActor
    func testFormatTimerClockUsesLeadingZeroMinutesAndSeconds() {
        let viewModel = ExposureCalculatorViewModel(
            calculator: ExposureCalculator(),
            timerManager: FakeTimerManaging()
        )
        viewModel.scaleMode = .fullStop

        XCTAssertEqual(ExposureTimeNotation.timeLeftText(seconds: 0), "0s")
        XCTAssertEqual(ExposureTimeNotation.timeLeftText(seconds: 5), "5s")
        XCTAssertEqual(ExposureTimeNotation.timeLeftText(seconds: 59), "59s")
        XCTAssertEqual(ExposureTimeNotation.timeLeftText(seconds: 60), "01:00")
        XCTAssertEqual(ExposureTimeNotation.timeLeftText(seconds: 65), "01:05")
        XCTAssertEqual(ExposureTimeNotation.timeLeftText(seconds: 3599), "59:59")
        XCTAssertEqual(ExposureTimeNotation.timeLeftText(seconds: 3600), "01:00:00")
        XCTAssertEqual(ExposureTimeNotation.timeLeftText(seconds: 90_000), "1d 01:00:00")
        XCTAssertEqual(ExposureTimeNotation.timeLeftText(seconds: 2_592_000), "1mo 00:00:00")
        XCTAssertEqual(ExposureTimeNotation.timeLeftText(seconds: 31_536_000), "1y 00:00:00")
    }

    @MainActor
    func testFormatTimerClockClampsSubsecondAndNegativeValuesToZero() {
        let viewModel = ExposureCalculatorViewModel(
            calculator: ExposureCalculator(),
            timerManager: FakeTimerManaging()
        )
        viewModel.scaleMode = .fullStop

        XCTAssertEqual(ExposureTimeNotation.timeLeftText(seconds: 0.9), "0.9s")
        XCTAssertEqual(ExposureTimeNotation.timeLeftText(seconds: -3), "0s")
    }

    @MainActor
    func testFormatDateTimeAndTimerContextSemanticsIncludeDate() {
        let currentDate = Date(timeIntervalSince1970: 100)
        let endDate = Date(timeIntervalSince1970: 9_060)
        let pausedDate = Date(timeIntervalSince1970: 8_940)
        let viewModel = ExposureCalculatorViewModel(
            calculator: ExposureCalculator(),
            timerManager: FakeTimerManaging()
        )
        viewModel.scaleMode = .fullStop

        let running = RunningTimerItem(
            id: UUID(),
            order: 1,
            name: "Timer 1",
            basisSummary: "Base 1/30s · 6 stops",
            duration: 120,
            startDate: Date(timeIntervalSince1970: 8_940),
            endDate: endDate,
            pausedRemainingTime: nil,
            pausedAt: nil,
            status: .running,
            referenceDate: currentDate
        )

        let paused = RunningTimerItem(
            id: UUID(),
            order: 2,
            name: "Timer 2",
            basisSummary: "Base 1/30s · 6 stops",
            duration: 120,
            startDate: Date(timeIntervalSince1970: 8_820),
            endDate: nil,
            pausedRemainingTime: 45,
            pausedAt: pausedDate,
            status: .paused,
            referenceDate: currentDate
        )

        let completed = RunningTimerItem(
            id: UUID(),
            order: 3,
            name: "Timer 3",
            basisSummary: "Base 1/30s · 6 stops",
            duration: 120,
            startDate: Date(timeIntervalSince1970: 8_700),
            endDate: pausedDate,
            pausedRemainingTime: nil,
            pausedAt: nil,
            status: .completed,
            referenceDate: currentDate
        )

        XCTAssertEqual(viewModel.timerTimeContext(for: running), "Ends \(viewModel.formatDateTime(endDate))")
        XCTAssertEqual(viewModel.timerTimeContext(for: paused), "Paused \(viewModel.formatDateTime(pausedDate))")
        XCTAssertEqual(
            viewModel.timerTimeContext(for: completed),
            "Completed \(viewModel.formatDateTime(pausedDate)) · just now"
        )
    }

    @MainActor
    func testNDStopSelectionUpdatesCalculationImmediately() throws {
        let viewModel = ExposureCalculatorViewModel(
            calculator: ExposureCalculator(),
            timerManager: FakeTimerManaging()
        )
        viewModel.scaleMode = .fullStop

        viewModel.baseShutter = 1.0 / 30.0
        viewModel.ndStop = 6

        guard case .success(let nd64Result) = viewModel.calculationResult else {
            return XCTFail("Expected valid result for 6-stop ND")
        }

        XCTAssertEqual(nd64Result.resultShutterSeconds, 2, accuracy: 0.0001)

        viewModel.ndStop = 10

        guard case .success(let nd1000Result) = viewModel.calculationResult else {
            return XCTFail("Expected valid result for 10-stop ND")
        }

        XCTAssertEqual(nd1000Result.resultShutterSeconds, 30, accuracy: 0.0001)
    }

    @MainActor
    func testLiveNDStopPreviewFeedsCalculationBeforeSettledSelection() throws {
        let viewModel = ExposureCalculatorViewModel(
            calculator: ExposureCalculator(),
            timerManager: FakeTimerManaging()
        )
        viewModel.scaleMode = .fullStop

        viewModel.baseShutter = 1.0 / 30.0
        viewModel.ndStop = 6
        viewModel.updateLiveNDStop(10)

        guard case .success(let result) = viewModel.calculationResult else {
            return XCTFail("Expected valid result for live 10-stop preview")
        }

        XCTAssertEqual(result.stop, 10)
        XCTAssertEqual(result.resultShutterSeconds, 30, accuracy: 0.0001)
    }

    @MainActor
    func testLiveBaseShutterPreviewFeedsCalculationBeforeSettledSelection() throws {
        let viewModel = ExposureCalculatorViewModel(
            calculator: ExposureCalculator(),
            timerManager: FakeTimerManaging()
        )
        viewModel.scaleMode = .fullStop

        viewModel.baseShutter = 1.0 / 30.0
        viewModel.ndStop = 6
        viewModel.updateLiveBaseShutter(1.0 / 15.0)

        guard case .success(let result) = viewModel.calculationResult else {
            return XCTFail("Expected valid result for live 1/15s preview")
        }

        XCTAssertEqual(result.baseShutterSeconds, 1.0 / 15.0, accuracy: 0.0001)
        XCTAssertEqual(result.stop, 6)
        XCTAssertEqual(result.resultShutterSeconds, 4, accuracy: 0.0001)
    }

    @MainActor
    func testSettledNDStopClearsMatchingLivePreview() throws {
        let viewModel = ExposureCalculatorViewModel(
            calculator: ExposureCalculator(),
            timerManager: FakeTimerManaging()
        )
        viewModel.scaleMode = .fullStop

        viewModel.baseShutter = 1.0 / 30.0
        viewModel.ndStop = 6
        viewModel.updateLiveNDStop(10)
        viewModel.ndStop = 10

        guard case .success(let result) = viewModel.calculationResult else {
            return XCTFail("Expected valid result after settled 10-stop selection")
        }

        XCTAssertEqual(result.stop, 10)
        XCTAssertEqual(result.resultShutterSeconds, 30, accuracy: 0.0001)

        viewModel.clearLiveNDStopPreview()

        guard case .success(let settledResult) = viewModel.calculationResult else {
            return XCTFail("Expected valid result after live preview reset")
        }

        XCTAssertEqual(settledResult.stop, 10)
        XCTAssertEqual(settledResult.resultShutterSeconds, 30, accuracy: 0.0001)
    }

    @MainActor
    func testSettledBaseShutterClearsMatchingLivePreview() throws {
        let viewModel = ExposureCalculatorViewModel(
            calculator: ExposureCalculator(),
            timerManager: FakeTimerManaging()
        )
        viewModel.scaleMode = .fullStop

        viewModel.baseShutter = 1.0 / 30.0
        viewModel.ndStop = 6
        viewModel.updateLiveBaseShutter(1.0 / 15.0)
        viewModel.baseShutter = 1.0 / 15.0

        guard case .success(let result) = viewModel.calculationResult else {
            return XCTFail("Expected valid result after settled 1/15s selection")
        }

        XCTAssertEqual(result.baseShutterSeconds, 1.0 / 15.0, accuracy: 0.0001)
        XCTAssertEqual(result.stop, 6)
        XCTAssertEqual(result.resultShutterSeconds, 4, accuracy: 0.0001)

        viewModel.clearLiveBaseShutterPreview()

        guard case .success(let settledResult) = viewModel.calculationResult else {
            return XCTFail("Expected valid result after live base shutter reset")
        }

        XCTAssertEqual(settledResult.baseShutterSeconds, 1.0 / 15.0, accuracy: 0.0001)
        XCTAssertEqual(settledResult.stop, 6)
        XCTAssertEqual(settledResult.resultShutterSeconds, 4, accuracy: 0.0001)
    }
}
