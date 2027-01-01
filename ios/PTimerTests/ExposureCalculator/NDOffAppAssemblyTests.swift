// Copyright © 2026 Sangwook Han
// SPDX-License-Identifier: Apache-2.0

import XCTest
import PTimerKit
import PTimerCore
@testable import PTimer

/// ND off through the app's own assembly (`ViewModelDependencyFactory`
/// and `WorkspaceCoordinator`): the Timer list entry carries the
/// auxiliary filters alone, Start keeps ND off, and operating the
/// started timer turns ND on (FILTER-ND-OFF-004/007).
@MainActor
final class NDOffAppAssemblyTests: XCTestCase {
    func testNDOffThroughAppAssemblyRecordsAuxiliaryOnly() throws {
        let coordinator = WorkspaceCoordinator(dependencies: ViewModelDependencyFactory.test(), isFilterStackOrderingSuspended: false)
        let viewModel = coordinator.viewModel
        let red = FilterItem(name: "Red", behavior: .color(FilterExposureLoss(stops: 2.5), .red))
        let kit = try XCTUnwrap(viewModel.createFilterSet(name: "Kit", color: .red, holding: red))
        viewModel.baseShutter = 1.0 / 30.0
        viewModel.setNDFilterStep(NDStep(stops: 10), at: 0)
        viewModel.addFilterWheel(from: .standard)
        viewModel.setNDFilterStep(NDStep(stops: 6), at: 1)
        XCTAssertNil(viewModel.applyShootingFilters(
            selectedFilterSetIDs: [kit.id],
            mounts: [MountedAuxiliaryFilter(filterSetID: kit.id, itemID: red.id, choice: .registeredLoss)]
        ))
        XCTAssertEqual(viewModel.filterRows.map(\.contributionStops), [10, 6])

        viewModel.toggleNDOff()
        viewModel.startTimer()

        let entry = try XCTUnwrap(coordinator.timerWorkspaceModel.timers.first)
        defer { viewModel.removeTimer(id: entry.id) }
        XCTAssertEqual(try XCTUnwrap(entry.ndStops), 2.5, accuracy: 1e-9)
        XCTAssertEqual(entry.filterReferenceText, "Kit: Red 2.5 stops")
        XCTAssertTrue(viewModel.isNDOffApplied, "Start keeps ND off.")

        viewModel.pauseTimer(id: entry.id)

        XCTAssertFalse(viewModel.isNDOffApplied, "Operating a started timer turns ND on.")
        XCTAssertEqual(coordinator.timerWorkspaceModel.timers.first?.status, .paused)
        XCTAssertEqual(viewModel.filterRows.map(\.contributionStops), [10, 6])
    }
}
