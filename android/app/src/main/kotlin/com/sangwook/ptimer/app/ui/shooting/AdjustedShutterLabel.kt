// Copyright © 2026 Sangwook Han
// SPDX-License-Identifier: Apache-2.0

package com.sangwook.ptimer.app.ui.shooting

import androidx.annotation.StringRes
import com.sangwook.ptimer.R
import com.sangwook.ptimer.app.vm.CalculatorUiState

/** How the Adjusted Shutter row's label reads and whether it takes a press
 *  (FILTER-ND-OFF-002/003/005). (iOS: `AdjustedShutterLabelState`.) */
internal data class AdjustedShutterLabelState(
    @StringRes val label: Int,
    @StringRes val otherLabel: Int,
    @StringRes val startDescription: Int,
    @StringRes val stateDescription: Int,
    val isPressable: Boolean,
)

internal fun adjustedShutterLabelState(state: CalculatorUiState): AdjustedShutterLabelState {
    val isOff = state.isNdOffShown
    val adjusted = R.string.shooting_adjusted_shutter
    val withoutNd = R.string.shooting_shutter_without_nd
    return AdjustedShutterLabelState(
        label = if (isOff) withoutNd else adjusted,
        otherLabel = if (isOff) adjusted else withoutNd,
        startDescription = if (isOff) R.string.start_timer_without_nd_cd else R.string.start_timer_adjusted_cd,
        stateDescription = if (isOff) R.string.nd_state_off else R.string.nd_state_on,
        isPressable = state.canTurnNdOff,
    )
}
