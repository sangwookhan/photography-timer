// Copyright © 2026 Sangwook Han
// SPDX-License-Identifier: Apache-2.0

import XCTest
import PTimerKit
import PTimerCore

/// One exposure time notation in Reciprocity Details (EXPOSURE-065, 066,
/// 068).
@MainActor
final class FilmModeDetailsNotationTests: XCTestCase {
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
        let profile = ReciprocityProfile(
            id: "custom-profile",
            name: "Custom",
            source: ReciprocitySourceProvenance(
                kind: .userDefined, authority: .userDefined, confidence: .unknown, publisher: ""
            ),
            rules: [.formula(FormulaReciprocityRule(formula: ReciprocityFormula(
                exponent: 1.3, noCorrectionThroughSeconds: 0.5, sourceRangeThroughSeconds: 200
            )))],
            notes: [],
            userMetadata: nil,
            sourceEvidence: evidence.map { row in
                ReciprocitySourceEvidenceRow(
                    meteredExposure: .exactSeconds(row.metered),
                    adjustments: [.exposure(.correctedTime(CorrectedTimeMapping(
                        meteredSeconds: row.metered, correctedSeconds: row.corrected
                    )))]
                )
            }
        )
        return FilmIdentity(
            id: "custom-film", kind: .custom, canonicalStockName: "Custom", manufacturer: nil, brandLabel: nil,
            aliases: [], iso: 100, productionStatus: .unknown, profiles: [profile], userMetadata: nil
        )
    }
}
