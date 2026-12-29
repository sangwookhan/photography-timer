// Copyright © 2026 Sangwook Han
// SPDX-License-Identifier: Apache-2.0

import XCTest
import PTimerCore
@testable import PTimerKit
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

    /// The name beside the Lock Screen time is the saved name without its
    /// time. The expected names are the ones those timers had when name and
    /// time were one text, in both languages.
    func testLockScreenNamesKeepTheirShapeInEnglishAndKorean() throws {
        let koreanPath = try XCTUnwrap(Bundle.main.path(forResource: "ko", ofType: "lproj"))
        let korean = try XCTUnwrap(Bundle(path: koreanPath))
        // English text is the key itself, so a bundle without strings gives it.
        let english = Bundle(for: Self.self)
        let film = "T-MAX 100"
        struct Case {
            let source: ExposureTimerSource
            let film: String?
            let english: String
            let korean: String
        }
        let cases = [
            Case(source: .filmCorrectedExposure, film: film, english: "T-MAX 100", korean: "T-MAX 100"),
            Case(source: .filmCorrectedExposure, film: nil, english: "Timer", korean: "타이머"),
            Case(source: .filmAdjustedShutter, film: film, english: "Timer", korean: "타이머"),
            Case(source: .digitalResult, film: nil, english: "Timer", korean: "타이머"),
            Case(source: .targetShutter, film: film, english: "T-MAX 100 · Target", korean: "T-MAX 100 · 목표"),
            Case(source: .targetShutter, film: nil, english: "Target", korean: "목표"),
        ]
        for item in cases {
            let name = "\(item.source), \(item.film ?? "no film")"
            XCTAssertEqual(
                TimerStartComposer.identityText(source: item.source, filmName: item.film, bundle: english),
                item.english, name
            )
            XCTAssertEqual(
                TimerStartComposer.identityText(source: item.source, filmName: item.film, bundle: korean),
                item.korean, name
            )
        }
    }
}
