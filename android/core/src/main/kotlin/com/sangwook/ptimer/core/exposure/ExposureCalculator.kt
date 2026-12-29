// Copyright © 2026 Sangwook Han
// SPDX-License-Identifier: Apache-2.0

package com.sangwook.ptimer.core.exposure

import kotlin.math.abs
import kotlin.math.ceil
import kotlin.math.floor
import kotlin.math.log2
import kotlin.math.max
import kotlin.math.pow

/**
 * Result of an exposure calculation. `stop` is the whole-stop view of the ND
 * input. Port of iOS `ExposureCalculationResult` (PTimerCore).
 */
data class ExposureCalculationResult(
    val baseShutterSeconds: Double,
    val ndStep: NDStep,
    val resultShutterSeconds: Double,
) {
    constructor(baseShutterSeconds: Double, stop: Int, resultShutterSeconds: Double) :
        this(baseShutterSeconds, NDStep(stop.toDouble()), resultShutterSeconds)

    val stop: Int
        get() = ndStep.wholeStops ?: ndStep.stops.swiftRounded().toInt()
}

/**
 * Calculation/parse errors. `key` is the stable identifier shared with the
 * cross-platform golden fixture (`exposure-golden.json`).
 */
enum class ExposureCalculatorError(val key: String, val message: String) {
    EMPTY_BASE_SHUTTER("emptyBaseShutter", "Base shutter is required."),
    INVALID_BASE_SHUTTER("invalidBaseShutter", "Enter shutter like 1/30, 0.5, or 2s."),
    NON_POSITIVE_BASE_SHUTTER("nonPositiveBaseShutter", "Base shutter must be greater than 0."),
    NON_POSITIVE_ND("nonPositiveND", "ND stop must be 0 or greater."),
    OVERFLOW("overflow", "Calculated shutter is too large to display."),
}

class ExposureCalculatorException(val error: ExposureCalculatorError) : Exception(error.message)

/**
 * Exposure / ND-shutter calculator. Faithful port of iOS PTimerCore
 * `ExposureCalculator` (PROTECTED AREA — exact parity with `calculate`,
 * snap-to-full-stop, and `stabilityEpsilon`; validated
 * against `shared/test-fixtures/exposure-golden.json`).
 */
class ExposureCalculator {

    companion object {
        const val STABILITY_EPSILON: Double = 0.000_001

        val FULL_STOP_SHUTTER_SPEEDS: List<Double> = listOf(
            1.0 / 8000, 1.0 / 4000, 1.0 / 2000, 1.0 / 1000,
            1.0 / 500, 1.0 / 250, 1.0 / 125, 1.0 / 60,
            1.0 / 30, 1.0 / 15, 1.0 / 8, 1.0 / 4,
            1.0 / 2, 1.0, 2.0, 4.0, 8.0, 15.0, 30.0,
        )
    }

    fun parseBaseShutter(input: String): Double {
        val trimmed = normalize(input)
        if (trimmed.isEmpty()) throw ExposureCalculatorException(ExposureCalculatorError.EMPTY_BASE_SHUTTER)

        if (trimmed.contains("/")) {
            val parts = trimmed.split("/").filter { it.isNotEmpty() }
            val numerator = parts.getOrNull(0)?.toDoubleOrNull()
            val denominator = parts.getOrNull(1)?.toDoubleOrNull()
            if (parts.size != 2 || numerator == null || denominator == null) {
                throw ExposureCalculatorException(ExposureCalculatorError.INVALID_BASE_SHUTTER)
            }
            if (numerator <= 0 || denominator <= 0) {
                throw ExposureCalculatorException(ExposureCalculatorError.NON_POSITIVE_BASE_SHUTTER)
            }
            return numerator / denominator
        }

        val seconds = trimmed.toDoubleOrNull()
            ?: throw ExposureCalculatorException(ExposureCalculatorError.INVALID_BASE_SHUTTER)
        if (seconds <= 0) {
            throw ExposureCalculatorException(ExposureCalculatorError.NON_POSITIVE_BASE_SHUTTER)
        }
        return seconds
    }

    /** Whole-stop convenience overload (legacy snap-to-full-stop behavior). */
    fun calculate(baseShutterSeconds: Double, stop: Int): Double =
        calculate(baseShutterSeconds, NDStep(stop.toDouble()), ExposureScaleMode.FULL_STOP)

    /**
     * Computes the ND-adjusted shutter. Snap-to-full-stop applies only in
     * [ExposureScaleMode.FULL_STOP] with a whole-stop ND; otherwise the result
     * is returned untouched so a 1/3-stop value survives.
     */
    fun calculate(
        baseShutterSeconds: Double,
        ndStep: NDStep,
        scaleMode: ExposureScaleMode = ExposureScaleMode.FULL_STOP,
    ): Double {
        if (baseShutterSeconds <= 0) {
            throw ExposureCalculatorException(ExposureCalculatorError.NON_POSITIVE_BASE_SHUTTER)
        }
        if (ndStep.stops < -STABILITY_EPSILON) {
            throw ExposureCalculatorException(ExposureCalculatorError.NON_POSITIVE_ND)
        }

        val result = baseShutterSeconds * 2.0.pow(ndStep.stops)
        if (!result.isFinite()) {
            throw ExposureCalculatorException(ExposureCalculatorError.OVERFLOW)
        }

        val snapAllowed = scaleMode == ExposureScaleMode.FULL_STOP && ndStep.isWholeStop
        return if (snapAllowed) snapToFullStop(result) else result
    }

    /**
     * Reconstructs the whole ND stop that maps [baseShutterSeconds] to
     * [resultShutterSeconds] under the snap model, preferring the smallest
     * stop on ties. Null when inputs are invalid.
     */
    fun reconstructedStop(
        baseShutterSeconds: Double,
        resultShutterSeconds: Double,
        maxStop: Int = 64,
    ): Int? {
        if (!baseShutterSeconds.isFinite() || !resultShutterSeconds.isFinite() ||
            baseShutterSeconds <= 0 || resultShutterSeconds <= 0 || maxStop < 0
        ) {
            return null
        }

        var bestStop: Int? = null
        var bestDistance = Double.POSITIVE_INFINITY

        for (stop in 0..maxStop) {
            val candidate = try {
                calculate(baseShutterSeconds, stop)
            } catch (_: ExposureCalculatorException) {
                continue
            }

            val distance = abs(candidate - resultShutterSeconds)
            if (distance < bestDistance - STABILITY_EPSILON) {
                bestDistance = distance
                bestStop = stop
            } else if (abs(distance - bestDistance) <= STABILITY_EPSILON &&
                bestStop != null && stop < bestStop!!
            ) {
                bestStop = stop
            }
        }

        return bestStop
    }

    // MARK: - Private helpers

    private fun normalizeDuration(seconds: Double): Double {
        if (!seconds.isFinite()) return 0.0
        val clamped = max(0.0, seconds)
        return if (clamped < STABILITY_EPSILON) 0.0 else clamped
    }

    private fun normalize(input: String): String =
        input
            .trim()
            .lowercase()
            .replace("seconds", "")
            .replace("second", "")
            .replace("sec", "")
            .replace("s", "")
            .replace(" ", "")

    private fun snapToFullStop(value: Double): Double {
        val normalized = normalizeDuration(value)
        if (normalized <= 0) return normalized

        if (normalized <= 30 + STABILITY_EPSILON) {
            return FULL_STOP_SHUTTER_SPEEDS.minByOrNull { abs(it - normalized) } ?: normalized
        }

        if (normalized < 64 - STABILITY_EPSILON) {
            return if (abs(normalized - 30) <= abs(64 - normalized)) 30.0 else 64.0
        }

        val lowerExponent = floor(log2(normalized))
        val upperExponent = ceil(log2(normalized))
        val lower = 2.0.pow(lowerExponent)
        val upper = 2.0.pow(upperExponent)

        return if (abs(normalized - lower) <= abs(upper - normalized)) lower else upper
    }
}
