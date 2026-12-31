// Copyright © 2026 Sangwook Han
// SPDX-License-Identifier: Apache-2.0

import Foundation
import PTimerCore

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
        isNDOffPreviewing = false
        ndOffCameraSlotID = nil
        invalidateRequiredNDGuidance()
        return wasOff
    }

    /// Starts showing the opposite of the applied state while the
    /// label is pressed (FILTER-ND-OFF-003). No response while ND is
    /// on and cannot be turned off.
    public func beginNDOffPreview() {
        guard !isNDOffPreviewing, isNDOffApplied || canTurnNDOff else { return }
        isNDOffPreviewing = true
        invalidateRequiredNDGuidance()
    }

    /// Ends a preview without changing the applied state: a release
    /// outside the label, a press the system cancelled, or Start.
    public func cancelNDOffPreview() {
        guard isNDOffPreviewing else { return }
        isNDOffPreviewing = false
        invalidateRequiredNDGuidance()
    }

    /// Switches the applied state: a release inside the label, or the
    /// same switch through assistive technology. Ends any preview.
    public func toggleNDOff() {
        let wasOff = isNDOffApplied
        guard wasOff || canTurnNDOff else {
            cancelNDOffPreview()
            return
        }
        isNDOffPreviewing = false
        ndOffCameraSlotID = wasOff ? nil : cameraSlotSessionModel.activeSlotID
        invalidateRequiredNDGuidance()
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
