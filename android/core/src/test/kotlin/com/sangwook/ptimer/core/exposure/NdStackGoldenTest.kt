// Copyright © 2026 Sangwook Han
// SPDX-License-Identifier: Apache-2.0

package com.sangwook.ptimer.core.exposure

import com.sangwook.ptimer.core.SharedFixture
import kotlinx.serialization.json.double
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import org.junit.Assert.assertEquals
import org.junit.Test

/**
 * PTIMER-199: consumes `shared/test-fixtures/nd-stack-golden.json` so
 * stack summation, the post-commit sort order, and the resulting
 * calculation stay in lockstep with iOS. The calculation runs on the
 * shipping one-third-stop scale, which never snaps the output.
 */
class NdStackGoldenTest {
    @Test
    fun goldenFixtureCasesMatchDomainAndCalculator() {
        val fixture = SharedFixture.load("nd-stack-golden.json")
        val calculator = ExposureCalculator()

        fixture["cases"]!!.jsonArray.forEach { element ->
            val case = element.jsonObject
            val description = case["description"]!!.jsonPrimitive.content
            val wheelStops = case["wheelStops"]!!.jsonArray.map { it.jsonPrimitive.double }
            val stack = NdFilterStack(wheelStops)
            val tolerance = case["tolerance"]!!.jsonPrimitive.double

            assertEquals(
                "[$description] effective sum",
                case["expectedEffectiveStops"]!!.jsonPrimitive.double,
                stack.effectiveStops,
                1e-9,
            )
            assertEquals(
                "[$description] sorted order",
                case["expectedSortedStops"]!!.jsonArray.map { it.jsonPrimitive.double },
                stack.sortedForCommit().entries,
            )
            assertEquals(
                "[$description] calculated seconds",
                case["expectedCalculatedSeconds"]!!.jsonPrimitive.double,
                calculator.calculate(
                    case["baseShutterSeconds"]!!.jsonPrimitive.double,
                    NDStep(stack.effectiveStops),
                    ExposureScaleMode.ONE_THIRD_STOP,
                ),
                tolerance,
            )
        }
    }
}
