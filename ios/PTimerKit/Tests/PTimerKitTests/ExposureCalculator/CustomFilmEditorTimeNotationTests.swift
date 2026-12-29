// Copyright © 2026 Sangwook Han
// SPDX-License-Identifier: Apache-2.0

import PTimerCore
import PTimerKit
import XCTest

/// The custom film editor shows summaries, previews and messages in the
/// shared exposure time notation, while its fields and formula terms keep
/// their own text (EXPOSURE-065, EXPOSURE-066).
final class CustomFilmEditorTimeNotationTests: XCTestCase {

    // MARK: - Formula terms

    func testFormulaTermsAreUnchanged() {
        let terms: [(input: String, text: String)] = [
            ("0.0687", "0.0687s"), ("0.1", "0.1s"), ("0.5", "0.5s"), ("1", "1s"), ("2.25", "2.25s"),
            ("59.96", "59.96s"), ("60", "1m"), ("90", "1m 30s"), ("100", "1m 40s"), ("200", "3m 20s"),
            ("5m", "5m"), ("1262", "21m 2s"), ("3600", "60m"), ("2h", "120m"),
        ]
        for term in terms {
            let form = CustomFilmEditorFormState(
                exponentText: "1.3",
                baseTmText: term.input,
                baseTcText: term.input,
                offsetSecondsText: term.input
            )
            XCTAssertEqual(
                form.formulaTokenDisplays().map(\.displayText),
                [term.text, term.text, "1.3", term.text],
                term.input
            )
            XCTAssertEqual(
                form.formulaExpressionSummary(),
                "Tc = \(term.text) × (Tm / \(term.text))^1.3 + \(term.text)",
                term.input
            )
        }

        let negativeOffset = CustomFilmEditorFormState(exponentText: "1.3", offsetSecondsText: "-90")
        XCTAssertEqual(negativeOffset.formulaTokenDisplay(for: .offset).displayText, "−1m 30s")
        XCTAssertEqual(negativeOffset.formulaExpressionSummary(), "Tc = 1s × (Tm / 1s)^1.3 − 1m 30s")

        let anchored = CustomFilmEditorFormState(exponentText: "1.3", baseTmText: "0.5", baseTcText: "200")
        XCTAssertEqual(
            CalculationBasisPresenter.calculationBasisText(for: anchored),
            "Tc = 200s × (Tm / 0.5s)^1.3"
        )
    }

    // MARK: - Summaries, previews and messages

    func testEditorSummariesUseOneNotation() throws {
        assertDurationRows()
        try assertTablePreview()
        try assertFormulaPreview()

        var shortening = CustomFilmEditorFormState(
            filmLabel: "Notation", isoText: "100", exponentText: "1.3", baseTmText: "200", baseTcText: "0.5"
        )
        XCTAssertEqual(
            shortening.saveDisabledReason(isEditing: false),
            "Tc₀ must be ≥ Tm₀\nCurrent: 1/2 (0.500s) < 03:20 (200s)"
        )
        shortening.baseTmText = "1"
        XCTAssertEqual(
            shortening.saveDisabledReason(isEditing: false),
            "Tc₀ must be ≥ Tm₀\nCurrent: 1/2 (0.500s) < 1s"
        )
    }

    private func assertDurationRows() {
        typealias Value = CustomFilmEditorRowDisplayValue
        let oneSecond = Value.Content.time(ExposureTimeNotation(seconds: 1))
        XCTAssertEqual(rowText("0.5"), "1/2 (0.500s)")
        XCTAssertEqual(rowText("0.0687"), "1/15 (0.069s)")
        XCTAssertEqual(rowText("2"), "2s")
        XCTAssertEqual(rowText("200"), "03:20 (200s)")
        XCTAssertEqual(rowText("5m"), "05:00 (300s)")
        XCTAssertEqual(rowText("0"), "0s")
        XCTAssertEqual(rowText("-1"), "-1")
        XCTAssertEqual(rowText(" abc "), "abc")
        XCTAssertEqual(rowText("Unlimited"), "Unlimited")
        XCTAssertEqual(
            Value.duration(" ", placeholder: oneSecond),
            Value(oneSecond, isPlaceholder: true)
        )
        XCTAssertEqual(
            Value.duration("unlimited", placeholder: oneSecond, allowsUnlimited: true),
            Value(.text("Unlimited"))
        )
        // A typed value reads as typed, even when it equals the default.
        XCTAssertFalse(Value.duration("1", placeholder: oneSecond).isPlaceholder)
    }

    private func assertTablePreview() throws {
        let table = Self.tableForm(rows: [("5", "8"), ("200", "600")])
        XCTAssertEqual(table.tableNoCorrectionPlaceholder, .time(ExposureTimeNotation(seconds: 0.5)))
        let sourceRange = table.tableSourceRangeText
        XCTAssertEqual(sourceRange.plainText, "Through 03:20 (200s) · last anchor")
        let seconds = try XCTUnwrap(sourceRange.runs.first { $0[ExposureTimeSecondsAttribute.self] == true })
        XCTAssertEqual(String(sourceRange[seconds.range].characters), "(200s)")
        let rows = CustomFilmEditorPreviewPresenter.tableRows(form: table)
        XCTAssertEqual(rows.prefix(2).map(\.meteredTime.fullText), ["5s", "03:20 (200s)"])
        XCTAssertEqual(rows.prefix(2).map(\.correctedTime?.fullText), ["8s", "10:00 (600s)"])

        let rule = try XCTUnwrap(table.parsedTableInterpolationRule())
        guard case .available(let fit) = CustomTableFittedFormulaPresenter.outcome(for: rule) else {
            return XCTFail("The table must give a usable formula")
        }
        XCTAssertEqual(fit.noCorrectionTime.fullText, "1/2 (0.500s)")
        XCTAssertEqual(fit.sourceRangeTime.fullText, "03:20 (200s)")
        XCTAssertEqual(fit.comparisonRows.map(\.meteredTime.fullText), ["5s", "03:20 (200s)"])
        XCTAssertEqual(fit.comparisonRows.map(\.sourceTime.fullText), ["8s", "10:00 (600s)"])
        XCTAssertEqual(fit.comparisonRows.map(\.fittedTime.fullText), ["8s", "10:00 (600s)"])
    }

    private func assertFormulaPreview() throws {
        let form = CustomFilmEditorFormState(
            exponentText: "1", noCorrectionThroughText: "0.5", validThroughText: "200"
        )
        let rows = CustomFilmEditorPreviewPresenter.rows(form: form, samples: [0.5, 200])
        XCTAssertEqual(rows.map(\.meteredTime.fullText), ["1/2 (0.500s)", "03:20 (200s)"])
        XCTAssertEqual(rows.map(\.correctedTime?.fullText), ["1/2 (0.500s)", "03:20 (200s)"])

        let anchors = [
            TableAnchor(meteredSeconds: 0.5, correctedSeconds: 0.5),
            TableAnchor(meteredSeconds: 200, correctedSeconds: 600),
        ]
        let points = CustomFilmEditorPreviewPresenter.referencePointRows(form: form, linkedTableAnchors: anchors)
        let half = try XCTUnwrap(points.first { $0.meteredSeconds == 0.5 })
        XCTAssertEqual(half.meteredTime.fullText, "1/2 (0.500s)")
        let end = try XCTUnwrap(points.first { $0.meteredSeconds == 200 })
        XCTAssertEqual(end.formulaTime?.fullText, "03:20 (200s)")
        XCTAssertEqual(end.referenceTime?.fullText, "10:00 (600s)")
    }

    // MARK: - Fields

    func testEditableFieldsKeepParseableText() throws {
        let formula = CustomFilmEditorFormState(
            filmLabel: "Fields",
            isoText: "100",
            exponentText: "1.3",
            baseTmText: "0.0687",
            baseTcText: "0.0687",
            noCorrectionThroughText: "200",
            validThroughText: "5m"
        )
        let formulaFilm = try formula.validate().get()
        let reopened = try XCTUnwrap(CustomFilmEditorFormState.from(film: formulaFilm))
        assertFields(
            [reopened.baseTmText, reopened.baseTcText, reopened.noCorrectionThroughText, reopened.validThroughText],
            read: ["0.0687", "0.0687", "200", "300"]
        )
        XCTAssertEqual(reopened.parsedReciprocityFormula(), formula.parsedReciprocityFormula())

        let table = Self.tableForm(rows: [("0.0687", "0.0687"), ("200", "5m")])
        let tableFilm = try table.validate().get()
        let reopenedTable = try XCTUnwrap(CustomFilmEditorFormState.from(film: tableFilm))
        assertFields(
            reopenedTable.tableRows.flatMap { [$0.meteredText, $0.correctedText] },
            read: ["0.0687", "0.0687", "200", "300"]
        )
    }

    // MARK: - Helpers

    private func rowText(_ raw: String) -> String {
        switch CustomFilmEditorRowDisplayValue.duration(raw, placeholder: .text("—")).content {
        case .text(let text): text
        case .time(let time): time.fullText
        }
    }

    private func assertFields(_ fields: [String], read expected: [String], line: UInt = #line) {
        XCTAssertEqual(fields, expected, line: line)
        for field in fields {
            guard case .seconds(let seconds) = CustomFilmDurationParser.parse(field) else {
                XCTFail("The field cannot read \(field)", line: line)
                continue
            }
            XCTAssertEqual(seconds, Double(field) ?? .nan, line: line)
        }
    }

    private static func tableForm(rows: [(metered: String, corrected: String)]) -> CustomFilmEditorFormState {
        CustomFilmEditorFormState(
            filmLabel: "Table",
            isoText: "100",
            noCorrectionThroughText: "",
            calculationInputKind: .table,
            tableRows: rows.map {
                CustomFilmTableAnchorRowInput(meteredText: $0.metered, correctedText: $0.corrected)
            }
        )
    }
}
