// Copyright © 2026 Sangwook Han
// SPDX-License-Identifier: Apache-2.0

import Foundation
import PTimerCore

/// What the Adjusted Shutter row's label shows and offers
/// (FILTER-ND-OFF-003/005). While the shown state is off the row and
/// every other place that names the result read "Shutter without ND".
public struct AdjustedShutterLabelState: Equatable, Sendable {
    public let isNDOffShown: Bool
    /// False while the ND wheels sum to zero: the label is plain text
    /// with its ordinary wording (FILTER-ND-OFF-002).
    public let isPressable: Bool

    public init(isNDOffShown: Bool = false, isPressable: Bool = false) {
        self.isNDOffShown = isNDOffShown
        self.isPressable = isPressable
    }

    /// The result's one-line name: the Target Shutter comparison and
    /// text for assistive technology.
    public var name: String {
        isNDOffShown ? String(localized: "Shutter without ND") : String(localized: "Adjusted Shutter")
    }

    /// The row label, two lines in English.
    public var rowTitle: String {
        isNDOffShown ? String(localized: "Shutter\nwithout ND") : String(localized: "Adjusted\nShutter")
    }

    /// The state assistive technology reads on the label button.
    public var accessibilityValue: String {
        isNDOffShown ? String(localized: "ND off") : String(localized: "ND on")
    }
}

extension CameraSlotPageState {
    public var adjustedShutterLabel: AdjustedShutterLabelState {
        AdjustedShutterLabelState(isNDOffShown: isNDOffShown, isPressable: isActive && (canTurnNDOff || isNDOffShown))
    }
}

/// ND off (FILTER-ND-OFF): the active camera can leave its ND wheels
/// out of the result while every wheel keeps its selection. It is a
/// temporary result state (SHELL-064) that helps one action, starting
/// a timer, so every other screen operation turns ND on first through
/// `prepareForInput()`. Nothing here is persisted.
extension ExposureCalculatorViewModel {
    /// The applied state: what a started timer and its record use.
    public var isNDOffApplied: Bool {
        guard let ndOffCameraSlotID else { return false }
        return ndOffCameraSlotID == cameraSlotSessionModel.activeSlotID
    }

    /// The shown state: what the screen presents. It equals the
    /// applied state, except that a preview shows the opposite
    /// (FILTER-ND-OFF-001).
    public var isNDOffShown: Bool {
        isNDOffApplied != isNDOffPreviewing
    }

    /// ND can be turned off only while the ND wheels contribute more
    /// than zero; mounted auxiliary filters are not required
    /// (FILTER-ND-OFF-002).
    public var canTurnNDOff: Bool {
        calculatorModel.filterStack.contributions.reduce(0, +) > 0
    }

    /// The mounted auxiliary contributions alone, the value the
    /// calculation receives while ND is off.
    var auxiliaryOnlyNDStep: NDStep {
        NDStep(stops: calculatorModel.filterStack.auxiliaryContributions.reduce(0, +))
    }

    /// The one place that ends ND off (FILTER-ND-OFF-004, SHELL-064).
    /// Every user input except starting a timer calls it first: it
    /// cancels a preview, turns ND on when the applied state is off,
    /// and ends Required ND guidance when either happened. Returns
    /// true when it turned ND on, so a wheel's first touch can stop
    /// there without moving the wheel.
    @discardableResult
    public func prepareForInput() -> Bool {
        let wasPreviewing = isNDOffPreviewing
        let wasOff = ndOffCameraSlotID != nil
        guard wasPreviewing || wasOff else { return false }
        if wasPreviewing { isNDOffPressInterrupted = true }
        isNDOffPreviewing = false
        ndOffCameraSlotID = nil
        invalidateRequiredNDGuidance()
        return wasOff
    }

    /// Starts showing the opposite of the applied state while the
    /// label is pressed (FILTER-ND-OFF-003). No response while ND is
    /// on and cannot be turned off, or while a wheel still moves.
    public func beginNDOffPreview() {
        isNDOffPressInterrupted = false
        guard !isNDOffPreviewing, isNDOffApplied || canTurnNDOff else { return }
        guard areWheelsSettled else {
            // The whole press is refused, also when it ends after the
            // wheel has stopped.
            isNDOffPressInterrupted = true
            return
        }
        isNDOffPreviewing = true
        invalidateRequiredNDGuidance()
    }

    /// Ends a preview without changing the applied state: a release
    /// outside the label or a press the system cancelled.
    public func cancelNDOffPreview() {
        guard isNDOffPreviewing else { return }
        isNDOffPreviewing = false
        invalidateRequiredNDGuidance()
    }

    /// Ends a preview because Start was pressed during it.
    func interruptNDOffPreview() {
        guard isNDOffPreviewing else { return }
        isNDOffPressInterrupted = true
        cancelNDOffPreview()
    }

    /// No Base Shutter or ND wheel is moving, so turning ND off cannot
    /// drop the value a wheel is about to settle on (FILTER-ND-OFF-002).
    private var areWheelsSettled: Bool {
        !isBaseShutterMoving && areNDWheelsSettled
    }

    /// Switches the applied state: a release inside the label, or the
    /// same switch through assistive technology. Ends any preview.
    public func toggleNDOff() {
        guard !isNDOffPressInterrupted else {
            isNDOffPressInterrupted = false
            return
        }
        let wasOff = isNDOffApplied
        guard wasOff || canTurnNDOff, areWheelsSettled else {
            cancelNDOffPreview()
            return
        }
        isNDOffPreviewing = false
        ndOffCameraSlotID = wasOff ? nil : cameraSlotSessionModel.activeSlotID
        invalidateRequiredNDGuidance()
    }

    /// The shutter without ND that Shooting Filters shows
    /// (FILTER-ND-OFF-008): Base Shutter adjusted by the working
    /// auxiliary selection alone, before any reciprocity correction.
    /// The same calculation as Main's row of that name.
    public func shutterWithoutND(mounts: [MountedAuxiliaryFilter]) -> ExposureTimeNotation? {
        let result = calculatorModel.calculate(
            baseShutterSeconds: calculatorModel.effectiveBaseShutter,
            ndStep: NDStep(stops: auxiliaryFiltersSubtotal(mounts))
        )
        guard case .success(let value) = result else { return nil }
        return ExposureTimeNotation(seconds: value.resultShutterSeconds)
    }

    /// The filter entries a timer records: the mounted auxiliary items
    /// only while ND is off (FILTER-ND-OFF-007). The summary lists
    /// every auxiliary item before the wheels.
    func recordedFilterSummary(for stack: FilterStack) -> [FilterSummaryEntry] {
        let summary = FilterSummaryEntry.summary(for: stack, inventory: calculatorModel.filterInventory)
        guard isNDOffApplied else { return summary }
        return Array(summary.prefix(stack.auxiliaryContributions.count))
    }
}
