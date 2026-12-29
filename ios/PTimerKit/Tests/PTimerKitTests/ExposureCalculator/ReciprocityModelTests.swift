// Copyright © 2026 Sangwook Han
// SPDX-License-Identifier: Apache-2.0

import XCTest
import PTimerKit
import PTimerCore

/// Direct unit tests for `ReciprocityModel`. These cover the
/// reciprocity facade in isolation; `ExposureCalculatorViewModelTests`
/// covers the same behavior end-to-end through the view-model facade.
final class ReciprocityModelTests: XCTestCase {

    // MARK: - evaluate

    @MainActor
    func testEvaluateProducesNoCorrectionResultForThresholdInput() {
        let model = ReciprocityModel()
        let profile = ReciprocityPolicyScenarioFactory.barePowerLawFormulaProfile()

        let result = model.evaluate(
            profile: profile,
            meteredExposureSeconds: 0.5
        )

        XCTAssertEqual(result.metadata.basis, .officialThresholdNoCorrection)
        XCTAssertEqual(result.correctedExposureSeconds ?? 0, 0.5, accuracy: 0.0001)
    }

    @MainActor
    func testEvaluateProducesFormulaDerivedResultForFormulaRangeInput() {
        let model = ReciprocityModel()
        let profile = ReciprocityPolicyScenarioFactory.barePowerLawFormulaProfile()

        let result = model.evaluate(
            profile: profile,
            meteredExposureSeconds: 100
        )

        XCTAssertEqual(result.metadata.basis, .formulaDerived)
        XCTAssertNotNil(result.correctedExposureSeconds)
    }

    // MARK: - makeDetailsDisplayState

    @MainActor
    func testMakeDetailsDisplayStateProducesNonNilForQuantifiedFormulaScenario() {
        let model = ReciprocityModel()
        let profile = ReciprocityPolicyScenarioFactory.barePowerLawFormulaProfile()
        let film = FilmIdentity(
            id: "hp5-test",
            kind: .preset,
            canonicalStockName: "HP5 Plus",
            manufacturer: "Ilford Photo",
            brandLabel: "HP5 Plus",
            aliases: [],
            iso: 400,
            productionStatus: .current,
            profiles: [profile],
            userMetadata: nil
        )
        let policyResult = model.evaluate(
            profile: profile,
            meteredExposureSeconds: 10
        )
        let bindingState = FilmModeReciprocityBindingState(
            film: film,
            profile: profile,
            policyResult: policyResult,
            presentation: policyResult.confidencePresentation
        )
        let calculationResult: Result<ExposureCalculationResult, ExposureCalculatorError> =
            .success(
                ExposureCalculationResult(
                    baseShutterSeconds: 10,
                    stop: 0,
                    resultShutterSeconds: 10
                )
            )

        let displayState = model.makeDetailsDisplayState(
            input: FilmModeDetailsPresenterInput(
                bindingState: bindingState,
                calculationResult: calculationResult,
                filmModeExposureResultState: nil,
                formatAxisDuration: { "\($0)s" }
            )
        )

        XCTAssertNotNil(displayState)
        XCTAssertEqual(displayState?.title, "Reciprocity Details")
    }

    // MARK: - reciprocityStateDisplayState

    @MainActor
    func testReciprocityStateDisplayStateForFormulaDerivedScenario() {
        let model = ReciprocityModel()
        let profile = ReciprocityPolicyScenarioFactory.barePowerLawFormulaProfile()
        let film = FilmIdentity(
            id: "hp5-test",
            kind: .preset,
            canonicalStockName: "HP5 Plus",
            manufacturer: "Ilford Photo",
            brandLabel: "HP5 Plus",
            aliases: [],
            iso: 400,
            productionStatus: .current,
            profiles: [profile],
            userMetadata: nil
        )
        let policyResult = model.evaluate(
            profile: profile,
            meteredExposureSeconds: 10
        )
        let bindingState = FilmModeReciprocityBindingState(
            film: film,
            profile: profile,
            policyResult: policyResult,
            presentation: policyResult.confidencePresentation
        )

        let displayState = model.reciprocityStateDisplayState(for: bindingState)

        XCTAssertEqual(displayState.tone, .measured)
        XCTAssertTrue(displayState.showsInfoAffordance)
    }

    // MARK: - delegation parity

    @MainActor
    func testEvaluateMatchesDirectEvaluatorForKnownScenario() {
        let model = ReciprocityModel()
        let directEvaluator = ReciprocityCalculationPolicyEvaluator()
        let profile = ReciprocityPolicyScenarioFactory.barePowerLawFormulaProfile()

        let viaModel = model.evaluate(profile: profile, meteredExposureSeconds: 5)
        let viaDirect = directEvaluator.evaluate(profile: profile, meteredExposureSeconds: 5)

        // ReciprocityModel is a thin facade — both paths must agree.
        XCTAssertEqual(viaModel.metadata.basis, viaDirect.metadata.basis)
        XCTAssertEqual(
            viaModel.correctedExposureSeconds,
            viaDirect.correctedExposureSeconds
        )
    }

    // MARK: - duration formatting

    @MainActor
    func testFormatReciprocityAxisDurationUsesShortSuffixesAboveTwoMinutes() {
        let model = ReciprocityModel()

        XCTAssertEqual(model.formatReciprocityAxisDuration(0.5), "0.5s")
        XCTAssertEqual(model.formatReciprocityAxisDuration(45), "45s")
        // Below 120s remains seconds; at 120s switches to minutes.
        XCTAssertEqual(model.formatReciprocityAxisDuration(119), "119s")
        XCTAssertEqual(model.formatReciprocityAxisDuration(120), "2m")
        XCTAssertEqual(model.formatReciprocityAxisDuration(3_600), "1h")
        XCTAssertEqual(model.formatReciprocityAxisDuration(86_400), "1d")
    }

    // MARK: - Corrected-exposure display state

    @MainActor
    func testCorrectedExposureDisplayStateForNilBindingFallsToNoFilmSelected() {
        let model = ReciprocityModel()

        let state = model.correctedExposureDisplayState(for: nil)

        XCTAssertEqual(state.kind, .noFilmSelected)
        XCTAssertNil(state.correctedExposureSeconds)
        XCTAssertEqual(state.primaryText, "No film selected")
        XCTAssertFalse(state.usesNumericExposure)
    }

    @MainActor
    func testCorrectedExposureDisplayStateForQuantifiedFormulaBecomesNumeric() {
        let model = ReciprocityModel()
        let bindingState = makeFormulaBindingState(model: model, meteredExposureSeconds: 10)

        let state = model.correctedExposureDisplayState(for: bindingState)

        XCTAssertEqual(state.kind, .quantified)
        XCTAssertNotNil(state.correctedExposureSeconds)
        XCTAssertTrue(state.usesNumericExposure)
        XCTAssertFalse(state.primaryText.isEmpty)
    }

    @MainActor
    func testCorrectedExposureDisplayStateOmitsSecondsComparisonBelowOneMinute() throws {
        let model = ReciprocityModel()
        let bindingState = makeFormulaBindingState(model: model, meteredExposureSeconds: 10)

        let state = model.correctedExposureDisplayState(for: bindingState)

        let corrected = try XCTUnwrap(state.correctedExposureSeconds)
        XCTAssertLessThan(corrected, 60, "Scenario precondition: corrected value below one minute")
        // Below one minute the primary already reads as concise
        // seconds, so the Main card carries no secondary seconds value.
        XCTAssertEqual(state.secondaryText, "")
    }

    @MainActor
    func testCorrectedExposureDisplayStateAddsSecondsComparisonInClockBand() throws {
        let model = ReciprocityModel()
        let bindingState = makeFormulaBindingState(model: model, meteredExposureSeconds: 30)

        let state = model.correctedExposureDisplayState(for: bindingState)

        let corrected = try XCTUnwrap(state.correctedExposureSeconds)
        XCTAssertGreaterThanOrEqual(corrected, 60, "Scenario precondition: corrected value in the clock band")
        XCTAssertLessThan(corrected, 86_400)
        XCTAssertTrue(state.usesNumericExposure)
        // The seconds never repeat the approximation marker (EXPOSURE-068).
        XCTAssertEqual(state.secondaryText, "(\(Int(corrected.rounded()))s)")
    }

    // MARK: - Corrected-exposure action state

    @MainActor
    func testCorrectedExposureActionStateForNilBindingDisablesTimer() {
        let model = ReciprocityModel()

        let action = model.correctedExposureActionState(for: nil)

        XCTAssertFalse(action.canStartTimer)
        XCTAssertNil(action.targetSeconds)
        XCTAssertEqual(
            action.accessibilityHint,
            "Timer unavailable because no film-specific corrected exposure is available"
        )
    }

    @MainActor
    func testCorrectedExposureActionStateForQuantifiedFormulaEnablesTimer() {
        let model = ReciprocityModel()
        let bindingState = makeFormulaBindingState(model: model, meteredExposureSeconds: 10)

        let action = model.correctedExposureActionState(for: bindingState)

        XCTAssertTrue(action.canStartTimer)
        XCTAssertEqual(action.targetSeconds ?? 0, pow(10.0, 1.31), accuracy: 0.001)
    }

    @MainActor
    private func makeFormulaBindingState(
        model: ReciprocityModel,
        meteredExposureSeconds: Double
    ) -> FilmModeReciprocityBindingState {
        let profile = ReciprocityPolicyScenarioFactory.barePowerLawFormulaProfile()
        let film = FilmIdentity(
            id: "hp5-test",
            kind: .preset,
            canonicalStockName: "HP5 Plus",
            manufacturer: "Ilford Photo",
            brandLabel: "HP5 Plus",
            aliases: [],
            iso: 400,
            productionStatus: .current,
            profiles: [profile],
            userMetadata: nil
        )
        let policyResult = model.evaluate(
            profile: profile,
            meteredExposureSeconds: meteredExposureSeconds
        )
        return FilmModeReciprocityBindingState(
            film: film,
            profile: profile,
            policyResult: policyResult,
            presentation: policyResult.confidencePresentation
        )
    }
}
