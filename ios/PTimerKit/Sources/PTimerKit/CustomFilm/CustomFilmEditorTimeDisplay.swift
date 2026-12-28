// Copyright © 2026 Sangwook Han
// SPDX-License-Identifier: Apache-2.0

import Foundation
import PTimerCore

/// What an editor summary row shows for its form field, and whether that
/// is only the default of a blank field, which the row dims.
public struct CustomFilmEditorRowDisplayValue: Equatable {
    public enum Content: Equatable {
        case text(String)
        case time(ExposureTimeNotation)
    }

    public let content: Content
    public let isPlaceholder: Bool

    public init(_ content: Content, isPlaceholder: Bool = false) {
        self.content = content
        self.isPlaceholder = isPlaceholder
    }

    /// The row for a field that holds a duration. A time the parser reads
    /// shows in the shared exposure time notation. Anything it cannot read,
    /// or a time below zero, shows as typed so the photographer can compare
    /// it with the validation hint.
    ///
    /// `allowsUnlimited` is `true` only for the source range, where the
    /// validator accepts `Unlimited`.
    public static func duration(
        _ raw: String,
        placeholder: Content,
        allowsUnlimited: Bool = false
    ) -> CustomFilmEditorRowDisplayValue {
        switch CustomFilmDurationParser.parse(raw) {
        case .empty:
            return CustomFilmEditorRowDisplayValue(placeholder, isPlaceholder: true)
        case .seconds(let seconds) where seconds.isFinite && seconds >= 0:
            return CustomFilmEditorRowDisplayValue(.time(.entered(seconds: seconds)))
        case .unlimited where allowsUnlimited:
            return CustomFilmEditorRowDisplayValue(.text(String(localized: "Unlimited")))
        case .seconds, .unlimited, .none:
            return CustomFilmEditorRowDisplayValue(.text(raw.trimmingCharacters(in: .whitespacesAndNewlines)))
        }
    }
}

extension CustomFilmEditorFormState {
    /// The blank No correction row of a table: the suggested boundary once
    /// the first anchor parses.
    public var tableNoCorrectionPlaceholder: CustomFilmEditorRowDisplayValue.Content {
        defaultTableNoCorrectionSeconds.map { .time(ExposureTimeNotation(seconds: $0)) } ?? .text("—")
    }

    /// The read-only Source data row of a table.
    public var tableSourceRangeText: AttributedString {
        guard let seconds = derivedTableSourceRangeSeconds else {
            return AttributedString(localized: "Last anchor")
        }
        return AttributedString(
            localized: "Through \(ExposureTimeNotation(seconds: seconds).attributedText) · last anchor"
        )
    }
}

extension CustomFilmEditorPreviewPresenter.Row {
    public var meteredTime: ExposureTimeNotation { ExposureTimeNotation(seconds: meteredSeconds) }
    public var correctedTime: ExposureTimeNotation? { correctedSeconds.map { ExposureTimeNotation(seconds: $0) } }
}

extension CustomFilmEditorPreviewPresenter.ReferencePointRow {
    public var meteredTime: ExposureTimeNotation { ExposureTimeNotation(seconds: meteredSeconds) }
    public var formulaTime: ExposureTimeNotation? { formulaCorrectedSeconds.map { ExposureTimeNotation(seconds: $0) } }
    public var referenceTime: ExposureTimeNotation? {
        referenceCorrectedSeconds.map { ExposureTimeNotation(seconds: $0) }
    }
}

extension CustomTableFittedFormulaPresenter.FittedFormula {
    public var noCorrectionTime: ExposureTimeNotation { ExposureTimeNotation(seconds: noCorrectionThroughSeconds) }
    public var sourceRangeTime: ExposureTimeNotation { ExposureTimeNotation(seconds: sourceRangeThroughSeconds) }
}

extension CustomTableFittedFormulaPresenter.ComparisonRow {
    public var meteredTime: ExposureTimeNotation { ExposureTimeNotation(seconds: meteredSeconds) }
    public var sourceTime: ExposureTimeNotation { ExposureTimeNotation(seconds: sourceCorrectedSeconds) }
    public var fittedTime: ExposureTimeNotation { ExposureTimeNotation(seconds: fittedCorrectedSeconds) }
}
