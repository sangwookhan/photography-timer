// Copyright © 2026 Sangwook Han
// SPDX-License-Identifier: Apache-2.0

import XCTest
import PTimerCore
@testable import PTimerKit

final class ShootingSessionTests: XCTestCase {
    private let epoch = Date(timeIntervalSince1970: 1_800_000_000)

    func testConnectionBoundaryB01() {
        for (gap, expected) in [(3599.999, true), (3600, true), (3600.001, false)] {
            XCTAssertEqual(ShootingSessionPolicy.normal.connects(
                start: epoch + gap, firstStart: epoch, latestStart: epoch
            ), expected)
        }
    }

    func testAdmissionSpanBoundaryB02() {
        for (span, expected) in [(28799.999, true), (28800, false), (28800.001, false)] {
            XCTAssertEqual(ShootingSessionPolicy.normal.connects(
                start: epoch + span, firstStart: epoch, latestStart: epoch + 27000
            ), expected)
        }
    }

    @MainActor
    func testSimultaneousInputPermutationB03() {
        let a = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!
        let b = UUID(uuidString: "00000000-0000-0000-0000-000000000002")!
        let activity = ShootingSessionActivity(startedAt: epoch, policy: .normal)
        let first = ShootingSessionLedger(store: NoOpShootingSessionStore())
        let second = ShootingSessionLedger(store: NoOpShootingSessionStore())
        first.reconcile(activities: [(a, 1, activity), (b, 2, activity)])
        second.reconcile(activities: [(b, 2, activity), (a, 1, activity)])
        XCTAssertEqual(first.confirmed, second.confirmed)
        XCTAssertEqual(first.membership(for: a)?.sessionID, first.membership(for: b)?.sessionID)
    }

    func testMidnightAndClockReversalB06B07() {
        XCTAssertTrue(ShootingSessionPolicy.normal.connects(start: epoch + 1200, firstStart: epoch, latestStart: epoch))
        XCTAssertFalse(ShootingSessionPolicy.normal.connects(start: epoch - 60, firstStart: epoch, latestStart: epoch))
    }

}
