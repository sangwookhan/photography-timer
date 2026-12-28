// Copyright © 2026 Sangwook Han
// SPDX-License-Identifier: Apache-2.0

import PTimerCore
import XCTest
@testable import PTimerKit

/// One exposure time notation on every timer surface (PTIMER-256), and a
/// time left that stays outside it (EXPOSURE-066).
final class TimerExposureTimeNotationTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_000)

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

    // MARK: Helpers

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
        BottomSheetWorkspaceSnapshot.make(
            from: timers,
            formatRemaining: ExposureCalculator().formatExtendedClock,
            formatShutter: ExposureCalculator().formatShutter,
            ndNotationMode: .stops,
            timeContext: { _ in nil },
            compactCompletedSupplementaryText: { _ in nil }
        )
    }
}
