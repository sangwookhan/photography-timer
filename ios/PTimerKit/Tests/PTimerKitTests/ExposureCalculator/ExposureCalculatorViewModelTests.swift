// Copyright © 2026 Sangwook Han
// SPDX-License-Identifier: Apache-2.0

import XCTest
import PTimerCore
@testable import PTimerKit

final class ExposureCalculatorViewModelTests: XCTestCase {

    @MainActor
    func testTimeLeftDoesNotUseForbiddenCharacters() throws {
        let startDate = Date(timeIntervalSince1970: 100)

        let viewModel = ExposureCalculatorViewModel(
            calculator: ExposureCalculator(),
            timerManager: RuntimeBackedTimerManaging(
                tickInterval: 60,
                dateProvider: { startDate }
            )
        )
        viewModel.scaleMode = .fullStop

        viewModel.startTimer(from: 128)

        let timer = try XCTUnwrap(viewModel.timers.first)

        let duration = ExposureTimeNotation.timeLeftText(seconds: timer.duration)
        let forbiddenCharacters = CharacterSet(charactersIn: "/()")

        XCTAssertNil(duration.rangeOfCharacter(from: forbiddenCharacters))
    }
}
