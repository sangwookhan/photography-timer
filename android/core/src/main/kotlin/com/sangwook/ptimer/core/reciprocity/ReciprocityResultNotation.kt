// Copyright © 2026 Sangwook Han
// SPDX-License-Identifier: Apache-2.0

package com.sangwook.ptimer.core.reciprocity

import com.sangwook.ptimer.core.exposure.ExposureTimeNotation

/**
 * The corrected exposure as shown on the calculator and in Details, so the
 * two cannot differ. A time outside the published guidance carries `≈`
 * (EXPOSURE-068). Null when the result has no usable number.
 */
val ReciprocityResult.correctedNotation: ExposureTimeNotation?
    get() = calculatedCorrectedSeconds
        ?.takeIf { it.isFinite() && it > 0 }
        ?.let {
            ExposureTimeNotation.of(
                it,
                isApproximate = confidencePresentation.category == ReciprocityConfidenceCategory.unsupported,
            )
        }
