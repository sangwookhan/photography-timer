// Copyright © 2026 Sangwook Han
// SPDX-License-Identifier: Apache-2.0

import XCTest
import PTimerKit
import PTimerCore
@testable import PTimer

/// The common-ISO chip list (`customFilmEditorCommonISOs`) stays app-hosted
/// because it is defined in the app's editor views. The pure form-state /
/// formatter / splitter tests live off-simulator in
/// `CustomFilmEditorFormulaPresentationTests` and
/// `CustomFilmEditorTimeNotationTests` in PTimerKitTests.
final class CustomFilmEditorPolishTests: XCTestCase {

    // MARK: - ISO chip list

    func test_commonISOs_includes320_atStablePosition() {
        // The user noticed ISO 320 could not be chosen from chips.
        // Pin the order so a future expansion does not silently
        // regress the layout.
        XCTAssertEqual(
            customFilmEditorCommonISOs,
            [
                "6", "12", "20", "25", "50", "64", "80", "100", "125",
                "160", "200", "250", "320", "400", "500", "640", "800",
                "1000", "1250", "1600", "3200",
            ]
        )
        XCTAssertTrue(customFilmEditorCommonISOs.contains("320"))
    }
}
