// Copyright © 2026 Sangwook Han
// SPDX-License-Identifier: Apache-2.0

import Foundation
import PTimerCore

/// Pure presenter for the Film Details vocabulary surface: badge text,
/// tone mapping, summary text, summary detail text, status text, and
/// the guidance-explanation fallback. Splitting these out of
/// `FilmModeDetailsPresenter` keeps the per-state wording (no
/// correction / formula-derived / limited guidance / beyond source
/// range / outside guidance / unofficial caveat) in one place so a
/// new film or profile cannot drift the user-facing copy across
/// surfaces.
public struct ReciprocityDetailsVocabularyPresenter {
    public init() {}

    // MARK: - Reciprocity state

    /// Top-level reciprocity state used by both the Main film row
    /// badge chip and the Details summary block.
    public func reciprocityStateDisplayState(
        for bindingState: FilmModeReciprocityBindingState
    ) -> FilmModeReciprocityStateDisplayState {
        // PTIMER-169: a manufacturer stop signal ("64 sec is not
        // recommended.") leads the info text once the metered exposure
        // reaches its boundary, so the published warning is visible at
        // the point of use rather than only inside Film Details.
        let explanation = guidanceExplanation(for: bindingState.presentation)
        let infoText = manufacturerStopSignalText(for: bindingState)
            .map { "\($0) \(explanation)" } ?? explanation
        return FilmModeReciprocityStateDisplayState(
            badgeText: badgeText(for: bindingState),
            tone: tone(for: bindingState),
            infoText: infoText,
            showsInfoAffordance: true
        )
    }

    /// Manufacturer stop-signal sentence for the current metered
    /// exposure, or `nil` when no `notRecommended` boundary has been
    /// reached. Deliberately scoped to the beyond-source-range
    /// (`unsupported`) presentation state: every shipped boundary sits
    /// past its profile's published source range, so that is the only
    /// state where the boundary context applies — no-correction and
    /// in-range derived results must not grow the warning
    /// speculatively. When several boundaries have been passed, only
    /// the FIRST reached message surfaces; a multi-warning UI is out
    /// of scope for PTIMER-169. Presentation-only — reads the
    /// profile's source evidence, never the calculation path.
    public func manufacturerStopSignalText(
        for bindingState: FilmModeReciprocityBindingState
    ) -> String? {
        guard bindingState.presentation.category == .unsupported else { return nil }
        return ReciprocitySourceEvidenceClassifier.reachedStopSignalMessages(
            in: bindingState.profile,
            meteredExposureSeconds: bindingState.policyResult.meteredExposureSeconds
        ).first.map { String(localized: "Manufacturer guidance: \($0)") }
    }

    /// Both Main (reciprocity badge chip) and Detail (Current Result
    /// status line) read from the same wording set so the same
    /// calculation state never produces two different labels across
    /// surfaces.
    public func badgeText(for bindingState: FilmModeReciprocityBindingState) -> String {
        switch bindingState.presentation.category {
        case .noCorrection:
            return String(localized: "No correction")
        case .formulaDerived:
            // Photographer-authored profiles read as "Custom formula"
            // / "Custom table" (method/authority wording) so the badge
            // does not look like the warning copy used for official
            // profiles. The basis distinguishes the two custom
            // calculation kinds (PTIMER-178).
            if bindingState.profile.source.authority == .userDefined {
                return bindingState.policyResult.metadata.basis == .tableLogLogDerived
                    ? String(localized: "Custom table")
                    : String(localized: "Custom formula")
            }
            // The official log-log table model is table-derived, not a
            // closed-form formula (PTIMER-159).
            if bindingState.policyResult.metadata.basis == .tableLogLogDerived {
                return String(localized: "Table-derived")
            }
            return String(localized: "Formula-derived")
        case .limitedGuidance:
            return String(localized: "No quantified prediction")
        case .unsupported:
            // Source-range-backed profiles (converted formula + source
            // evidence, or the log-log table model) surface as "Beyond
            // source range" — the canonical wording shared with the
            // Detail status line.
            if bindingState.profile.presentsBeyondSourceRange
                || bindingState.profile.source.authority == .userDefined {
                return String(localized: "Beyond source range")
            }
            return bindingState.policyResult.correctedExposureSeconds != nil
                ? String(localized: "Outside guidance")
                : String(localized: "No corrected value")
        }
    }

    /// Tone mapping used by the Main badge chip and the Detail status
    /// line. The badge tone follows CALCULATION status first; source
    /// authority / confidence is communicated through the model label,
    /// the unofficial caveat, and the Source metadata, not the tone.
    ///
    /// - `No correction` is a normal, safe outcome — nothing was
    ///   changed — so it always reads as success (green / `.trusted`),
    ///   independent of source authority.
    /// - A successful in-range derived value (`Formula-derived` /
    ///   `Table-derived`) reads as `.measured` (blue); it is never
    ///   downgraded to `.caution` purely because the source is
    ///   unofficial, app-derived, or a medium-confidence community
    ///   table (PTIMER-84 custom formulas, PTIMER-164's Ohzart table).
    /// - `Beyond source range` and limited-guidance / unsupported
    ///   states keep their stronger caution / unsupported tone.
    public func tone(for bindingState: FilmModeReciprocityBindingState) -> FilmModeReciprocityStateTone {
        let baseTone = tone(for: bindingState.presentation.badgeStyle)
        switch bindingState.presentation.category {
        case .noCorrection:
            return .trusted
        case .formulaDerived:
            return baseTone == .caution ? .measured : baseTone
        case .limitedGuidance, .unsupported:
            return baseTone
        }
    }

    public func tone(for badgeStyle: ReciprocityConfidenceBadgeStyle) -> FilmModeReciprocityStateTone {
        switch badgeStyle {
        case .trusted:
            return .trusted
        case .measured:
            return .measured
        case .caution:
            return .caution
        case .limitedGuidance:
            return .limitedGuidance
        case .unsupported:
            return .unsupported
        }
    }

    // MARK: - Summary

    public func summaryText(
        for bindingState: FilmModeReciprocityBindingState,
        calculationResult: Result<ExposureCalculationResult, ExposureCalculatorError>
    ) -> String {
        let metadata = bindingState.policyResult.metadata

        switch metadata.basis {
        case .officialThresholdNoCorrection:
            if case .success(let result) = calculationResult {
                // Drawn on the condensed summary line only (EXPOSURE-065).
                let notation = ExposureTimeNotation(seconds: result.resultShutterSeconds)
                return String(localized: "No correction at \(notation.shortText)")
            }
            return String(localized: "No correction in the supported range")
        case .formulaDerived:
            return String(localized: "Formula-based correction on the active curve")
        case .tableLogLogDerived:
            // The table can be official (FOMA) or an unofficial
            // community source (Ohzart); the wording must not call a
            // community table "official".
            switch bindingState.profile.source.authority {
            case .official:
                return String(localized: "Log-log interpolation of the official table")
            case .unofficial:
                return String(localized: "Log-log interpolation of the community table")
            case .userDefined, .unknown:
                return String(localized: "Log-log interpolation of the source table")
            }
        case .limitedGuidanceNoQuantifiedPrediction:
            return String(localized: "Beyond published no-correction range")
        case .unsupportedOutOfPolicyRange:
            return bindingState.profile.presentsBeyondSourceRange
                ? String(localized: "Beyond source range")
                : String(localized: "Outside supported reciprocity range")
        }
    }

    public func summaryDetailText(
        for bindingState: FilmModeReciprocityBindingState
    ) -> String? {
        // Unofficial profiles must lead with their authority caveat —
        // the user has to recognize "Not a Kodak-published profile"
        // before trusting the prediction. The caveat takes precedence
        // over the per-state copy below so a formula-derived numeric
        // result does not read like manufacturer guidance just because
        // the calculation produced a value.
        if bindingState.profile.source.authority == .unofficial,
           let caveat = unofficialProfileAuthorityCaveat(for: bindingState.profile) {
            return caveat
        }
        // Custom (user-defined) profiles render their provenance
        // as a dedicated section *below* the graph (see
        // `FilmModeDetailsPresenter.customProfileSection`), not as
        // detail text in the top result card. The top card stays
        // focused on adjusted shutter / corrected exposure /
        // status, matching the preset Details hierarchy.
        if bindingState.profile.source.authority == .userDefined {
            if bindingState.presentation.category == .unsupported,
               bindingState.policyResult.correctedExposureSeconds != nil,
               bindingState.profile.usesTableInterpolation {
                return tableBeyondSourceRangeDetailText(for: bindingState.profile)
            }
            return nil
        }

        switch bindingState.presentation.category {
        case .unsupported:
            let genericDetail: String
            if bindingState.policyResult.correctedExposureSeconds != nil {
                if bindingState.profile.usesTableInterpolation {
                    genericDetail = tableBeyondSourceRangeDetailText(for: bindingState.profile)
                } else if bindingState.profile.isConvertedFormulaProfile {
                    genericDetail = String(localized: "Current input is beyond the manufacturer source range. The corrected value is a formula prediction past the published reference.")
                } else {
                    genericDetail = String(localized: "Current input is outside manufacturer guidance. The corrected value is a formula prediction outside the supported range.")
                }
            } else {
                genericDetail = String(localized: "Current input is outside the supported range and no quantified corrected point is available.")
            }
            // PTIMER-169: lead with the manufacturer's own stop signal
            // when the metered exposure has reached a not-recommended
            // boundary, so the published warning is not hidden behind
            // the generic beyond-source-range copy.
            if let stopSignal = manufacturerStopSignalText(for: bindingState) {
                return "\(stopSignal) \(genericDetail)"
            }
            return genericDetail
        case .limitedGuidance:
            return String(localized: "No official quantified prediction is available beyond this range.")
        case .noCorrection, .formulaDerived:
            return nil
        }
    }

    private func tableBeyondSourceRangeDetailText(for profile: ReciprocityProfile) -> String {
        switch profile.source.authority {
        case .official:
            return String(localized: "Current input is beyond the published source table. The corrected value is extrapolated past the official anchors.")
        case .unofficial:
            return String(localized: "Current input is beyond this table's source range. The corrected value is extrapolated past the last community table anchor.")
        case .userDefined, .unknown:
            return String(localized: "Current input is beyond this table's source range. The corrected value is extrapolated past the last table anchor.")
        }
    }

    /// First non-empty profile-level note for an unofficial-authority
    /// profile (e.g. Portra 400 unofficial's "Unofficial practical
    /// approximation. Not a Kodak-published profile."). Used as the
    /// Details summary detail line so the lower-authority warning is
    /// visible right under the badge without depending on the
    /// calculation state.
    public func unofficialProfileAuthorityCaveat(for profile: ReciprocityProfile) -> String? {
        for note in profile.notes {
            if let normalized = normalizedDetailText(note) {
                return normalized
            }
        }
        return nil
    }

    // MARK: - Subtitle authority label

    // MARK: - Status text

    /// Short fixed-vocabulary status text used by the Current Result
    /// block. Reuses the Main badge wording so the same calculation
    /// state never reads differently across surfaces.
    ///
    /// Status describes the calculation/policy state only. The
    /// visible-graph-range condition is a viewport affordance — the
    /// orange edge triangle and the graph description line already
    /// communicate that the current value sits outside the visible
    /// domain. For every formula-backed profile (converted formula
    /// profiles like Provia 100F *and* unofficial practical formula
    /// profiles like Portra 400 unofficial), the status text stays
    /// anchored to the calculation basis (e.g. "Formula-derived",
    /// "Beyond source range") so an unofficial-formula result is not
    /// silently relabeled as a viewport state when its corrected
    /// exposure overflows the graph's t3 ceiling. Non-formula (Kodak
    /// limited-guidance) profiles do not render a graph at all
    /// (`FilmDetailsGraphKindInvariantTests`), so the visible-range
    /// branch never fires for them — the early-return below only
    /// matters as a defensive guard against future profile shapes.
    public func statusText(
        for bindingState: FilmModeReciprocityBindingState,
        graph: FilmModeDetailsGraphDisplayState?
    ) -> String {
        if !profileUsesFormula(bindingState.profile) {
            if graph?.isBeyondVisibleRange == true {
                return String(localized: "Beyond visible graph range")
            }
            if graph?.isBelowVisibleRange == true {
                return String(localized: "Below visible graph range")
            }
        }
        return badgeText(for: bindingState)
    }

    // MARK: - Corrected exposure note

    /// Detail text rendered under the Corrected Exposure value when
    /// the value is non-numeric (limited-guidance / unsupported /
    /// no-film). Numeric values render without a note.
    public func correctedExposureDetailText(
        for correctedExposure: FilmModeCorrectedExposureDisplayState
    ) -> String? {
        guard !correctedExposure.usesNumericExposure else {
            return nil
        }

        switch correctedExposure.kind {
        case .noFilmSelected:
            return correctedExposure.secondaryText
        case .quantified:
            return correctedExposure.secondaryText
        case .limitedGuidance:
            return correctedExposure.secondaryText
        case .unsupported:
            return correctedExposure.secondaryText
        }
    }

    // MARK: - Guidance explanation fallback

    public func guidanceExplanation(for presentation: ReciprocityConfidencePresentation) -> String {
        let explanation = presentation.supportingNotes.first ?? presentation.defaultExplanation
        let trimmedExplanation = explanation.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !trimmedExplanation.isEmpty else {
            return String(localized: "See reciprocity guidance")
        }

        return trimmedExplanation
    }

    // MARK: - Helpers

    // MARK: - Custom provenance

    /// Structured provenance section for a `.userDefined`-
    /// authority profile. Renders below the graph as a regular
    /// Details section card (one row per fact) so the top result
    /// card stays focused on Adjusted / Corrected / Status,
    /// matching the preset Details hierarchy.
    ///
    /// Returns `nil` for non-userDefined profiles or when nothing
    /// useful can be derived (e.g. a malformed custom profile).
    public func customProfileSection(
        film: FilmIdentity,
        profile: ReciprocityProfile
    ) -> FilmModeDetailsSectionState? {
        guard profile.source.authority == .userDefined else { return nil }

        // The formula itself is already shown as the Reciprocity
        // Graph title (the canonical display position for a custom
        // profile's formula). Repeating it as a row here would
        // print the same expression twice on the Details sheet, so
        // this section carries only the surrounding provenance —
        // Source / Range / Notes / Reference URL — that the graph
        // does not already convey.
        var rows: [FilmModeDetailsRowState] = []
        if let sourceType = profile.userMetadata?.customSourceType
            ?? film.userMetadata?.customSourceType {
            rows.append(FilmModeDetailsRowState(
                title: String(localized: "Source"),
                value: sourceType.displayLabel
            ))
        }
        let rangeLines = customRangeLines(profile: profile)
        if let firstLine = rangeLines.first {
            rows.append(FilmModeDetailsRowState(
                title: String(localized: "Range"),
                attributedValue: rangeLines.dropFirst().reduce(firstLine) { $0 + AttributedString("\n") + $1 }
            ))
        }
        let trimmedNotes = collectedCustomNotes(film: film, profile: profile)
        if !trimmedNotes.isEmpty {
            rows.append(FilmModeDetailsRowState(
                title: String(localized: "Notes"),
                value: trimmedNotes.joined(separator: "\n")
            ))
        }
        if let urlString = profile.userMetadata?.referenceURL
            ?? film.userMetadata?.referenceURL,
           !urlString.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let destination = URL(string: urlString.trimmingCharacters(in: .whitespacesAndNewlines))
            rows.append(FilmModeDetailsRowState(
                title: String(localized: "Reference"),
                value: urlString,
                destinationURL: destination
            ))
        }
        guard !rows.isEmpty else { return nil }
        return FilmModeDetailsSectionState(title: String(localized: "Custom profile"), rows: rows)
    }

    private func collectedCustomNotes(
        film: FilmIdentity,
        profile: ReciprocityProfile
    ) -> [String] {
        let profileNotes = profile.userMetadata?.notes ?? []
        let filmNotes = film.userMetadata?.notes ?? []
        return (profileNotes + filmNotes).compactMap { note in
            let trimmed = note.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : trimmed
        }
    }

    /// Multi-line summary for a `.userDefined`-authority profile.
    /// Each line is a single fact (source type, formula, range,
    /// note) so the Details sheet renders a scannable provenance
    /// block. Returns `nil` only when nothing useful can be
    /// derived — the caller falls back to the per-state copy.
    ///
    /// Remains available for timer identity snapshots and tests
    /// but is no longer rendered in the Details sheet's top
    /// card — see `customProfileSection` for the in-sheet
    /// rendering.
    public func customProvenanceText(
        film: FilmIdentity,
        profile: ReciprocityProfile
    ) -> String? {
        var lines: [String] = []
        if let sourceType = profile.userMetadata?.customSourceType
            ?? film.userMetadata?.customSourceType {
            lines.append(String(localized: "Source: \(sourceType.displayLabel)"))
        }
        if let formulaText = TimerStartComposer.customProfileFormulaText(profile: profile) {
            lines.append("Formula: \(formulaText)")
        } else if let calculationText = TimerStartComposer.customProfileCalculationText(profile: profile) {
            // Table profiles have no equation; the calculation line
            // is self-describing ("Custom table · 3 anchors").
            lines.append(calculationText)
        }
        // The new wording reads as standalone facts ("No correction
        // through 1s", "Source range through 04:00 (240s)"), so they are
        // appended directly without a "Range:" prefix — each line
        // already names the concept it carries.
        lines.append(contentsOf: customRangeLines(profile: profile).map(\.plainText))
        let profileNotes = profile.userMetadata?.notes ?? []
        let filmNotes = film.userMetadata?.notes ?? []
        for note in (profileNotes + filmNotes) {
            let trimmed = note.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            lines.append(trimmed)
        }
        return lines.isEmpty ? nil : lines.joined(separator: "\n")
    }

    /// Two-line Range wording for the custom-profile Details
    /// section. Returns each line as a standalone fact so the view
    /// can either join them with a newline (Details Range row) or
    /// append them directly to a wider provenance summary
    /// (`customProvenanceText`). Empty when no formula or threshold
    /// rule supplies a no-correction boundary.
    ///
    /// Wording:
    /// - `No correction through 1s`
    /// - `Source range through 04:00 (240s)`  (finite source range), or
    /// - `Source range unlimited`   (formula extrapolates upward
    ///   without bound)
    public func customRangeLines(profile: ReciprocityProfile) -> [AttributedString] {
        // The shared formula carries the no-correction and
        // source-range boundaries on itself; a custom table rule
        // carries its own pair (PTIMER-178). Prefer the formula's
        // fields, then the table rule's; fall back to a threshold
        // rule only when one is present (some preset shapes may
        // surface through this branch).
        let formulaRule = profile.rules.compactMap { rule -> FormulaReciprocityRule? in
            if case .formula(let f) = rule { return f }
            return nil
        }.first
        let tableRule = profile.rules.compactMap { rule -> TableInterpolationReciprocityRule? in
            if case .tableInterpolation(let t) = rule { return t }
            return nil
        }.first
        let thresholdMax = profile.rules.compactMap { rule -> Double? in
            if case .threshold(let t) = rule { return t.noCorrectionRange.maximumSeconds }
            return nil
        }.first
        let noCorrection = formulaRule?.formula.noCorrectionThroughSeconds
            ?? tableRule?.noCorrectionThroughSeconds
            ?? thresholdMax
        guard let noCorrection else { return [] }

        var lines: [AttributedString] = []
        lines.append(AttributedString(localized: "No correction through \(Self.enteredTime(noCorrection))"))
        if let sourceRangeThrough = formulaRule?.formula.sourceRangeThroughSeconds {
            lines.append(AttributedString(localized: "Source range through \(Self.enteredTime(sourceRangeThrough))"))
        } else if formulaRule != nil {
            // Formula profiles without a finite source range
            // extrapolate without bound — the Details surface
            // should still surface this fact so the user reads the
            // confidence boundary rather than its absence.
            lines.append(AttributedString(localized: "Source range unlimited"))
        } else if let tableRule {
            // A table's source range is always finite (the last
            // anchor's metered time).
            lines.append(AttributedString(localized: "Source range through \(Self.enteredTime(tableRule.sourceRangeThroughSeconds))"))
        }
        return lines
    }

    private static func enteredTime(_ seconds: Double) -> AttributedString {
        ExposureTimeNotation.entered(seconds: seconds).attributedText
    }

    private func profileUsesFormula(_ profile: ReciprocityProfile) -> Bool {
        profile.rules.contains(where: {
            if case .formula = $0 { return true }
            return false
        })
    }

    private func normalizedDetailText(_ text: String?) -> String? {
        guard let text else {
            return nil
        }

        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
