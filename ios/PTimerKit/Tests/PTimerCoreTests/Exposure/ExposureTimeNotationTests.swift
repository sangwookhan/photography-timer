// Copyright © 2026 Sangwook Han
// SPDX-License-Identifier: Apache-2.0

import XCTest
@testable import PTimerCore

/// The one exposure time notation (EXPOSURE-060 … 064, 068).
final class ExposureTimeNotationTests: XCTestCase {
    private struct Fixture: Decodable {
        struct Case: Decodable {
            let id: String
            let seconds: Double
            let approximate: Bool
            let primary: String
            let secondsText: String?
            let full: String
            let short: String
        }

        struct Invalid: Decodable {
            let id: String
            let seconds: Double?
            let special: String?
        }

        let schemaVersion: Int
        let cases: [Case]
        let invalid: [Invalid]
    }

    func testExposureTimeNotationMatchesSharedExamples() throws {
        let url = SharedFixtureLocator.fixturesRoot().appendingPathComponent("exposure-time-notation.json")
        let fixture = try JSONDecoder().decode(Fixture.self, from: Data(contentsOf: url))
        XCTAssertEqual(fixture.schemaVersion, 1)
        XCTAssertFalse(fixture.cases.isEmpty)

        for example in fixture.cases {
            let notation = ExposureTimeNotation(seconds: example.seconds, isApproximate: example.approximate)
            XCTAssertEqual(notation.primaryText, example.primary, example.id)
            XCTAssertEqual(notation.secondsText, example.secondsText, example.id)
            XCTAssertEqual(notation.fullText, example.full, example.id)
            XCTAssertEqual(notation.shortText, example.short, example.id)
        }

        let specials: [String: Double] = ["nan": .nan, "infinity": .infinity, "-infinity": -.infinity]
        for example in fixture.invalid {
            let seconds = try XCTUnwrap(example.seconds ?? example.special.flatMap { specials[$0] }, example.id)
            XCTAssertEqual(ExposureTimeNotation(seconds: seconds).fullText, "-", example.id)
        }
    }

    func testThirdStopResultsLandOnLadderLabels() throws {
        let labels = ExposureScale.oneThirdStopShutterCameraLabels
        let steps = ExposureScale.oneThirdStop.shutterSteps
        var checked = 0
        for index in 0..<39 {
            for thirds in 0...90 {
                let result = try ExposureCalculator().calculate(
                    baseShutterSeconds: steps[index].seconds,
                    ndStep: .fromThirdStopCount(thirds),
                    scaleMode: .oneThirdStop
                )
                guard result < 1 else { continue }
                XCTAssertEqual(
                    ExposureTimeNotation(seconds: result).shortText,
                    labels[min(index + thirds, 39)],
                    "\(labels[index]) + \(thirds)/3 stops"
                )
                checked += 1
            }
        }
        XCTAssertGreaterThanOrEqual(checked, 780)
    }

    func testNotationBoundaries() {
        let expected: [(Double, String)] = [
            (0.0625, "1/15 (0.063s)"), (2.25, "2.3s"), (0.0099, "1/100"), (0.01, "1/100 (0.010s)"),
            (0.890, "1/1.3 (0.890s)"), (0.892, "1s (0.892s)"), (0.9994, "1s (0.999s)"), (0.9996, "1s"),
            (1.04, "1s"), (59.94, "59.9s"), (59.97, "01:00 (60s)"), (3599.7, "01:00:00 (3600s)"),
            (86_399.6, "1d"),
        ]
        for (seconds, text) in expected {
            XCTAssertEqual(ExposureTimeNotation(seconds: seconds).fullText, text, "\(seconds)")
        }
    }

    func testNotationOutsideLadderAndInvalidValues() {
        XCTAssertEqual(ExposureTimeNotation(seconds: 1.0 / 8500).fullText, "1/8000")
        XCTAssertEqual(ExposureTimeNotation(seconds: 1.0 / 9000).fullText, "1/9000")
        XCTAssertEqual(ExposureTimeNotation(seconds: 1.0 / 20_000).fullText, "1/20000")

        let invalid: [Double] = [0, -0.0, -1, .infinity, -.infinity, .nan, .leastNonzeroMagnitude]
        for seconds in invalid {
            let notation = ExposureTimeNotation(seconds: seconds, isApproximate: true)
            XCTAssertEqual(notation.fullText, "-", "\(seconds)")
            XCTAssertNil(notation.secondsText)
        }
        // A finite value beyond every integer type still formats.
        XCTAssertEqual(ExposureTimeNotation(seconds: .greatestFiniteMagnitude).fullText, "≈292471208677y")
    }

    func testApproximateMarkerAppearsOnce() {
        func text(_ seconds: Double) -> String {
            ExposureTimeNotation(seconds: seconds, isApproximate: true).fullText
        }
        XCTAssertEqual(text(0.315), "≈1/3 (0.315s)")
        XCTAssertEqual(text(1200), "≈20:00 (1200s)")
        XCTAssertEqual(text(86_400 * 60), "≈2mo")
    }

    func testEnteredZeroReadsZeroSeconds() {
        XCTAssertEqual(ExposureTimeNotation.entered(seconds: 0).fullText, "0s")
        XCTAssertEqual(ExposureTimeNotation.entered(seconds: 0.5).fullText, "1/2 (0.500s)")
    }

    /// PTIMER-290
    func testTimeLeftTextStaysReadablePastTheIntRange() {
        for seconds in [1e19, 1e30, 1e300] {
            let text = ExposureTimeNotation.timeLeftText(seconds: seconds)
            XCTAssertTrue(text.hasPrefix("292471208677y 6mo "), text)
        }
    }
}
