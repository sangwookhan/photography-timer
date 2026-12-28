// Copyright © 2026 Sangwook Han
// SPDX-License-Identifier: Apache-2.0

import XCTest
import PTimerKit
import PTimerCore
@testable import PTimer

/// Residual app-hosted lock-screen test: the only one using the
/// ActivityKit `TimerTargetLiveActivityAttributes.ContentState`. The 11
/// lock-screen target-selection / handoff tests moved off-simulator to
/// `CalculatorTimerLockScreenTests` in PTimerKitTests.
@MainActor
final class LockScreenLiveActivityContentStateTests: XCTestCase {

    func testLockScreenScheduledTargetsCanHandOffToNextTimerWithoutAppStateRefresh() {
        let state = TimerTargetLiveActivityAttributes.ContentState(
            representativeTimerName: "30s timer",
            representativeEndDate: Date(timeIntervalSince1970: 130),
            scheduledTargets: [
                ScheduledTimerTarget(
                    timerID: UUID(uuidString: "00000000-0000-0000-0000-000000000021")!,
                    timerName: "30s timer",
                    endDate: Date(timeIntervalSince1970: 130)
                ),
                ScheduledTimerTarget(
                    timerID: UUID(uuidString: "00000000-0000-0000-0000-000000000022")!,
                    timerName: "2m timer",
                    endDate: Date(timeIntervalSince1970: 220)
                ),
            ]
        )

        XCTAssertEqual(state.displayTarget(at: Date(timeIntervalSince1970: 120))?.timerName, "30s timer")
        XCTAssertEqual(state.displayTarget(at: Date(timeIntervalSince1970: 131))?.timerName, "2m timer")
    }

    /// ActivityKit drops a state above 4 KB without an error the app shows.
    func testTwentyTimersWithLongestNamesFitTheActivityStateLimit() throws {
        let film = try XCTUnwrap(
            LaunchPresetFilmCatalogV2.films.map(\.canonicalStockName).max { $0.utf8.count < $1.utf8.count }
        )
        let start = Date(timeIntervalSince1970: 1_798_000_000.123_456)
        let targets = (1...20).map { index in
            ScheduledTimerTarget(
                timerID: UUID(),
                timerName: "\(film) · 목표 · App formula",
                exposureSeconds: 57_622.123_456_789 + Double(index),
                endDate: start.addingTimeInterval(57_622.123_456_789 + Double(index))
            )
        }
        let state = TimerTargetLiveActivityAttributes.ContentState(
            representativeTimerName: targets[0].timerName,
            representativeEndDate: targets[0].endDate,
            scheduledTargets: targets
        )
        let size = try JSONEncoder().encode(state).count
        XCTAssertLessThanOrEqual(size, 4_096, "\(film): \(size) bytes")
    }
}
