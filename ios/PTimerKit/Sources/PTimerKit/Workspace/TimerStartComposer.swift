// Copyright © 2026 Sangwook Han
// SPDX-License-Identifier: Apache-2.0

import Foundation
import PTimerCore

/// Pure value composer for a timer start event. Produces the
/// display name, basis summary, and captured-identity metadata
/// that flow into `TimerWorkspaceModel.startTimer(...)`. Holds no
/// child model references; receives every fact through `Input`.
public struct TimerStartComposer {

    public enum Source {
        case digitalResult
        case filmAdjustedShutter
        case filmCorrectedExposure
        case targetShutter
        /// Manual timer entry — a precomputed shutter passed in by
        /// an external caller. Skips identity capture so the timer
        /// neither inherits the active slot nor any exposure source.
        case manual

        /// Public exposure-source axis recorded on the started timer.
        /// `nil` for manual timers so UI surfaces fall back to the
        /// order-based marker.
        public var timerExposureSource: ExposureTimerSource? {
            switch self {
            case .digitalResult: return .digitalResult
            case .filmAdjustedShutter: return .filmAdjustedShutter
            case .filmCorrectedExposure: return .filmCorrectedExposure
            case .targetShutter: return .targetShutter
            case .manual: return nil
            }
        }

        /// True when the start path stamps the timer with the active
        /// camera-slot + film + exposure-source identity. Manual
        /// timers explicitly skip identity capture.
        public var capturesCalculatorIdentity: Bool {
            switch self {
            case .digitalResult, .filmAdjustedShutter, .filmCorrectedExposure, .targetShutter:
                return true
            case .manual:
                return false
            }
        }
    }

    public struct Input {
        public let targetDuration: TimeInterval
        public let result: ExposureCalculationResult?
        public let filmModeResult: FilmModeExposureResultState?
        public let source: Source
        public let selectedPresetFilm: FilmIdentity?
        public let selectedProfileOverride: ReciprocityProfile?
        public let activeCameraSlot: CameraSlotIdentity?
        public let targetShutterSeconds: TimeInterval?
        /// The active camera's mixed Filter Stack summary at start time,
        /// captured only for calculator-bound sources.
        public let filterSummary: [FilterSummaryEntry]?
        public init(targetDuration: TimeInterval, result: ExposureCalculationResult?, filmModeResult: FilmModeExposureResultState?, source: Source, selectedPresetFilm: FilmIdentity?, selectedProfileOverride: ReciprocityProfile?, activeCameraSlot: CameraSlotIdentity?, targetShutterSeconds: TimeInterval?, filterSummary: [FilterSummaryEntry]? = nil) {
            self.targetDuration = targetDuration
            self.result = result
            self.filmModeResult = filmModeResult
            self.source = source
            self.selectedPresetFilm = selectedPresetFilm
            self.selectedProfileOverride = selectedProfileOverride
            self.activeCameraSlot = activeCameraSlot
            self.targetShutterSeconds = targetShutterSeconds
            self.filterSummary = filterSummary
        }
    }

    public struct Payload {
        public let name: String
        public let basisSummary: String
        public let cameraSlot: CameraSlotIdentity?
        public let filmDisplayName: String?
        public let filmProfileQualifier: String?
        /// Display label of the selected reciprocity model captured at
        /// start (PTIMER-171). Non-nil only when the user chose a
        /// non-default model whose identity the authority qualifier
        /// alone cannot carry — see `compose` for the derivation rule.
        public let selectedModelLabel: String?
        public let exposureSource: ExposureTimerSource?
        public let isOutsideManufacturerGuidance: Bool
        public let customProfileSummary: String?
        /// Structured ND/exposure-basis values captured at start
        /// (PTIMER-187). The timer card renders its basis line from
        /// these in the current ND notation mode rather than from a
        /// precomposed string.
        public let ndStops: Double?
        public let baseShutterSeconds: TimeInterval?
        public let adjustedShutterSeconds: TimeInterval?
        /// Immutable per-wheel filter summary captured at start (Filter
        /// Set contract): source kind, Filter Set and item identity and
        /// names, original value and unit, canonical stops, calculation
        /// mode, and contributed stops. `nil` for manual timers.
        public let filterSummary: [FilterSummaryEntry]?
        /// Human-readable, start-time reference string built from the
        /// summary (FILTER-PERSIST-003). Descriptive only; stored so
        /// later inventory edits never rewrite it.
        public let filterReferenceText: String?
        public init(name: String, basisSummary: String, cameraSlot: CameraSlotIdentity?, filmDisplayName: String?, filmProfileQualifier: String?, selectedModelLabel: String?, exposureSource: ExposureTimerSource?, isOutsideManufacturerGuidance: Bool, customProfileSummary: String?, ndStops: Double? = nil, baseShutterSeconds: TimeInterval? = nil, adjustedShutterSeconds: TimeInterval? = nil, filterSummary: [FilterSummaryEntry]? = nil, filterReferenceText: String? = nil) {
            self.name = name
            self.basisSummary = basisSummary
            self.cameraSlot = cameraSlot
            self.filmDisplayName = filmDisplayName
            self.filmProfileQualifier = filmProfileQualifier
            self.selectedModelLabel = selectedModelLabel
            self.exposureSource = exposureSource
            self.isOutsideManufacturerGuidance = isOutsideManufacturerGuidance
            self.customProfileSummary = customProfileSummary
            self.ndStops = ndStops
            self.baseShutterSeconds = baseShutterSeconds
            self.adjustedShutterSeconds = adjustedShutterSeconds
            self.filterSummary = filterSummary
            self.filterReferenceText = filterReferenceText
        }
    }

    public init() {}

    public func compose(_ input: Input) -> Payload {
        let name = makeName(input)
        let basisSummary = makeBasisSummary(input)

        let captured = input.source.capturesCalculatorIdentity
        let activeFilm = captured ? input.selectedPresetFilm : nil
        // For preset films the user may have toggled an Unofficial
        // override; for custom films the FilmIdentity is
        // self-contained — there is no override and the single
        // user-defined profile drives the identity. Reaching for
        // `film.profiles.first` covers that case so a custom timer
        // captures the profile name + formula even when the user
        // never touched a profile picker.
        let activeProfile: ReciprocityProfile? = {
            guard captured else { return nil }
            if let override = input.selectedProfileOverride {
                return override
            }
            return input.selectedPresetFilm?.profiles.first
        }()
        let filmProfileQualifier = activeProfile.flatMap { profile -> String? in
            switch profile.source.authority {
            case .unofficial: return "Unofficial"
            case .userDefined: return "Custom"
            case .official, .unknown: return nil
            }
        }
        let customProfileSummary: String? = {
            guard let activeProfile, activeProfile.source.authority == .userDefined else {
                return nil
            }
            return Self.customProfileSummary(film: activeFilm, profile: activeProfile)
        }()

        // PTIMER-171: snapshot the selected model's display label so a
        // timer started from a non-default model under a multi-model
        // film stays distinguishable after start / restore / clone.
        // Only a deliberate override produces a label — nil means "the
        // film's default model", which keeps default-path timers
        // rendering exactly as before. Lower-authority overrides
        // without a source-named `selectorLabel` stay nil too: their
        // identity is already carried by the Unofficial / Custom
        // qualifier, and an official-looking name must not displace
        // that caution.
        let selectedModelLabel: String? = {
            guard captured, let override = input.selectedProfileOverride else {
                return nil
            }
            if let selectorLabel = override.selectorLabel?
                .trimmingCharacters(in: .whitespacesAndNewlines),
               !selectorLabel.isEmpty {
                return selectorLabel
            }
            switch override.source.authority {
            case .official:
                let trimmedName = override.name.trimmingCharacters(in: .whitespacesAndNewlines)
                return trimmedName.isEmpty ? nil : trimmedName
            case .unofficial, .userDefined, .unknown:
                return nil
            }
        }()

        // Outside-manufacturer-guidance applies only on the corrected
        // exposure start path. Adjusted-shutter / target-shutter
        // timers reflect calculator inputs, not the reciprocity
        // policy, so they never inherit this basis.
        let isOutsideManufacturerGuidance: Bool
        if input.source == .filmCorrectedExposure {
            isOutsideManufacturerGuidance =
                input.filmModeResult?.correctedExposureAction.isOutsideManufacturerGuidance == true
        } else {
            isOutsideManufacturerGuidance = false
        }

        // Structured basis values (PTIMER-187). The reciprocity-adjusted
        // shutter is captured only when a film-mode result exists — the
        // basis line shows it as `Adj` for corrected/target timers, where
        // it is an intermediate distinct from the final timer duration.
        let ndStops = input.result?.ndStep.stops
        let baseShutterSeconds = input.result?.baseShutterSeconds
        let adjustedShutterSeconds: TimeInterval? = input.filmModeResult != nil
            ? input.result?.resultShutterSeconds
            : nil
        // The immutable filter record (Filter Set contract): captured
        // only for calculator-bound sources with a result.
        let filterSummary = captured && input.result != nil ? input.filterSummary : nil

        return Payload(
            name: name,
            basisSummary: basisSummary,
            cameraSlot: captured ? input.activeCameraSlot : nil,
            filmDisplayName: activeFilm?.canonicalStockName,
            filmProfileQualifier: filmProfileQualifier,
            selectedModelLabel: selectedModelLabel,
            exposureSource: input.source.timerExposureSource,
            isOutsideManufacturerGuidance: isOutsideManufacturerGuidance,
            customProfileSummary: customProfileSummary,
            ndStops: ndStops,
            baseShutterSeconds: baseShutterSeconds,
            adjustedShutterSeconds: adjustedShutterSeconds,
            filterSummary: filterSummary,
            filterReferenceText: filterSummary.flatMap(FilterSummaryReferencePresenter.referenceText(for:))
        )
    }

    /// Bundles the identifying facts of a custom profile (name,
    /// ISO, source type, formula) into one `·`-joined string
    /// suitable for the timer card's secondary line. Persisted on
    /// the snapshot so a later deletion of the source profile
    /// cannot strip the timer of its provenance.
    ///
    /// Returns `nil` only when *every* contributing segment is
    /// missing, which would imply a malformed custom profile —
    /// callers may render the qualifier alone in that edge case.
    public static func customProfileSummary(
        film: FilmIdentity?,
        profile: ReciprocityProfile
    ) -> String? {
        var segments: [String] = []
        let trimmedName = profile.name.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedName.isEmpty {
            segments.append(trimmedName)
        }
        if let film, film.iso > 0 {
            segments.append("ISO \(film.iso)")
        }
        if let sourceType = profile.userMetadata?.customSourceType
            ?? film?.userMetadata?.customSourceType {
            segments.append(sourceType.displayLabel)
        }
        if let calculationText = customProfileCalculationText(profile: profile) {
            segments.append(calculationText)
        }
        return segments.isEmpty ? nil : segments.joined(separator: " · ")
    }

    /// Calculation-identity segment of the custom-profile summary:
    /// the rendered formula for a formula profile, or the table
    /// kind plus anchor count for a table profile (PTIMER-178) —
    /// e.g. `Custom table · 3 anchors` — so a timer card always
    /// distinguishes which calculation kind produced the result
    /// even after the source profile is deleted.
    public static func customProfileCalculationText(
        profile: ReciprocityProfile
    ) -> String? {
        if let formulaText = customProfileFormulaText(profile: profile) {
            return formulaText
        }
        for rule in profile.rules {
            if case .tableInterpolation(let tableRule) = rule {
                let count = tableRule.anchors.count
                let noun = count == 1 ? String(localized: "anchor") : String(localized: "anchors")
                return String(localized: "Custom table · \(count) \(noun)")
            }
        }
        return nil
    }

    /// Compact, human-readable rendering of a `.userDefined`
    /// profile's formula. Custom profiles share the
    /// `ReciprocityFormula` schema with shipped presets, so the
    /// same `FormulaEquationFormatter` produces the editor
    /// preview text, the Reciprocity Details graph title, the
    /// Details provenance line, and the timer identity snapshot.
    /// Returns `nil` only when the profile lacks a formula rule —
    /// defensive only, every well-formed custom profile satisfies
    /// the shape.
    public static func customProfileFormulaText(profile: ReciprocityProfile) -> String? {
        for rule in profile.rules {
            if case .formula(let formulaRule) = rule {
                return FormulaEquationFormatter.userFacingText(for: formulaRule.formula)
            }
        }
        return nil
    }

    private static func trim(_ value: Double) -> String {
        // Render with up to 2 decimals, drop trailing zeros so
        // round values stay short ("1.3" not "1.30") while
        // preserving precision for non-round ones.
        let formatted = String(format: "%.2f", value)
        var trimmed = formatted
        while trimmed.contains(".") && (trimmed.hasSuffix("0") || trimmed.hasSuffix(".")) {
            trimmed.removeLast()
            if trimmed.hasSuffix(".") {
                trimmed.removeLast()
                break
            }
        }
        return trimmed
    }

    // MARK: - Name

    /// The card title is the camera/film identity and the basis line
    /// owns the ND value, so the name carries no ND token (PTIMER-187).
    /// It stays a duration-tagged fallback used only by surfaces
    /// without an identity snapshot (e.g. VoiceOver / the legacy dock).
    private func makeName(_ input: Input) -> String {
        // Without a quantified result there is nothing to name but the time.
        let namesIdentity = input.result != nil
            && (input.source != .filmCorrectedExposure
                || input.filmModeResult?.hasQuantifiedCorrectedExposure == true)
        return Self.name(
            source: namesIdentity ? input.source.timerExposureSource : nil,
            filmName: input.selectedPresetFilm?.canonicalStockName,
            seconds: input.targetDuration
        )
    }

    /// Name of a timer started without a calculation.
    public static func defaultName(seconds: TimeInterval) -> String {
        name(source: nil, filmName: nil, seconds: seconds)
    }

    private static func name(
        source: ExposureTimerSource?,
        filmName: String?,
        seconds: TimeInterval
    ) -> String {
        "\(identityText(source: source, filmName: filmName)) - \(ExposureTimeNotation(seconds: seconds).fullText)"
    }

    /// The part of a timer's name before its time: `T-MAX 100`,
    /// `T-MAX 100 · Target`, `Target` or `Timer`. The Lock Screen shows it
    /// beside a time of its own. `bundle` is a language seam for tests.
    static func identityText(
        source: ExposureTimerSource?,
        filmName: String?,
        bundle: Bundle = .main
    ) -> String {
        switch (source, filmName) {
        case (.filmCorrectedExposure, let filmName?):
            return filmName
        case (.targetShutter, let filmName?):
            return String(localized: "\(filmName) · Target", bundle: bundle)
        case (.targetShutter, nil):
            return String(localized: "Target", bundle: bundle)
        case (.filmCorrectedExposure, nil), (.digitalResult, _), (.filmAdjustedShutter, _), (nil, _):
            return String(localized: "Timer", bundle: bundle)
        }
    }

    // MARK: - Basis summary

    private func makeBasisSummary(_ input: Input) -> String {
        guard let result = input.result else {
            return String(localized: "Manual timer")
        }

        let adjustedShutter = ExposureTimeNotation(seconds: result.resultShutterSeconds).fullText
        let baseSummary = String(localized: "Base \(ExposureTimeNotation.selectedShutterText(seconds: result.baseShutterSeconds)) · \(ndStopLabel(for: result.ndStep))")

        // Target Shutter timers append a `Target <duration>` segment
        // so the dock subtitle reads e.g. `Base 1/30 · 6 stops ·
        // Target 20:00 (1200s)` even in the digital workflow. The film-mode
        // block below still adds Adjusted / film-name segments when
        // relevant.
        var targetSegment: String?
        if input.source == .targetShutter,
           let target = input.targetShutterSeconds {
            targetSegment = String(localized: "Target \(ExposureTimeNotation(seconds: target).fullText)")
        }

        guard let filmModeResult = input.filmModeResult else {
            if let targetSegment {
                return "\(baseSummary) · \(targetSegment)"
            }
            return baseSummary
        }

        var segments = [
            baseSummary,
            String(localized: "Adjusted \(adjustedShutter)"),
        ]

        if let film = input.selectedPresetFilm {
            segments.append(film.canonicalStockName)
        }

        if input.source == .filmCorrectedExposure,
           let correctedExposureSeconds = filmModeResult.correctedExposure.correctedExposureSeconds {
            segments.append(String(localized: "Corrected \(ExposureTimeNotation(seconds: correctedExposureSeconds).fullText)"))
        }

        if let targetSegment {
            segments.append(targetSegment)
        }

        return segments.joined(separator: " · ")
    }

    // MARK: - ND label

    /// Whole-stop values render byte-for-byte as "N stops" / "1 stop"
    /// (the shipping ND picker only emits whole stops); fractional
    /// values render as mixed fractions ("1/3 stop", "2/3 stop",
    /// "1 1/3 stops") so a future fractional-ND surface preserves
    /// the fractional component on timer names and basis summaries.
    private func ndStopLabel(for ndStep: NDStep) -> String {
        if let wholeStops = ndStep.wholeStops {
            return wholeStops == 1 ? String(localized: "1 stop") : String(localized: "\(wholeStops) stops")
        }

        let totalThirds = Int((ndStep.stops * 3).rounded())
        let wholePart = totalThirds / 3
        let fractionalThirds = totalThirds % 3
        let fractionLabel = fractionalThirds == 1 ? "1/3" : "2/3"

        let valueText: String
        if wholePart == 0 {
            valueText = fractionLabel
        } else {
            valueText = "\(wholePart) \(fractionLabel)"
        }

        // Singular only for an exact "1 stop" boundary (impossible
        // here because `wholeStops == nil` implies a fractional
        // component).
        return String(localized: "\(valueText) stops")
    }
}
