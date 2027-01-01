// Copyright © 2026 Sangwook Han
// SPDX-License-Identifier: Apache-2.0

import SwiftUI
import PTimerKit
import PTimerCore

/// Result-section views for the Exposure Calculator. Hosts the
/// digital-mode block (one read), the film-mode 3-row hierarchy
/// (Adjusted Shutter / Reciprocity / Corrected Exposure), and the
/// shared timer-start affordance.

struct ResultSectionView: View {
    let isFilmWorkflowActive: Bool
    let calculationResult: Result<ExposureCalculationResult, ExposureCalculatorError>
    let filmModeExposureResultState: FilmModeExposureResultState?
    let canShowFilmDetails: Bool
    var adjustedShutterLabel = AdjustedShutterLabelState()
    var onNDOffPressChanged: (Bool) -> Void = { _ in }
    var onToggleNDOff: () -> Void = {}
    let canStartTimer: Bool
    let onStartTimer: () -> Void
    let onStartFilmAdjustedShutterTimer: () -> Void
    let onStartFilmCorrectedExposureTimer: () -> Void
    let onShowFilmDetails: () -> Void
    let style: ExposureWorkspaceMainLayoutStyle

    var body: some View {
        VStack(alignment: .leading, spacing: style.bodySpacing) {
            VStack(alignment: .leading, spacing: style.resultTopSpacerMinLength) {
                if isFilmWorkflowActive,
                   let filmModeExposureResultState {
                    FilmModeResultHierarchyView(
                        resultState: filmModeExposureResultState,
                        adjustedShutterLabel: adjustedShutterLabel,
                        labelAction: adjustedShutterLabelAction,
                        canShowDetails: canShowFilmDetails,
                        onStartAdjustedShutterTimer: onStartFilmAdjustedShutterTimer,
                        onStartCorrectedExposureTimer: onStartFilmCorrectedExposureTimer,
                        onShowDetails: onShowFilmDetails,
                        style: style
                    )
                } else if case .success(let result) = calculationResult {
                    DigitalModeResultView(
                        resultShutterSeconds: result.resultShutterSeconds,
                        adjustedShutterLabel: adjustedShutterLabel,
                        labelAction: adjustedShutterLabelAction,
                        canStartTimer: canStartTimer,
                        onStartTimer: onStartTimer,
                        style: style
                    )
                } else {
                    Text(primaryResultText)
                        .font(.title3.weight(.semibold))
                }

                if let validationMessage {
                    Divider()

                    Text(validationMessage)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, style.resultBlockPadding)
            .padding(.vertical, style.resultBlockVerticalPadding)
            .frame(
                maxWidth: .infinity,
                minHeight: isFilmWorkflowActive ? style.filmResultCardMinHeight : nil,
                alignment: .topLeading
            )
            .background(style.showsResultBlockFill ? Color(.secondarySystemBackground) : .clear)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .sectionCardStyle(style: style)
    }

    /// The Adjusted Shutter label as the ND off switch
    /// (FILTER-ND-OFF-003); nil while the ND wheels sum to zero.
    private var adjustedShutterLabelAction: ResultRowLabelAction? {
        guard adjustedShutterLabel.isPressable else { return nil }
        return ResultRowLabelAction(
            isEmphasized: adjustedShutterLabel.isNDOffShown,
            accessibilityLabel: adjustedShutterLabel.name,
            accessibilityValue: adjustedShutterLabel.accessibilityValue,
            accessibilityHint: String(localized: "Switches between the shutter with and without ND"),
            accessibilityIdentifier: "adjusted-shutter-nd-off-label",
            onPressChanged: onNDOffPressChanged,
            onActivate: onToggleNDOff
        )
    }

    private var primaryResultText: String {
        switch calculationResult {
        case .success(let result):
            return ExposureTimeNotation(seconds: result.resultShutterSeconds).fullText
        case .failure:
            return "Result unavailable"
        }
    }

    private var validationMessage: String? {
        switch calculationResult {
        case .success:
            return nil
        case .failure(let error):
            return error.errorDescription
        }
    }
}

private struct DigitalModeResultView: View {
    let resultShutterSeconds: TimeInterval
    let adjustedShutterLabel: AdjustedShutterLabelState
    let labelAction: ResultRowLabelAction?
    let canStartTimer: Bool
    let onStartTimer: () -> Void
    let style: ExposureWorkspaceMainLayoutStyle

    var body: some View {
        // PTIMER-172: No Film uses the same shared row + time notation
        // as Film mode — leading label, dominant right-aligned duration,
        // subdued seconds, trailing timer.
        ResultValueRow(
            title: adjustedShutterLabel.rowTitle,
            labelAction: labelAction,
            value: .duration(ExposureTimeNotation(seconds: resultShutterSeconds), color: .primary),
            valueAccessibilityIdentifier: "digital-result-primary",
            canStartTimer: canStartTimer,
            onStartTimer: onStartTimer,
            timerAccessibilityIdentifier: "digital-result-start-timer-button",
            timerAccessibilityLabel: String(localized: "Start timer from calculated result"),
            timerAccessibilityHint: String(localized: "Starts a timer using the calculated result"),
            layout: ResultRowLayout(style)
        )
    }
}

private struct FilmModeResultHierarchyView: View {
    let resultState: FilmModeExposureResultState
    let adjustedShutterLabel: AdjustedShutterLabelState
    let labelAction: ResultRowLabelAction?
    let canShowDetails: Bool
    let onStartAdjustedShutterTimer: () -> Void
    let onStartCorrectedExposureTimer: () -> Void
    let onShowDetails: () -> Void
    let style: ExposureWorkspaceMainLayoutStyle

    var body: some View {
        VStack(alignment: .leading, spacing: style.bodySpacing) {
            ResultValueRow(
                title: adjustedShutterLabel.rowTitle,
                labelAction: labelAction,
                value: .duration(
                    ExposureTimeNotation(seconds: resultState.adjustedShutterSeconds),
                    color: .primary.opacity(0.88)
                ),
                valueAccessibilityIdentifier: "adjusted-shutter-primary",
                canStartTimer: resultState.adjustedShutterAction.canStartTimer,
                onStartTimer: onStartAdjustedShutterTimer,
                timerAccessibilityIdentifier: "adjusted-shutter-start-timer-button",
                timerAccessibilityLabel: resultState.adjustedShutterAction.accessibilityLabel,
                timerAccessibilityHint: resultState.adjustedShutterAction.accessibilityHint,
                layout: ResultRowLayout(style)
            )

            Divider()

            FilmModeReciprocityStateRow(
                reciprocityState: resultState.reciprocityState,
                showsDetailsEntry: canShowDetails,
                onShowDetails: onShowDetails,
                style: style
            )

            Divider()

            FilmModeCorrectedExposureRow(
                correctedExposure: resultState.correctedExposure,
                actionState: resultState.correctedExposureAction,
                onStartTimer: onStartCorrectedExposureTimer,
                style: style
            )

        }
    }
}

/// Intentional two-line label for the shared result row (PTIMER-172).
/// The caller passes the two words separated by a newline ("Adjusted\n
/// Shutter"); the explicit break plus a fixed-width column keeps the
/// label stable and prevents it from competing with the value area.

private struct FilmModeReciprocityStateRow: View {
    let reciprocityState: FilmModeReciprocityStateDisplayState
    let showsDetailsEntry: Bool
    let onShowDetails: () -> Void
    let style: ExposureWorkspaceMainLayoutStyle

    var body: some View {
        // The longest states leave no room to grow in a narrow column.
        TextGrowingWhileWhole {
            row
        }
        .frame(minHeight: style.filmResultRowMinHeight, alignment: .center)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Reciprocity")
        .accessibilityValue(reciprocityState.badgeText)
        .accessibilityHint(reciprocityState.infoText)
    }

    private var row: some View {
        HStack(alignment: .center, spacing: 12) {
            Text("Reciprocity")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)

            Spacer(minLength: 12)

            if showsDetailsEntry {
                Button(action: onShowDetails) {
                    HStack(spacing: 8) {
                        Text(reciprocityState.badgeText)
                            .font(.footnote.weight(.semibold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                            .foregroundStyle(badgeForegroundColor)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(badgeBackgroundColor)
                            .clipShape(Capsule())
                            .accessibilityIdentifier("film-mode-reciprocity-badge")

                        if reciprocityState.showsInfoAffordance {
                            Image(systemName: "info.circle")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(.secondary)
                                .accessibilityIdentifier("film-mode-reciprocity-info")
                        }
                    }
                    .modifier(ReciprocityTargetPadding())
                    .padding(.leading, 8)
                    .padding(.trailing, 4)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("film-mode-reciprocity-details-button")
                .accessibilityLabel("Open reciprocity details")
                .accessibilityValue(reciprocityState.badgeText)
                .accessibilityHint(reciprocityState.infoText)
            } else {
                HStack(spacing: 8) {
                    Text(reciprocityState.badgeText)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(badgeForegroundColor)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(badgeBackgroundColor)
                        .clipShape(Capsule())
                        .accessibilityIdentifier("film-mode-reciprocity-badge")

                    if reciprocityState.showsInfoAffordance {
                        Image(systemName: "info.circle")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .accessibilityIdentifier("film-mode-reciprocity-info")
                    }
                }
            }
        }
    }

    private var badgeForegroundColor: Color {
        switch reciprocityState.tone {
        case .trusted:
            return Color(.systemGreen)
        case .measured:
            return Color(.systemBlue)
        case .caution:
            return Color(.systemOrange)
        case .limitedGuidance:
            return Color(.systemBrown)
        case .unsupported:
            return Color(.systemRed)
        }
    }

    private var badgeBackgroundColor: Color {
        switch reciprocityState.tone {
        case .trusted:
            return Color(.systemGreen).opacity(0.14)
        case .measured:
            return Color(.systemBlue).opacity(0.14)
        case .caution:
            return Color(.systemOrange).opacity(0.16)
        case .limitedGuidance:
            return Color(.systemBrown).opacity(0.14)
        case .unsupported:
            return Color(.systemRed).opacity(0.14)
        }
    }
}

/// Space above and below the Reciprocity badge inside its button, at the
/// text size the badge renders with.
private struct ReciprocityTargetPadding: ViewModifier {
    @Environment(\.dynamicTypeSize) private var textSize

    func body(content: Content) -> some View {
        content.padding(.vertical, ExposureWorkspaceMainLayoutStyle.reciprocityTargetPadding(at: textSize))
    }
}

private struct FilmModeCorrectedExposureRow: View {
    let correctedExposure: FilmModeCorrectedExposureDisplayState
    let actionState: FilmModeTimerActionState
    let onStartTimer: () -> Void
    let style: ExposureWorkspaceMainLayoutStyle

    var body: some View {
        // PTIMER-172: a quantified corrected exposure uses the same
        // single-line labeled row as Adjusted Shutter (duration +
        // optional seconds comparison + timer). Non-quantified states
        // stay compact — a short status sits inline with the label and
        // the long explanation lives in Reciprocity Details, so the
        // main card never grows to fit a wrapped sentence.
        ResultValueRow(
            title: String(localized: "Corrected\nExposure"),
            value: rowValue,
            valueAccessibilityIdentifier: "film-mode-corrected-exposure-primary",
            canStartTimer: actionState.canStartTimer,
            onStartTimer: onStartTimer,
            timerAccessibilityIdentifier: "corrected-exposure-start-timer-button",
            timerAccessibilityLabel: actionState.accessibilityLabel,
            timerAccessibilityHint: actionState.accessibilityHint,
            layout: ResultRowLayout(style)
        )
    }

    private var rowValue: ResultValueRow.Value {
        // Quantified → dominant duration + subdued seconds.
        // Non-quantified → a short status; the long explanation
        // stays in Reciprocity Details, never in the main card.
        if let notation = correctedExposure.notation {
            return .duration(notation, color: .primary)
        }
        return .status(text: correctedExposure.primaryText, color: nonQuantifiedColor)
    }

    private var nonQuantifiedColor: Color {
        switch correctedExposure.kind {
        case .limitedGuidance:
            return Color(.systemOrange)
        case .unsupported:
            return Color(.systemRed)
        case .noFilmSelected:
            return .secondary
        case .quantified:
            return .primary
        }
    }
}

private extension ResultRowLayout {
    /// Builds the reusable row layout from the app's workspace layout style.
    /// Keeps `ExposureWorkspaceMainLayoutStyle` in the app; the kit only sees
    /// the small config.
    init(_ style: ExposureWorkspaceMainLayoutStyle) {
        self.init(
            labelColumnWidth: style.resultLabelColumnWidth,
            primaryFont: style.unifiedResultPrimaryFont,
            secondsColumnWidth: style.resultSecondsColumnWidth,
            rowMinHeight: style.filmResultRowMinHeight,
            timerAction: TimerActionMetrics(
                diameter: style.timerActionSize,
                iconPointSize: style.timerActionIconSize
            )
        )
    }
}
