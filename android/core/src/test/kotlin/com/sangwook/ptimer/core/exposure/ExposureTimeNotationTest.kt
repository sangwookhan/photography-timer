// Copyright © 2026 Sangwook Han
// SPDX-License-Identifier: Apache-2.0

package com.sangwook.ptimer.core.exposure

import com.sangwook.ptimer.core.SharedFixture
import java.util.Locale
import kotlinx.serialization.json.boolean
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.double
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class ExposureTimeNotationTest {
    /** The same file drives iOS `ExposureTimeNotationTests`. */
    @Test
    fun exposureTimeNotationMatchesSharedExamples() {
        val fixture = SharedFixture.load("exposure-time-notation.json")
        val cases = fixture["cases"]!!.jsonArray.map { it.jsonObject }
        val invalid = fixture["invalid"]!!.jsonArray.map { it.jsonObject }
        assertTrue(cases.isNotEmpty() && invalid.isNotEmpty())

        for (case in cases) {
            fun text(key: String) = case.getValue(key).jsonPrimitive.contentOrNull
            val id = text("id")
            val notation = ExposureTimeNotation.of(
                case.getValue("seconds").jsonPrimitive.double,
                isApproximate = case.getValue("approximate").jsonPrimitive.boolean,
            )
            assertEquals("$id primary", text("primary"), notation.primaryText)
            assertEquals("$id seconds", text("secondsText"), notation.secondsText)
            assertEquals("$id full", text("full"), notation.fullText)
            assertEquals("$id short", text("short"), notation.shortText)
        }
        for (case in invalid) {
            val seconds = when (val special = case["special"]?.jsonPrimitive?.content) {
                null -> case.getValue("seconds").jsonPrimitive.double
                "nan" -> Double.NaN
                "infinity" -> Double.POSITIVE_INFINITY
                "-infinity" -> Double.NEGATIVE_INFINITY
                else -> error("Unknown special value $special")
            }
            assertInvalid(seconds)
        }
    }

    @Test
    fun thirdStopResultsLandOnLadderLabels() {
        val labels = ExposureScale.oneThirdStopShutterCameraLabels
        val steps = ExposureScale.oneThirdStop.shutterSteps
        var checked = 0
        for (index in 0 until 39) {
            for (thirds in 0..90) {
                val result = ExposureCalculator().calculate(
                    baseShutterSeconds = steps[index].seconds,
                    ndStep = NDStep.fromThirdStopCount(thirds),
                    scaleMode = ExposureScaleMode.ONE_THIRD_STOP,
                )
                if (result >= 1) continue
                assertEquals(
                    "${labels[index]} + $thirds/3 stops",
                    labels[minOf(index + thirds, 39)],
                    ExposureTimeNotation.of(result).shortText,
                )
                checked++
            }
        }
        assertTrue("checked $checked", checked >= 780)
    }

    @Test
    fun enteredAndSelectedValuesKeepTheirOwnForms() {
        assertEquals("0s", ExposureTimeNotation.entered(0.0).fullText)
        assertEquals("1/2 (0.500s)", ExposureTimeNotation.entered(0.5).fullText)
        assertEquals("-", ExposureTimeNotation.entered(-1.0).fullText)

        val steps = ExposureScale.oneThirdStop.shutterSteps
        ExposureScale.oneThirdStopShutterCameraLabels.forEachIndexed { index, label ->
            assertEquals(label, ExposureTimeNotation.selectedShutterText(steps[index].seconds))
        }
        assertEquals("03:20", ExposureTimeNotation.selectedShutterText(200.0))
    }

    @Test
    fun smallestValueWithoutAReciprocalIsInvalid() = assertInvalid(Double.MIN_VALUE)

    @Test
    fun digitsDoNotFollowTheDeviceLanguage() {
        val original = Locale.getDefault()
        try {
            Locale.setDefault(Locale.forLanguageTag("ar-EG-u-nu-arab"))
            assertEquals("1/15 (0.069s)", ExposureTimeNotation.of(0.0687).fullText)
            assertEquals("3.3s", ExposureTimeNotation.of(3.3).fullText)
            assertEquals("03:20 (200s)", ExposureTimeNotation.of(200.0).fullText)
        } finally {
            Locale.setDefault(original)
        }
    }

    private fun assertInvalid(seconds: Double) {
        val notation = ExposureTimeNotation.of(seconds, isApproximate = true)
        assertEquals("$seconds", "-", notation.primaryText)
        assertNull("$seconds", notation.secondsText)
    }

    @Test
    fun rangesBreakOnlyBetweenTheirTimes() {
        val time = ExposureTimePhrase.Part.Time(ExposureTimeNotation.of(120.0))
        val range = ExposureTimePhrase(time, ExposureTimePhrase.Part.Words("-"), time)
        assertEquals(listOf("02:00 (120s)-", "02:00 (120s)"), range.unbrokenPieces.map { it.plainText })

        val bound = ExposureTimePhrase(ExposureTimePhrase.Part.Words("< "), time)
        assertEquals(listOf(bound), bound.unbrokenPieces)
    }

    /** WORKSPACE-MINI-008: one compact form for the time left on iOS and Android. */
    @Test
    fun compactTimeLeftMatchesSharedExamples() {
        val cases = SharedFixture.load("compact-time-left.json")["cases"]!!.jsonArray.map { it.jsonObject }
        assertTrue(cases.isNotEmpty())
        for (case in cases) {
            val seconds = case.getValue("seconds").jsonPrimitive.double
            assertEquals("$seconds", case.getValue("text").jsonPrimitive.content, ExposureTimeNotation.compactTimeLeftText(seconds))
        }
        for (seconds in listOf(Double.NaN, Double.POSITIVE_INFINITY)) {
            assertEquals("$seconds", "0.0s", ExposureTimeNotation.compactTimeLeftText(seconds))
        }
    }

    /** EXPOSURE-066: the time left keeps its own text, without fractions or parentheses. */
    @Test
    fun timeLeftTextIsUnchanged() {
        fun text(seconds: Double) = ExposureTimeNotation.timeLeftText(seconds)

        for ((seconds, expected) in listOf(
            0.0 to "0s",
            -1.0 to "0s",
            Double.NaN to "0s",
            0.0000005 to "0s",
            0.069 to "0.069s",
            12.345 to "12.345s",
            59.9996 to "60s",
            200.0 to "03:20",
            128.25 to "02:08.250",
            3_728.0 to "01:02:08",
            9_544.557 to "02:39:04.557",
            388 * 86_400.0 to "1y 23d 00:00:00",
        )) {
            assertEquals("$seconds", expected, text(seconds))
        }

        val cases = SharedFixture.load("exposure-golden.json")["timeDisplayCases"]!!.jsonArray.map { it.jsonObject }
        assertTrue(cases.isNotEmpty())
        for (case in cases) {
            assertEquals(
                case["description"]!!.jsonPrimitive.content,
                case["expectedPrimary"]!!.jsonPrimitive.content,
                text(case["inputSeconds"]!!.jsonPrimitive.double),
            )
        }
    }

    @Test
    fun timeLeftTextStaysReadablePastTheLongRange() {
        for (seconds in listOf(1e19, 1e30, 1e300)) {
            val text = ExposureTimeNotation.timeLeftText(seconds)
            assertTrue(text, text.startsWith("292471208677y 6mo "))
            assertEquals("≈292471208677y", ExposureTimeNotation.of(seconds).fullText)
        }
    }
}
