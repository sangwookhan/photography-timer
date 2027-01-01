// Copyright © 2026 Sangwook Han
// SPDX-License-Identifier: Apache-2.0

package com.sangwook.ptimer.app.ui.shooting

import android.content.res.Configuration
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.width
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.graphics.luminance
import androidx.compose.ui.graphics.toPixelMap
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalResources
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.test.captureToImage
import androidx.compose.ui.test.click
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.performSemanticsAction
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.swipeUp
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import com.sangwook.ptimer.app.persistence.PersistenceWriter
import com.sangwook.ptimer.app.vm.CalculatorController
import com.sangwook.ptimer.app.vm.FilterInventoryModel
import com.sangwook.ptimer.core.catalog.LaunchPresetFilmCatalogV2
import com.sangwook.ptimer.core.exposure.FilterExposureLoss
import com.sangwook.ptimer.core.exposure.FilterInventory
import com.sangwook.ptimer.core.exposure.FilterItem
import com.sangwook.ptimer.core.exposure.FilterItemBehavior
import com.sangwook.ptimer.core.exposure.FilterSet
import com.sangwook.ptimer.core.exposure.FilterSetColor
import com.sangwook.ptimer.core.exposure.FilterSource
import com.sangwook.ptimer.core.exposure.MountedAuxiliaryFilter
import com.sangwook.ptimer.ui.theme.PTimerTheme
import java.util.Locale
import kotlin.math.ceil
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test

/** The last Base Shutter step, 30 s. */
private const val LongestBase = "longest"

/** ND off on the screen (FILTER-ND-OFF-003/005/008): only the changed parts
 *  are drawn and measured. (iOS: `NDOffScreenTests`.) */
class NdOffLayoutTest {
    @get:Rule val rule = createComposeRule()

    private val red = FilterItem("Red", FilterItemBehavior.Color(FilterExposureLoss(2.5), FilterSetColor.red))
    private val kit = FilterSet("Kit", FilterSetColor.red, listOf(red))
    private val mount = MountedAuxiliaryFilter(kit.id, red.id, MountedAuxiliaryFilter.initialChoice(red)!!)

    /** Film, ND wheels of 10 and 6 stops, one 2.5-stop auxiliary filter. */
    private fun controller(base: String) = CalculatorController(
        films = LaunchPresetFilmCatalogV2.films,
        inventoryModel = FilterInventoryModel(initial = FilterInventory(listOf(kit)), persistenceWriter = PersistenceWriter { it() }),
    ).apply {
        selectFilm("adox-chs-100-ii")
        applyShootingFilters(listOf(kit.id), listOf(mount))
        setNdWheelValue(state.value.filterWheels[0].id, 10)
        addFilterWheel(FilterSource.Standard)
        setNdWheelValue(state.value.filterWheels[1].id, 6)
        setShutterIndex(if (base == LongestBase) state.value.shutterLabels.lastIndex else state.value.shutterLabels.indexOf(base))
    }

    private fun CalculatorController.labelActions() =
        NdOffLabelActions(::beginNdOffPreview, ::applyNdOffPreview, ::cancelNdOffPreview, ::toggleNdOff)

    private val language = mutableStateOf("en")
    private val fontScale = mutableStateOf(1f)

    /** The result card of a 360 dp phone. */
    private val cardWidth = mutableStateOf(348.dp)

    /** The shooting surface's own 1x density, with a phone's presentation. */
    @Composable
    private fun Phone(content: @Composable () -> Unit) {
        val configuration = Configuration(LocalConfiguration.current).apply {
            setLocale(Locale.forLanguageTag(language.value))
            fontScale = this@NdOffLayoutTest.fontScale.value
        }
        val context = LocalContext.current.createConfigurationContext(configuration)
        CompositionLocalProvider(
            LocalConfiguration provides configuration,
            LocalContext provides context,
            LocalResources provides context.resources,
            LocalDensity provides Density(LocalDensity.current.density, 1f),
        ) {
            PTimerTheme { PhoneShootingPresentation(enabled = true, content = content) }
        }
    }

    private fun showCard(controller: () -> CalculatorController) = rule.setContent {
        Phone {
            val c = controller()
            key(c) {
                val state by c.state.collectAsState()
                Box(Modifier.width(cardWidth.value).testTag("card")) {
                    ResultCard(state, c::startFromAdjusted, c::startFromCorrected, {}, c.labelActions())
                }
            }
        }
    }

    private fun bounds(tag: String): Rect = rule.onNodeWithTag(tag, useUnmergedTree = true).fetchSemanticsNode().boundsInRoot

    private fun assertWhole(text: String) {
        // The corrected value can read the same as the adjusted one.
        val nodes = rule.onAllNodesWithText(text, useUnmergedTree = true).fetchSemanticsNodes()
        assertTrue("$text is missing", nodes.isNotEmpty())
        for (node in nodes) {
            val layouts = mutableListOf<TextLayoutResult>()
            node.config[SemanticsActions.GetTextLayoutResult].action!!.invoke(layouts)
            val layout = layouts.single()
            assertEquals(text, 1, layout.lineCount)
            assertTrue("$text is cut", ceil(layout.multiParagraph.maxIntrinsicWidth) <= layout.size.width)
        }
    }

    /** V2 */
    @Test fun ndOffLabelFitsAndKeepsCardHeight() {
        val shown = mutableStateOf(controller("1/30"))
        showCard { shown.value }
        // At the longest base even the value without ND puts its seconds on a
        // second line.
        for (base in listOf("1/30", LongestBase)) for (languageTag in listOf("en", "ko")) for (scale in listOf(1f, 2f)) {
            val c = controller(base)
            rule.runOnIdle { shown.value = c; language.value = languageTag; fontScale.value = scale }
            rule.waitForIdle()
            val onHeight = bounds("card").height
            val onLabel = bounds("nd-off-label")
            rule.runOnIdle { c.toggleNdOff() }
            rule.waitForIdle()
            val name = "$base $languageTag $scale"
            assertWhole(if (languageTag == "ko") "ND 제외 셔터" else "Shutter without ND")
            val value = c.state.value.adjustedNotation
            assertWhole(value.primaryText)
            value.secondsText?.let { assertWhole(it) }
            assertEquals(name, onHeight, bounds("card").height, 0f)
            assertEquals("$name: the label stays", onLabel, bounds("nd-off-label"))
        }
    }

    /** V3 */
    @Test fun ndOffLabelKeepsPlacementWhilePressed() {
        val shown = mutableStateOf(controller("1/30"))
        showCard { shown.value }
        // In a narrow card the longest value with ND takes the line under the
        // label; the shorter one without ND must not move the label back.
        for (base in listOf("1/30", LongestBase)) {
            val c = controller(base)
            rule.runOnIdle { shown.value = c; cardWidth.value = if (base == LongestBase) 280.dp else 348.dp }
            rule.waitForIdle()
            val label = bounds("nd-off-label")
            val value = rule.onAllNodesWithText(c.state.value.adjustedNotation.primaryText, useUnmergedTree = true)
                .fetchSemanticsNodes().first().boundsInRoot
            assertEquals("$base: the value is under the label", base == LongestBase, value.left < label.right)
            val minimum = with(rule.density) { 48.dp.toPx() }
            assertTrue("$base ${label.height}", label.height >= minimum - 1 && label.width >= minimum)
            val card = bounds("card")
            assertTrue("$base: $label inside $card", label.top >= card.top && label.bottom <= card.bottom)
            val others = listOf("Start timer from adjusted shutter", "Start timer from corrected exposure")
                .map { rule.onNodeWithContentDescription(it, useUnmergedTree = true).fetchSemanticsNode().touchBoundsInRoot } +
                bounds("reciprocity-details-entry")
            others.forEach { assertFalse("$base: $label overlaps $it", label.overlaps(it)) }

            val node = rule.onNodeWithTag("nd-off-label", useUnmergedTree = true)
            node.performTouchInput { down(center) }
            rule.waitForIdle()
            assertTrue("$base: a press previews", c.state.value.isNdOffShown)
            assertFalse(c.isNdOffApplied)
            assertEquals(base, label, bounds("nd-off-label"))
            node.performTouchInput { up() }
            rule.waitForIdle()
            assertTrue("$base: a release inside applies", c.isNdOffApplied)
            assertEquals(base, label, bounds("nd-off-label"))

            node.performTouchInput { down(center) }
            rule.waitForIdle()
            assertFalse("$base: a press while off previews on", c.state.value.isNdOffShown)
            node.performTouchInput { moveTo(Offset(center.x, height * 4f)); up() }
            rule.waitForIdle()
            assertTrue("$base: a release outside changes nothing", c.isNdOffApplied && c.state.value.isNdOffShown)

            // A tap too short to show anything, and assistive technology.
            node.performTouchInput { click() }
            rule.waitForIdle()
            assertFalse(c.isNdOffApplied)
            node.performSemanticsAction(SemanticsActions.OnClick)
            rule.waitForIdle()
            assertTrue(c.isNdOffApplied && c.state.value.isNdOffShown)
        }
    }

    /** How far the darkest pixel of the first ND wheel is from its card. */
    private fun wheelContrast(): Float {
        val image = rule.onNodeWithTag("nd-wheel-0").captureToImage().toPixelMap()
        var low = 1f
        var high = 0f
        for (x in 0 until image.width step 2) for (y in image.height / 3 until image.height * 2 / 3) {
            val value = image[x, y].luminance()
            low = minOf(low, value); high = maxOf(high, value)
        }
        return high - low
    }

    /** V4 */
    @Test fun ndWheelCoverTurnsNdOnWithoutMovingWheel() {
        val c = controller("1/30")
        rule.setContent {
            Phone {
                val state by c.state.collectAsState()
                Box(Modifier.width(360.dp).height(602.dp)) {
                    ShootingScreenHarness(
                        state,
                        ndOffLabel = c.labelActions(),
                        onPrepareForInput = { c.prepareForInput() },
                        onNdWheelValue = c::setNdWheelValue,
                        onNdWheelActive = c::setNdWheelActive,
                    )
                }
            }
        }
        rule.waitForIdle()
        fun covers() = rule.onAllNodesWithTag("nd-wheel-cover", useUnmergedTree = true).fetchSemanticsNodes()
        fun stops() = c.state.value.filterWheels.map { it.rows[it.committedIndex].contributionStops }
        val on = wheelContrast()
        assertEquals(0, covers().size)

        val label = rule.onNodeWithTag("nd-off-label", useUnmergedTree = true)
        label.performTouchInput { down(center) }
        rule.mainClock.advanceTimeBy(500)
        rule.waitForIdle()
        assertTrue(c.state.value.isNdOffShown)
        assertTrue("dimmed in a preview", wheelContrast() < on * 0.8f)
        assertEquals("no cover in a preview", 0, covers().size)
        label.performTouchInput { up() }
        rule.mainClock.advanceTimeBy(500)
        rule.waitForIdle()
        assertTrue(c.isNdOffApplied)
        assertTrue("dimmed while off", wheelContrast() < on * 0.8f)
        assertEquals(2, covers().size)
        val header = bounds("shooting-filters-header-button")
        val plus = rule.onNodeWithContentDescription("Add filter").fetchSemanticsNode().boundsInRoot
        covers().forEach {
            assertFalse(it.boundsInRoot.overlaps(header))
            assertFalse(it.boundsInRoot.overlaps(plus))
        }

        // A tap and a vertical drag only turn ND on.
        for (gesture in listOf("tap", "drag")) {
            if (!c.isNdOffApplied) rule.runOnIdle { c.toggleNdOff() }
            rule.waitForIdle()
            rule.onAllNodesWithTag("nd-wheel-cover", useUnmergedTree = true)[0].performTouchInput {
                if (gesture == "tap") click() else swipeUp()
            }
            rule.waitForIdle()
            assertFalse(gesture, c.isNdOffApplied)
            assertEquals(gesture, listOf(10.0, 6.0), stops())
            assertEquals(gesture, 0, covers().size)
        }
        assertEquals(on, wheelContrast(), 0.02f)
        // The next drag moves the wheel as usual.
        rule.onNodeWithTag("nd-wheel-0").performTouchInput { swipeUp() }
        rule.waitForIdle()
        assertTrue(stops()[0] > 10.0)
    }

    /** V5 */
    @Test fun selectedFiltersPanelKeepsHeight() {
        val c = controller("1/30")
        val mounts = mutableStateOf(listOf<MountedAuxiliaryFilter>())
        rule.setContent {
            Phone {
                Box(Modifier.width(328.dp)) {
                    SelectedFiltersPanel(
                        rows = c.selectedFilterRows(mounts.value),
                        exposureReduction = c.auxiliaryFiltersSubtotal(mounts.value),
                        shutterWithoutNd = c.shutterWithoutNd(mounts.value),
                        rejection = null,
                    )
                }
            }
        }
        for (languageTag in listOf("en", "ko")) for (working in listOf(emptyList(), listOf(mount))) {
            rule.runOnIdle { language.value = languageTag; mounts.value = working }
            rule.waitForIdle()
            assertEquals(with(rule.density) { 125.dp.toPx() }, bounds("shooting-filters-selected-filters").height, 2f)
            assertWhole(if (languageTag == "ko") "ND 제외 셔터" else "Shutter without ND")
            assertWhole(if (working.isEmpty()) "1/30" else "1/5")
            assertWhole(if (working.isEmpty()) "(0.033s)" else "(0.189s)")
        }
    }
}
