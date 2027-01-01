// Copyright © 2026 Sangwook Han
// SPDX-License-Identifier: Apache-2.0
package com.sangwook.ptimer.app.ui.shooting

import android.content.res.Configuration
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.requiredSize
import androidx.compose.foundation.layout.width
import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.click
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.text.TextMeasurer
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.text.font.FontWeight
import com.sangwook.ptimer.R
import com.sangwook.ptimer.app.persistence.PersistenceWriter
import com.sangwook.ptimer.app.vm.CalculatorController
import com.sangwook.ptimer.app.vm.FilterInventoryModel
import com.sangwook.ptimer.core.catalog.LaunchPresetFilmCatalogV2
import com.sangwook.ptimer.core.exposure.*
import com.sangwook.ptimer.core.target.TargetShutterDisplayState
import com.sangwook.ptimer.ui.component.LocalWheelRenderProbe
import com.sangwook.ptimer.ui.component.WheelRenderProbe
import com.sangwook.ptimer.ui.theme.PTimerTheme
import org.junit.Assert.*
import org.junit.Rule
import org.junit.Test
import kotlin.math.ceil

/** Real, validated shooting fixtures: text must fit, not merely have a semantics label. */
class PhoneShootingReadabilityTest {
    @get:Rule val rule = createComposeRule()

    private fun controller(auxiliary: Boolean, longExposure: Boolean, ndCount: Int = 3): CalculatorController {
        val orange = FilterItem("Orange Filter", FilterItemBehavior.Color(FilterExposureLoss(2.0), FilterSetColor.orange))
        val set = FilterSet("Film Color Filters", FilterSetColor.orange, listOf(orange))
        val c = CalculatorController(
            films = LaunchPresetFilmCatalogV2.films,
            inventoryModel = FilterInventoryModel(initial = FilterInventory(listOf(set)), persistenceWriter = PersistenceWriter { it() }),
        )
        c.selectFilm("adox-chs-100-ii")
        c.setTargetShutter(60.0)
        if (auxiliary) assertNull(c.applyShootingFilters(listOf(set.id), listOf(
            MountedAuxiliaryFilter(set.id, orange.id, AuxiliaryFilterChoice.RegisteredLoss),
        )))
        val stops = if (longExposure) listOf(27, 1, 1, 1) else listOf(2, 2, 1)
        stops.take(if (longExposure) stops.size else ndCount).forEachIndexed { index, value ->
            if (index > 0) c.addFilterWheel(FilterSource.Standard)
            val wheel = c.state.value.filterWheels.last()
            val row = wheel.rows.indexOfFirst { it.contributionStops == value.toDouble() }
            require(row >= 0)
            c.setNdWheelValue(wheel.id, row)
        }
        c.setShutterIndex(if (longExposure) c.state.value.shutterLabels.lastIndex else c.state.value.shutterLabels.indexOf("1/3"))
        return c
    }

    @Test fun plusTouchAddsWheelInCompactShootingScreen() {
        val c = controller(auxiliary = true, longExposure = false, ndCount = 1)
        rule.setContent {
            val state by c.state.collectAsState()
            PTimerTheme {
                Box(Modifier.width(360.dp).height(586.dp)) {
                    ShootingScreenHarness(state, c::addFilterWheel)
                }
            }
        }
        rule.onNodeWithContentDescription("Add filter").performTouchInput { click() }
        rule.waitForIdle()
        assertEquals(2, c.state.value.filterWheels.size)
    }

    @Test fun maximumFilmContentFitsAbovePagerWithoutScrolling() {
        val c = controller(auxiliary = true, longExposure = false)
        val fixture = c.state.value
        rule.setContent {
            PTimerTheme {
                Box(Modifier.width(360.dp).height(602.dp)) {
                    ShootingScreenHarness(fixture)
                }
            }
        }
        rule.waitForIdle()
        val page = rule.onNodeWithTag("shooting-page-scroll-0", useUnmergedTree = true).fetchSemanticsNode()
        val scrollRange = page.config[SemanticsProperties.VerticalScrollAxisRange]
        assertEquals("Main content must fit without scrolling", 0f, scrollRange.maxValue(), 0f)
    }

    @Test fun narrowAuxiliaryNameAndValueAreVisible() {
        val item = controller(auxiliary = true, longExposure = false).state.value.auxiliarySummary!!.visibleItems.single()
        val compact = mutableStateOf(true)
        rule.setContent {
            PTimerTheme {
                PhoneShootingPresentation(enabled = true, extra = if (compact.value) 0.dp else 24.dp) {
                    Box(Modifier.width(if (compact.value) 46.dp else 52.dp)) {
                        AuxiliarySummaryRow(item, canStack = true)
                    }
                }
            }
        }
        for (isCompact in listOf(true, false)) {
            rule.runOnIdle { compact.value = isCompact }
            val name = rule.onNodeWithText("Orange").fetchSemanticsNode()
            val layouts = mutableListOf<TextLayoutResult>()
            name.config[SemanticsActions.GetTextLayoutResult].action!!.invoke(layouts)
            val layout = layouts.single()
            assertEquals(6, layout.getLineEnd(layout.lineCount - 1, true))
            assertFalse(layout.hasVisualOverflow)
            val value = rule.onNodeWithText("2").fetchSemanticsNode()
            assertTrue(name.boundsInRoot.bottom <= value.boundsInRoot.top)
        }
    }

    /** 62dp is the row's room on a 360dp phone with two ND wheels: just
     *  above the 60dp below which a lone item always takes two lines. */
    @Test fun auxiliaryNameIsWholeOrEndsInAnEllipsis() {
        val orange = controller(auxiliary = true, longExposure = false).state.value.auxiliarySummary!!.visibleItems.single()
            .copy(contributionStops = 2.5, contributionText = "2.5")
        val long = "Photochromatischverlaufend"
        val longItem = orange.copy(name = long, compactLabels = listOf(long))
        val item = mutableStateOf(orange)
        val single = mutableStateOf(true)
        lateinit var measurer: TextMeasurer
        rule.setContent {
            measurer = rememberTextMeasurer()
            PTimerTheme {
                PhoneShootingPresentation(enabled = true) {
                    Box(Modifier.width(62.dp).testTag("row")) { AuxiliarySummaryRow(item.value, canStack = single.value) }
                }
            }
        }
        fun layoutOf(text: String): TextLayoutResult {
            val layouts = mutableListOf<TextLayoutResult>()
            rule.onNodeWithText(text).fetchSemanticsNode().config[SemanticsActions.GetTextLayoutResult].action!!.invoke(layouts)
            return layouts.single()
        }
        for ((shown, isSingle) in listOf(orange to true, longItem to true, longItem to false)) {
            rule.runOnIdle { item.value = shown; single.value = isSingle }
            rule.waitForIdle()
            val label = shown.compactLabels.last()
            val case = "$label single=$isSingle"
            val name = layoutOf(label)
            if (shown == orange) {
                assertTrue("$case is cut: needs ${name.multiParagraph.maxIntrinsicWidth}, has ${name.size.width}",
                    ceil(name.multiParagraph.maxIntrinsicWidth) <= name.size.width)
                assertFalse("$case is ellipsized", name.isLineEllipsized(0))
            } else {
                assertTrue("$case is cut without an ellipsis", name.isLineEllipsized(0))
                // The reported style keeps the full size, so compare widths.
                val fullWidth = measurer.measure(label, name.layoutInput.style, softWrap = false).multiParagraph.maxIntrinsicWidth
                assertTrue("$case is shortened before it shrinks", name.multiParagraph.maxIntrinsicWidth < fullWidth * 0.85f)
            }
            val value = layoutOf("2.5")
            assertTrue("$case value is cut", ceil(value.multiParagraph.maxIntrinsicWidth) <= value.size.width)
            val row = rule.onNodeWithTag("row").fetchSemanticsNode().boundsInRoot
            assertTrue("$case value leaves the row", rule.onNodeWithText("2.5").fetchSemanticsNode().boundsInRoot.right <= row.right)
        }
    }

    @Test fun fractionalNdFitsWithFourWheels() {
        val nd = FilterItem("Fractional ND", FilterItemBehavior.Fixed(FilterRegisteredValue(8.0 + 2.0 / 3.0, FilterValueUnit.stops)))
        val set = FilterSet("ND Set", FilterSetColor.blue, listOf(nd))
        val c = CalculatorController(
            films = LaunchPresetFilmCatalogV2.films,
            inventoryModel = FilterInventoryModel(initial = FilterInventory(listOf(set)), persistenceWriter = PersistenceWriter { it() }),
        )
        c.selectFilm("adox-chs-100-ii")
        c.setTargetShutter(60.0)
        c.arrangeCandidateFilterSets(listOf(set.id))
        c.addFilterWheel(FilterSource.FilterSet(set.id))
        val wheel = c.state.value.filterWheels.first { it.source is FilterSource.FilterSet }
        val index = wheel.rows.indexOfFirst { it.selection is FilterWheelSelection.Item }
        require(index >= 0)
        c.setNdWheelValue(wheel.id, index)
        repeat(2) { c.addFilterWheel(FilterSource.Standard) }
        assertEquals(4, c.state.value.filterWheels.size)
        val fixture = c.state.value
        val layouts = mutableListOf<TextLayoutResult>()
        rule.setContent {
            CompositionLocalProvider(LocalWheelRenderProbe provides object : WheelRenderProbe {
                override fun onRow(wheel: String, index: Int, isCenter: Boolean, hasRail: Boolean, layout: TextLayoutResult) {
                    if (isCenter && layout.layoutInput.text.text.contains("8 2/3")) layouts.add(layout)
                }
                override fun onLabel(wheel: String, hasSourceCue: Boolean, layout: TextLayoutResult) {}
            }) {
                PTimerTheme { Box(Modifier.width(360.dp).height(586.dp)) { ShootingScreenHarness(fixture) } }
            }
        }
        rule.waitForIdle()
        assertTrue("Fractional selected ND was not rendered", layouts.isNotEmpty())
        val layout = layouts.last()
        assertEquals(layout.layoutInput.text.length, layout.getLineEnd(0, true))
        assertFalse("Fractional ND must not clip: text=${layout.layoutInput.text}, size=${layout.size}, constraints=${layout.layoutInput.constraints}, lineRight=${layout.getLineRight(0)}, width=${layout.didOverflowWidth}, height=${layout.didOverflowHeight}", layout.hasVisualOverflow)
    }

    @Test fun busyAndLongExposureValuesFitAtDefaultAndAboveTheFontCap() {
        val initial = controller(true, false)
        val state = mutableStateOf(initial.state.value)
        val font = mutableStateOf(1f)
        val revision = mutableStateOf(0)
        val wheelLayouts = mutableMapOf<String, TextLayoutResult>()
        var runtimeDensity = 1f
        rule.setContent {
            val density = LocalDensity.current
            runtimeDensity = density.density
            val config = Configuration(LocalConfiguration.current).apply { fontScale = font.value }
            CompositionLocalProvider(
                LocalConfiguration provides config,
                LocalDensity provides Density(density.density, font.value),
                LocalWheelRenderProbe provides object : WheelRenderProbe {
                    override fun onRow(wheel: String, index: Int, isCenter: Boolean, hasRail: Boolean, layout: TextLayoutResult) {
                        if (isCenter) wheelLayouts[wheel] = layout
                    }
                    override fun onLabel(wheel: String, hasSourceCue: Boolean, layout: TextLayoutResult) {}
                },
            ) {
                PTimerTheme { Box(Modifier.width(360.dp).height(586.dp)) { key(revision.value) { ShootingScreenHarness(state.value) } } }
            }
        }
        for (aux in listOf(true, false)) for (scale in listOf(1f, 1.2f, 2f)) for (mode in NDNotationMode.entries) {
            val c = controller(aux, !aux)
            c.setNotationMode(mode)
            rule.runOnIdle { wheelLayouts.clear(); state.value = c.state.value; font.value = scale; revision.value++ }
            rule.waitForIdle()
            val description = "aux=$aux font=$scale mode=$mode"
            val nodes = rule.onAllNodes(SemanticsMatcher.keyIsDefined(SemanticsActions.GetTextLayoutResult), useUnmergedTree = true)
                .fetchSemanticsNodes()
            val required = listOf("Target Shutter", "Base Shutter", "Adjusted Shutter", "Reciprocity", "Corrected Exposure") +
                listOf(c.state.value.adjustedNotation, c.state.value.correctedNotation!!).flatMap { listOfNotNull(it.primaryText, it.secondsText) }
            required.forEach { text ->
                val node = nodes.first { it.config[SemanticsProperties.Text].any { it.text == text } }
                val results = mutableListOf<TextLayoutResult>()
                node.config[SemanticsActions.GetTextLayoutResult].action!!.invoke(results)
                val layout = results.single()
                assertEquals("$description $text", text.length, layout.getLineEnd(layout.lineCount - 1, true))
                assertFalse("$description $text is ellipsized", layout.isLineEllipsized(layout.lineCount - 1))
                assertTrue("$description $text outside page: ${node.boundsInRoot}", node.boundsInRoot.bottom <= 586 * runtimeDensity)
            }
            assertTrue("$description missing wheel probes", wheelLayouts.size >= if (aux) 4 else 5)
            wheelLayouts.forEach { (wheel, layout) ->
                assertEquals("$description $wheel ${layout.layoutInput.text}", layout.layoutInput.text.length, layout.getLineEnd(0, true))
                assertFalse("$description $wheel ${layout.layoutInput.text} exceeds ${layout.size}", layout.hasVisualOverflow)
                assertTrue("$description $wheel selected size", layout.layoutInput.style.fontSize >= 22.sp)
                assertEquals("$description $wheel selected weight", FontWeight.SemiBold, layout.layoutInput.style.fontWeight)
            }
        }
    }

    /** The name keeps its room; the seconds move below the value (EXPOSURE-067). */
    @Test fun resultRowKeepsTheNameWholeBesideAClockTime() {
        val name = "Corrected Exposure"
        val time = mutableStateOf(ExposureTimeNotation.of(200.0))
        val width = mutableStateOf(340.dp)
        rule.setContent {
            PTimerTheme {
                PhoneShootingPresentation(enabled = true) {
                    Box(Modifier.width(width.value).testTag("row")) {
                        PhoneExposureResultRow(name, time.value, {}, true, "Start")
                    }
                }
            }
        }
        val clock = ExposureTimeNotation.of(200.0)
        val outsideRange = ExposureTimeNotation.of(57_622.0, isApproximate = true)
        // 340dp is the row's room on a 360dp phone. In a narrower row the
        // value itself needs the line under the name (`below`).
        for ((rowWidth, notation, below) in listOf(
            Triple(340.dp, clock, false),
            Triple(340.dp, outsideRange, false),
            Triple(300.dp, outsideRange, true),
        )) {
            rule.runOnIdle { time.value = notation; width.value = rowWidth }
            rule.waitForIdle()
            val row = rule.onNodeWithTag("row").fetchSemanticsNode().boundsInRoot
            val bounds = listOf(name, notation.primaryText, notation.secondsText!!).map { text ->
                val node = rule.onNodeWithText(text, useUnmergedTree = true).fetchSemanticsNode()
                val layouts = mutableListOf<TextLayoutResult>()
                node.config[SemanticsActions.GetTextLayoutResult].action!!.invoke(layouts)
                assertTrue("$text is cut", ceil(layouts.single().multiParagraph.maxIntrinsicWidth) <= layouts.single().size.width)
                assertEquals(text, 1, layouts.single().lineCount)
                assertTrue("$text ${node.boundsInRoot} leaves $row", node.boundsInRoot.top >= row.top && node.boundsInRoot.bottom <= row.bottom)
                node.boundsInRoot
            }
            val (nameBounds, value, seconds) = bounds
            if (below) {
                assertTrue(value.top >= nameBounds.bottom)
                assertTrue(seconds.left >= value.right)
            } else {
                assertTrue(value.left >= nameBounds.right)
                assertTrue(seconds.top >= value.bottom)
            }
            assertEquals(with(rule.density) { 52.dp.toPx() }, row.height, 1f)
        }
    }

    @Test fun resultRowShowsTheStatusWhenThereIsNoCorrectedValue() {
        var status = ""
        rule.setContent {
            status = stringResource(R.string.shooting_no_corrected_value)
            PTimerTheme {
                PhoneShootingPresentation(enabled = true) {
                    Box(Modifier.width(340.dp).testTag("row")) {
                        PhoneExposureResultRow("Corrected Exposure", null, {}, false, "Start")
                    }
                }
            }
        }
        val row = rule.onNodeWithTag("row").fetchSemanticsNode().boundsInRoot
        for (text in listOf("Corrected Exposure", status)) {
            val node = rule.onNodeWithText(text, useUnmergedTree = true).fetchSemanticsNode()
            val layouts = mutableListOf<TextLayoutResult>()
            node.config[SemanticsActions.GetTextLayoutResult].action!!.invoke(layouts)
            assertTrue("$text is cut", ceil(layouts.single().multiParagraph.maxIntrinsicWidth) <= layouts.single().size.width)
            assertTrue("$text ${node.boundsInRoot} leaves $row", node.boundsInRoot.top >= row.top && node.boundsInRoot.bottom <= row.bottom)
        }
        rule.onNodeWithContentDescription("Start").assertIsNotEnabled()
        assertEquals(with(rule.density) { 52.dp.toPx() }, row.height, 1f)
    }

    /** The name, stops, time and start button all fit; the seconds may move below the value. */
    @Test fun targetRowShowsEverythingWithoutGrowing() {
        fun display(target: Double, long: Boolean) = CalculatorController(LaunchPresetFilmCatalogV2.films).run {
            if (long) setShutterIndex(state.value.shutterLabels.lastIndex) else setShutterIndex(0)
            setTargetShutter(target)
            state.value.targetDisplay as TargetShutterDisplayState.Available
        }
        val shown = mutableStateOf(display(30.0, long = true))
        rule.setContent {
            PTimerTheme {
                PhoneShootingPresentation(enabled = true) {
                    Box(Modifier.width(340.dp).testTag("row")) { TargetShutterRow(shown.value, {}, {}) }
                }
            }
        }
        val height = rule.onNodeWithTag("row").fetchSemanticsNode().boundsInRoot.height
        for ((target, long) in listOf(200.0 to true, 200.0 to false, 46_799.0 to true, 46_799.0 to false)) {
            val display = display(target, long)
            rule.runOnIdle { shown.value = display }
            rule.waitForIdle()
            val row = rule.onNodeWithTag("row").fetchSemanticsNode().boundsInRoot
            assertEquals("$target", height, row.height, 1f)
            val time = ExposureTimeNotation.of(target)
            val bounds = listOf("Target Shutter", display.state.stopDifference!!.formattedText, time.primaryText, time.secondsText!!).map { text ->
                val node = rule.onNodeWithText(text, useUnmergedTree = true).fetchSemanticsNode()
                val layouts = mutableListOf<TextLayoutResult>()
                node.config[SemanticsActions.GetTextLayoutResult].action!!.invoke(layouts)
                assertEquals(text, 1, layouts.single().lineCount)
                assertTrue("$text ${node.boundsInRoot} leaves $row", node.boundsInRoot.top >= row.top && node.boundsInRoot.bottom <= row.bottom)
                node.boundsInRoot
            }
            val start = rule.onNodeWithContentDescription("Start target shutter timer").fetchSemanticsNode().boundsInRoot
            assertTrue(bounds[0].right <= bounds[1].left && bounds[1].right <= bounds[2].left)
            assertTrue(maxOf(bounds[2].right, bounds[3].right) <= start.left + 1 && start.right <= row.right)
            assertEquals(with(rule.density) { 36.dp.toPx() }, start.width, 1f)
        }
    }

    /** The narrowest shooting column with the longest stop difference and time together. */
    @Test fun targetRowFitsTheLongestTextsInTheNarrowestColumn() {
        val display = CalculatorController(LaunchPresetFilmCatalogV2.films).run {
            setShutterIndex(state.value.shutterLabels.indexOf("1/3"))
            setTargetShutter(46_799.0)
            state.value.targetDisplay as TargetShutterDisplayState.Available
        }
        val stops = display.state.stopDifference!!.formattedText
        assertEquals("+17 1/3 stops", stops)
        val shown = mutableStateOf(display)
        val phone = mutableStateOf(true)
        rule.setContent {
            PTimerTheme {
                PhoneShootingPresentation(enabled = phone.value) {
                    Box(Modifier.width(MinShootingColumnWidth).testTag("row")) { TargetShutterRow(shown.value, {}, {}) }
                }
            }
        }
        for (isPhone in listOf(true, false)) for (target in listOf(200.0, 46_799.0)) {
            val time = ExposureTimeNotation.of(target)
            rule.runOnIdle { phone.value = isPhone; shown.value = display.copy(state = display.state.copy(targetSeconds = target)) }
            rule.waitForIdle()
            val row = rule.onNodeWithTag("row").fetchSemanticsNode().boundsInRoot
            val bounds = listOf("Target Shutter", stops, time.primaryText, time.secondsText!!).map { text ->
                val node = rule.onNodeWithText(text, useUnmergedTree = true).fetchSemanticsNode()
                val layouts = mutableListOf<TextLayoutResult>()
                node.config[SemanticsActions.GetTextLayoutResult].action!!.invoke(layouts)
                val layout = layouts.single()
                val needed = ceil(layout.multiParagraph.maxIntrinsicWidth)
                assertTrue("phone=$isPhone $text is cut: needs $needed, has ${layout.size.width}", needed <= layout.size.width)
                assertEquals(text, 1, layout.lineCount)
                assertTrue("$text ${node.boundsInRoot} leaves $row", node.boundsInRoot.top >= row.top && node.boundsInRoot.bottom <= row.bottom)
                node.boundsInRoot
            }
            val gap = with(rule.density) { 6.dp.toPx() }
            val timeLeft = minOf(bounds[2].left, bounds[3].left)
            assertTrue("phone=$isPhone the stops touch the time: $bounds", timeLeft - bounds[1].right >= gap - 1)
            assertTrue(bounds[0].right <= bounds[1].left)
            val start = rule.onNodeWithContentDescription("Start target shutter timer").fetchSemanticsNode().boundsInRoot
            assertTrue(maxOf(bounds[2].right, bounds[3].right) <= start.left + 1 && start.right <= row.right)
            assertEquals(with(rule.density) { 36.dp.toPx() }, start.width, 1f)
            // The 48dp start target and the card padding set the height.
            assertEquals(with(rule.density) { (if (isPhone) 56.dp else 64.dp).toPx() }, row.height, 1f)
        }
    }

    /** Unfolded layout: a long film name gives way, and both badges stay whole (CATALOG-CLASS-010). */
    @Test fun unfoldedFilmRowShowsBothBadgesWhole() {
        val c = CalculatorController(LaunchPresetFilmCatalogV2.films)
        c.selectFilm("foma-fomapan-200")
        val longName = "Fomapan 200 Creative ".repeat(6).trim()
        val fixture = c.state.value.run { copy(slotStates = slotStates.map { it.copy(selectedFilmName = longName) }) }
        // The badges leave after three seconds, so the clock only moves by hand.
        rule.mainClock.autoAdvance = false
        rule.setContent {
            PTimerTheme { Box(Modifier.requiredSize(673.dp, 841.dp)) { ShootingScreenHarness(fixture) } }
        }
        rule.mainClock.advanceTimeBy(500)

        fun bounds(tag: String) = rule.onNodeWithTag(tag, useUnmergedTree = true).fetchSemanticsNode().boundsInRoot
        fun layoutOf(text: String) = mutableListOf<TextLayoutResult>().also {
            rule.onNodeWithText(text, useUnmergedTree = true).fetchSemanticsNode()
                .config[SemanticsActions.GetTextLayoutResult].action!!.invoke(it)
        }.single()
        fun nameBounds() = rule.onNodeWithText(longName, useUnmergedTree = true).fetchSemanticsNode().boundsInRoot
        val row = bounds("film-selection-row-0")
        val name = nameBounds()
        for ((kind, text) in listOf("color" to "Black & White", "polarity" to "Negative")) {
            val layout = layoutOf(text)
            val needed = ceil(layout.multiParagraph.maxIntrinsicWidth)
            val badge = bounds("film-classification-$kind-0")
            assertTrue("$text is cut: needs $needed, has ${layout.size.width}", needed <= layout.size.width)
            assertTrue("$text $badge overlaps the name $name or leaves $row", badge.left >= name.right && badge.right <= row.right)
        }

        assertTrue("The name must be the part that gives way", layoutOf(longName).isLineEllipsized(0))

        // Hidden badges leave the merged tree only; the unmerged tree keeps them.
        rule.onNodeWithText("Negative").assertExists()
        // Hiding also checks the real elapsed time, not only the test clock.
        Thread.sleep(FilmClassificationBadgeVisibility.DISPLAY_DURATION_MILLIS)
        rule.mainClock.advanceTimeBy(4_000)
        rule.onNodeWithText("Negative").assertDoesNotExist()
        assertEquals("The name moved when the badges left", name, nameBounds())
        assertEquals("The row changed when the badges left", row, bounds("film-selection-row-0"))
    }
}
