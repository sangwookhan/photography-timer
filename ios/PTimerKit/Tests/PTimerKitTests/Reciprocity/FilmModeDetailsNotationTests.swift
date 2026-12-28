// Copyright © 2026 Sangwook Han
// SPDX-License-Identifier: Apache-2.0

import XCTest
import PTimerKit
import PTimerCore

/// One exposure time notation in Reciprocity Details (EXPOSURE-065, 066,
/// 068).
@MainActor
final class FilmModeDetailsNotationTests: XCTestCase {
    /// The reported case: base 1/30 s with a 3-stop filter on T-MAX 100.
    func testReportedFilmScenarioMatchesOnMainAndDetails() throws {
        let film = try launchFilm("T-MAX 100")
        let viewModel = viewModel(film: film, baseShutter: 1.0 / 30, stops: 3)

        let corrected = [
            (film.profiles[0].id, "1/3 (0.294s)"),
            ("kodak-tmax-100-app-formula", "1/3 (0.289s)"),
        ]
        for (profileID, text) in corrected {
            viewModel.selectProfileVariant(profileID: profileID)
            let main = try XCTUnwrap(viewModel.filmModeExposureResultState)
            let current = try XCTUnwrap(viewModel.filmModeDetailsDisplayState).currentResult

            XCTAssertEqual(ExposureTimeNotation(seconds: main.adjustedShutterSeconds).fullText, "1/4 (0.267s)")
            XCTAssertEqual(current.adjustedShutter.valueText, "1/4 (0.267s)")
            XCTAssertEqual(main.correctedExposure.notation?.fullText, text, profileID)
            XCTAssertEqual(current.correctedExposure.notation, main.correctedExposure.notation, profileID)
            XCTAssertEqual(current.correctedExposure.valueText, text, profileID)
        }

        // Outside the source range both surfaces mark the time once.
        viewModel.ndStop = 14
        for (profileID, _) in corrected {
            viewModel.selectProfileVariant(profileID: profileID)
            let main = try XCTUnwrap(viewModel.filmModeExposureResultState).correctedExposure
            let details = try XCTUnwrap(viewModel.filmModeDetailsDisplayState).currentResult.correctedExposure
            XCTAssertEqual(main.notation?.fullText.filter { $0 == "≈" }.count, 1, profileID)
            XCTAssertEqual(main.notation?.fullText.first, "≈", profileID)
            XCTAssertEqual(details.notation, main.notation, profileID)
        }
    }

    func testDetailsSurfacesUseOneNotation() throws {
        // Sentences built around an entered time.
        let custom = try details(for: customFilm(), baseShutter: 1)
        let range = try XCTUnwrap(custom.sections.flatMap(\.rows).first { $0.title == "Range" })
        XCTAssertEqual(range.value, "No correction through 1/2 (0.500s)\nSource range through 03:20 (200s)")
        XCTAssertEqual(range.attributedValue.map(markedSeconds), ["(0.500s)", "(200s)"])

        // Source table.
        let triX = try details(for: launchFilm("Tri-X 400"), baseShutter: 8, stops: 4)
        let table = try XCTUnwrap(triX.sections.first { $0.title == "Source reference" }?.rows.first?.table)
        XCTAssertEqual(table.first?.cells.map(\.plainText), ["<= 1/10 (0.100s)", "No correction range"])
        XCTAssertEqual(table.last?.cells.map(\.plainText), ["01:40 (100s)", "+3 stops · 20:00 (1200s)"])
        XCTAssertEqual(table.last?.note?.plainText, "Dev -30%")
        XCTAssertEqual(table.last?.cells.flatMap(markedSeconds), ["(100s)", "(1200s)"])
        XCTAssertTrue(table.contains { $0.cells.last?.plainText == "≈03:20 (200s)" })
        let halves = try details(for: customFilm(evidence: [(10, 13.5)]), baseShutter: 1)
        XCTAssertEqual(
            halves.sections.first { $0.title == "Source reference" }?.rows.first?.table?.last?.cells.map(\.plainText),
            ["10s", "13.5s"]
        )

        // Comparison table. The source marks T-MAX 100's 1 s row approximate.
        let film = try launchFilm("T-MAX 100")
        let viewModel = viewModel(film: film, baseShutter: 1.0 / 30, stops: 13)
        viewModel.selectProfileVariant(profileID: "kodak-tmax-100-app-formula")
        let tmax = try XCTUnwrap(viewModel.filmModeDetailsDisplayState)
        let comparison = try XCTUnwrap(
            tmax.sections.first { $0.title == "App-derived comparison" }?.rows.first?.table
        )
        XCTAssertEqual(comparison.first?.cells.map(\.plainText), ["Metered", "Source", "App", "Error"])
        XCTAssertEqual(comparison[1].cells.prefix(2).map(\.plainText), ["1s", "≈1.3s"])
        XCTAssertEqual(comparison.last?.cells.prefix(2).map(\.plainText), ["01:40 (100s)", "03:20 (200s)"])

        // The condensed summary line keeps the primary value alone.
        let current = tmax.currentResult
        XCTAssertEqual(current.adjustedShutter.valueText, "04:33 (273s)")
        XCTAssertEqual(current.adjustedShutter.condensedText, "04:33")
        XCTAssertEqual(current.correctedExposure.condensedText, current.correctedExposure.notation?.primaryText)
        XCTAssertFalse(current.correctedExposure.condensedText.contains("("))
        let portra = try details(for: launchFilm("Portra 400"), baseShutter: 1.0 / 15)
        XCTAssertEqual(portra.summary.summaryText, "No correction at 1/15")
    }

    /// Graph marker labels are not exposure times (EXPOSURE-066).
    func testGraphMarkerLabelsAreUnchanged() throws {
        let film = customFilm(evidence: [
            (0.1, 0.1), (0.3, 0.3), (0.5, 0.5), (2.5, 3), (90.5, 120), (240, 300),
        ])
        let details = try details(for: film, baseShutter: 1)
        XCTAssertEqual(
            details.graph?.sourceReferenceMarkers.map(\.label),
            ["1/10s", "0.300s", "1/2s", "2.5s", "90.5s", "240s"]
        )
    }

    // MARK: - Helpers

    private func launchFilm(_ name: String) throws -> FilmIdentity {
        try XCTUnwrap(LaunchPresetFilmCatalogV2.films.first { $0.canonicalStockName == name })
    }

    private func markedSeconds(in text: AttributedString) -> [String] {
        text.runs
            .filter { $0[ExposureTimeSecondsAttribute.self] == true }
            .map { AttributedString(text[$0.range]).plainText }
    }

    private func viewModel(film: FilmIdentity, baseShutter: Double, stops: Int = 0) -> ExposureCalculatorViewModel {
        let viewModel = ExposureCalculatorViewModel(
            calculator: ExposureCalculator(),
            timerManager: FakeTimerManaging(),
            presetFilms: [film]
        )
        viewModel.baseShutter = baseShutter
        viewModel.ndStop = stops
        viewModel.selectPresetFilm(film)
        return viewModel
    }

    private func details(
        for film: FilmIdentity,
        baseShutter: Double,
        stops: Int = 0
    ) throws -> FilmModeDetailsDisplayState {
        try XCTUnwrap(
            viewModel(film: film, baseShutter: baseShutter, stops: stops).filmModeDetailsDisplayState
        )
    }

    private func customFilm(evidence: [(metered: Double, corrected: Double)] = []) -> FilmIdentity {
        let formula = ReciprocityFormula(
            exponent: 1.3, noCorrectionThroughSeconds: 0.5, sourceRangeThroughSeconds: 200
        )
        let rows = evidence.map { row in
            let mapping = CorrectedTimeMapping(meteredSeconds: row.metered, correctedSeconds: row.corrected)
            return ReciprocitySourceEvidenceRow(
                meteredExposure: .exactSeconds(row.metered),
                adjustments: [.exposure(.correctedTime(mapping))]
            )
        }
        let profile = ReciprocityProfile(
            id: "custom-profile",
            name: "Custom",
            source: ReciprocitySourceProvenance(
                kind: .userDefined, authority: .userDefined, confidence: .unknown, publisher: ""
            ),
            rules: [.formula(FormulaReciprocityRule(formula: formula))],
            notes: [],
            userMetadata: nil,
            sourceEvidence: rows
        )
        return FilmIdentity(
            id: "custom-film", kind: .custom, canonicalStockName: "Custom", manufacturer: nil, brandLabel: nil,
            aliases: [], iso: 100, productionStatus: .unknown, profiles: [profile], userMetadata: nil
        )
    }
}
