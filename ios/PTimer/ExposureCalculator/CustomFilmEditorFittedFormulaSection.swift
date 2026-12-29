// Copyright © 2026 Sangwook Han
// SPDX-License-Identifier: Apache-2.0

import SwiftUI
import PTimerKit
import PTimerCore

/// Inspection-only body of the "App-derived formula preview" section
/// (PTIMER-179). Derives the fit from the form's table rule and shows
/// the generated formula, its boundaries, a per-anchor source-vs-fitted
/// comparison, the worst residual, and a fit-quality classification —
/// or a calm "unusable here" message when the fit shortens exposure or
/// cannot be formed. Never alters the active shooting calculation.
struct CustomTableFittedFormulaPreviewContent: View {
    let form: CustomFilmEditorFormState
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    /// One step below the smallest text style, for the seconds beside it.
    @ScaledMetric(relativeTo: .caption2) private var comparisonSecondsSize = 9.0

    private var outcome: CustomTableFittedFormulaPresenter.Outcome? {
        form.parsedTableInterpolationRule()
            .map(CustomTableFittedFormulaPresenter.outcome(for:))
    }

    var body: some View {
        switch outcome {
        case let .available(fit):
            availableContent(fit)
        case let .unavailable(reason):
            unavailableContent(reason)
        case nil:
            EmptyView()
        }
    }

    // MARK: - Available

    @ViewBuilder
    private func availableContent(
        _ fit: CustomTableFittedFormulaPresenter.FittedFormula
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            header
            formulaBlock(fit)
            boundariesBlock(fit)
            comparisonTable(fit)
            qualityBlock(fit)
            Text(CustomTableFittedFormulaPresenter.notManufacturerNote)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityIdentifier("custom-film-editor-fitted-formula")
    }

    private var header: some View {
        HStack(spacing: 8) {
            Text(CustomTableFittedFormulaPresenter.appDerivedLabel)
                .font(.footnote.weight(.semibold))
            Spacer(minLength: 8)
            Text(CustomTableFittedFormulaPresenter.formulaFamilyLabel)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private func formulaBlock(
        _ fit: CustomTableFittedFormulaPresenter.FittedFormula
    ) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Tc = \(numeric(fit.coefficientSeconds)) × Tm^\(numeric(fit.exponent))")
                .font(.footnote.monospaced())
                .accessibilityIdentifier("custom-film-editor-fitted-formula-expression")
            Text("a \(numeric(fit.coefficientSeconds))  ·  p \(numeric(fit.exponent))  ·  b 0")
                .font(.caption2.monospacedDigit())
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private func boundariesBlock(
        _ fit: CustomTableFittedFormulaPresenter.FittedFormula
    ) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            keyValueRow(
                "No correction",
                fit.noCorrectionTime
            )
            keyValueRow(
                "Source data through",
                fit.sourceRangeTime
            )
        }
    }

    private func keyValueRow(_ key: LocalizedStringKey, _ time: ExposureTimeNotation) -> some View {
        HStack {
            Text(key)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            ExposureTimeText(time, primaryFont: .caption, secondsFont: .caption2, alignment: .trailing)
        }
    }

    @ViewBuilder
    private func comparisonTable(
        _ fit: CustomTableFittedFormulaPresenter.FittedFormula
    ) -> some View {
        VStack(spacing: dynamicTypeSize.isAccessibilitySize ? 20 : 3) {
            if !dynamicTypeSize.isAccessibilitySize {
                comparisonHeaderRow
            }
            ForEach(fit.comparisonRows, id: \.meteredSeconds) { row in
                comparisonRow(row)
            }
        }
        .accessibilityIdentifier("custom-film-editor-fitted-formula-comparison")
    }

    private var comparisonHeaderRow: some View {
        HStack {
            Text("Metered").frame(width: 110, alignment: .leading)
            Text("Source").frame(maxWidth: .infinity, alignment: .leading)
            Text("App").frame(maxWidth: .infinity, alignment: .leading)
            Text("Error").frame(maxWidth: .infinity, alignment: .trailing)
        }
        .font(.caption2.weight(.semibold))
        .foregroundStyle(.secondary)
    }

    private func comparisonRow(
        _ row: CustomTableFittedFormulaPresenter.ComparisonRow
    ) -> some View {
        let layout = customFilmEditorTableRowLayout(for: dynamicTypeSize)
        return layout {
            CustomFilmEditorTableColumn(title: "Metered", width: 110) {
                comparisonCell(row.meteredTime)
            }
            CustomFilmEditorTableColumn(title: "Source") {
                comparisonCell(row.sourceTime)
            }
            CustomFilmEditorTableColumn(title: "App") {
                comparisonCell(row.fittedTime)
            }
            CustomFilmEditorTableColumn(title: "Error", alignment: .trailing) {
                Text("\(signedPercent(row.percentError)) / \(signedStop(row.stopError))")
            }
        }
        .font(.caption2.monospacedDigit())
        .accessibilityElement(children: .combine)
    }

    private func comparisonCell(_ time: ExposureTimeNotation) -> some View {
        CustomFilmEditorDurationCell(
            time: time,
            font: .caption2,
            secondsFont: .system(size: comparisonSecondsSize),
            alignment: dynamicTypeSize.isAccessibilitySize ? .trailing : .leading
        )
    }

    @ViewBuilder
    private func qualityBlock(
        _ fit: CustomTableFittedFormulaPresenter.FittedFormula
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Text(fit.quality.displayLabel)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(qualityColor(fit.quality))
                Spacer(minLength: 8)
                Text("Worst \(signedStop(fit.worstAbsoluteStopError, signed: false))")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            .accessibilityIdentifier("custom-film-editor-fitted-formula-quality")

            if fit.isTwoAnchorExactFit {
                Text(CustomTableFittedFormulaPresenter.twoAnchorNote)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else if fit.quality != .good {
                Text(String(localized: "This formula misses the table by up to \(signedStop(fit.worstAbsoluteStopError, signed: false)). The table stays your reliable calculation."))
                    .font(.caption2)
                    .foregroundStyle(qualityColor(fit.quality))
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("custom-film-editor-fitted-formula-warning")
            }
        }
    }

    private func qualityColor(
        _ quality: CustomTableFittedFormulaPresenter.FitQuality
    ) -> Color {
        switch quality {
        case .good: return .green
        case .borderline: return .orange
        case .poor: return .red.opacity(0.85)
        }
    }

    // MARK: - Unavailable

    @ViewBuilder
    private func unavailableContent(
        _ reason: CustomTableFittedFormulaPresenter.Unavailable
    ) -> some View {
        let guidance = reason.guidance
        VStack(alignment: .leading, spacing: 10) {
            // Keep the formula-card identity so the section reads as the
            // same preview, just without a usable result.
            header
            Text("Tc = unavailable")
                .font(.footnote.monospaced())
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("custom-film-editor-fitted-formula-unavailable-expression")

            VStack(alignment: .leading, spacing: 6) {
                Text(CustomTableFittedFormulaPresenter.unavailableTitle)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.orange)
                Text(guidance.cause)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                if !guidance.recoveryActions.isEmpty {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Try")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.secondary)
                        ForEach(guidance.recoveryActions, id: \.self) { action in
                            Text("•  \(action)")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .accessibilityIdentifier("custom-film-editor-fitted-formula-recovery")
                }

                if guidance.tableRemainsReliable {
                    Text(CustomTableFittedFormulaPresenter.tableRemainsReliableNote)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .accessibilityIdentifier("custom-film-editor-fitted-formula-unavailable")
    }

    // MARK: - Formatting

    private func numeric(_ value: Double) -> String {
        CustomTableFittedFormulaPresenter.parameterText(value)
    }

    private func signedPercent(_ value: Double) -> String {
        String(format: "%+.0f%%", value)
    }

    private func signedStop(_ value: Double, signed: Bool = true) -> String {
        String(format: signed ? "%+.2f st" : "%.2f st", value)
    }
}
