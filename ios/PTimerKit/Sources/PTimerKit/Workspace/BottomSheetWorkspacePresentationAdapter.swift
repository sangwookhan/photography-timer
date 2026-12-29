// Copyright © 2026 Sangwook Han
// SPDX-License-Identifier: Apache-2.0

import Foundation
import PTimerCore

public struct BottomSheetWorkspacePresentationAdapter {
    public let timeContext: (RunningTimerItem) -> String?
    public let compactCompletedSupplementaryText: (RunningTimerItem) -> String?

    public init(
        timeContext: @escaping (RunningTimerItem) -> String?,
        compactCompletedSupplementaryText: @escaping (RunningTimerItem) -> String?
    ) {
        self.timeContext = timeContext
        self.compactCompletedSupplementaryText = compactCompletedSupplementaryText
    }

    public func makeSnapshot(
        from timers: [RunningTimerItem],
        ndNotationMode: NDNotationMode
    ) -> BottomSheetWorkspaceSnapshot {
        BottomSheetWorkspaceSnapshot.make(
            from: timers,
            ndNotationMode: ndNotationMode,
            timeContext: timeContext,
            compactCompletedSupplementaryText: compactCompletedSupplementaryText
        )
    }
}
