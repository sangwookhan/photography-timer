// Copyright © 2026 Sangwook Han
// SPDX-License-Identifier: Apache-2.0

package com.sangwook.ptimer.app.vm

import com.sangwook.ptimer.R
import com.sangwook.ptimer.app.notify.TimerAlarmPlayer
import com.sangwook.ptimer.app.persistence.PersistenceWriter
import com.sangwook.ptimer.app.timer.exposureLine
import com.sangwook.ptimer.app.ui.shooting.adjustedShutterLabelState
import com.sangwook.ptimer.core.catalog.LaunchPresetFilmCatalogV2
import com.sangwook.ptimer.core.exposure.ExposureScale
import com.sangwook.ptimer.core.exposure.FilterExposureLoss
import com.sangwook.ptimer.core.exposure.FilterInventory
import com.sangwook.ptimer.core.exposure.FilterItem
import com.sangwook.ptimer.core.exposure.FilterItemBehavior
import com.sangwook.ptimer.core.exposure.FilterRegisteredValue
import com.sangwook.ptimer.core.exposure.FilterSet
import com.sangwook.ptimer.core.exposure.FilterSetColor
import com.sangwook.ptimer.core.exposure.FilterSource
import com.sangwook.ptimer.core.exposure.FilterValueUnit
import com.sangwook.ptimer.core.exposure.MountedAuxiliaryFilter
import com.sangwook.ptimer.core.persistence.NoOpWorkspacePersistenceStore
import com.sangwook.ptimer.core.slots.CameraSlotId
import com.sangwook.ptimer.core.target.TargetShutterDisplayState
import com.sangwook.ptimer.core.timer.TimerIdentity
import com.sangwook.ptimer.core.timer.TimerStatus
import java.io.File
import java.time.Instant
import java.util.UUID
import kotlin.math.abs
import kotlin.math.pow
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.MutableStateFlow
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * ND off (FILTER-ND-OFF-001..010, SHELL-064): the result, total, timer and
 * record leave the ND wheels out while the wheels keep their selections;
 * every operation but Start turns ND on again. (iOS: `NDOffTests`.)
 */
class NdOffTest {

    private val thirtieth = 1.0 / 30.0
    private val films = LaunchPresetFilmCatalogV2.films
    private val triX = films.first { it.canonicalStockName == "Tri-X 400" }

    // --- S1: shared examples ---

    @Test
    fun ndOffMatchesSharedExamples() {
        val examples = sharedExamples()
        assertEquals(6, examples.size)
        for (example in examples) {
            val name = example.description
            val scene = Scene(example.base, example.wheels, example.auxiliary)
            val c = scene.controller
            val on = c.state.value
            val onSeconds = scene.startedSeconds()
            assertEquals(name, example.canTurnOff, on.canTurnNdOff)
            assertFalse(name, on.isNdOffShown)

            c.toggleNdOff()
            if (!example.canTurnOff) {
                assertFalse(name, c.isNdOffApplied)
                assertEquals(name, on, c.state.value)
                continue
            }
            val off = c.state.value
            val zeroWheels = Scene(example.base, example.wheels.map { 0.0 }, example.auxiliary)
            assertTrue(name, c.isNdOffApplied)
            assertTrue(name, off.isNdOffShown)
            val offSeconds = scene.startedSeconds()
            assertEquals(name, example.offSeconds!!, offSeconds, example.tolerance)
            assertEquals(name, zeroWheels.startedSeconds(), offSeconds, 1e-12)
            assertEquals(name, example.offNotation, off.adjustedNotation.fullText)
            assertEquals(name, example.offTotal, off.filterStatus.totalStopsText)
            assertFalse(name, off.filterStatus.totalIsMaximum)
            assertEquals(name, example.offTotal.takeIf { example.wheels.size >= 2 }, off.ndTotalStopsText)
            assertFalse(name, off.ndTotalIsMaximum)
            assertEquals("The wheels keep their selections: $name", on.filterWheels, off.filterWheels)
            assertEquals(name, on.filterStatus.idleSourceSummary, off.filterStatus.idleSourceSummary)

            c.toggleNdOff()
            assertEquals(name, on, c.state.value)
            assertEquals(name, onSeconds, scene.startedSeconds(), 0.0)
        }
        val atLimit = examples.last()
        val limited = Scene(atLimit.base, atLimit.wheels, atLimit.auxiliary).controller.state.value
        assertTrue("The last example sits on the 30-stop limit while ND is on.", limited.filterStatus.totalIsMaximum)
    }

    // --- S2: record ---

    @Test
    fun timerStartedWithNdOffRecordsAuxiliaryOnly() {
        val scene = Scene(thirtieth, listOf(10.0, 6.0), listOf(2.5))
        val c = scene.controller
        val on = c.state.value

        c.toggleNdOff()
        c.startFromAdjusted()
        val (duration, identity) = scene.started.single()
        assertEquals(thirtieth * 2.0.pow(2.5), duration, 1e-9)
        assertEquals(2.5, identity.ndStops!!, 1e-9)
        assertEquals("Kit: Red 1 2.5 stops", identity.filterReferenceText)
        assertEquals(1, identity.filterSummary!!.size)

        c.toggleNdOff()
        assertEquals(on, c.state.value)
    }

    /** WORKSPACE-CARD-002: a film timer started from Adjusted Shutter names
     *  its source by whether ND contributed to its record. */
    @Test
    fun filmTimerSourceLabelTellsWhetherNdContributed() {
        fun sources(auxiliary: List<Double>): List<String?> {
            val scene = Scene(1.0, listOf(10.0, 6.0), auxiliary)
            scene.controller.selectFilm(triX.id)
            scene.controller.startFromAdjusted()
            scene.controller.toggleNdOff()
            scene.controller.startFromAdjusted()
            assertTrue(scene.started.all { it.second.subtitle.startsWith("Adjusted Exposure ") })
            return scene.started.map { sourceOf(it.first, it.second) }
        }
        assertEquals(listOf("Adjusted Exposure", "Exposure without ND"), sources(auxiliary = listOf(2.5)))
        assertEquals(listOf("Adjusted Exposure", "Exposure without ND"), sources(auxiliary = emptyList()))

        // A record without a captured filter list cannot tell.
        val old = TimerIdentity(title = "C1 · Tri-X 400", subtitle = "Adjusted Exposure 1s", ndStops = 0.0, filmName = "Tri-X 400")
        assertEquals("Adjusted Exposure", sourceOf(1.0, old))
    }

    /** WORKSPACE-CARD-002, TIMER-IDENTITY-002: without film the source is
     *  Calculated, with or without ND, for a saved timer too. */
    @Test
    fun timerStartedWithoutFilmReadsCalculated() {
        val scene = Scene(thirtieth, listOf(10.0, 6.0), listOf(2.5))
        scene.controller.startFromAdjusted()
        scene.controller.toggleNdOff()
        scene.controller.startFromAdjusted()
        assertEquals(listOf("Calculated", "Calculated"), scene.started.map { sourceOf(it.first, it.second) })

        val saved = TimerIdentity(title = "C1 · No film", subtitle = "Adjusted Exposure 1s", ndStops = 3.0, filmName = "No film")
        assertEquals("Calculated", sourceOf(1.0, saved))
        // A record that does not say whether it had film keeps its own words.
        assertEquals("Adjusted Exposure", sourceOf(1.0, saved.copy(filmName = null)))
    }

    // --- S3: film ---

    @Test
    fun ndOffFilmMatchesZeroNdWheels() {
        val scene = Scene(1.0, listOf(10.0, 6.0), listOf(2.5))
        val zero = Scene(1.0, listOf(0.0, 0.0), listOf(2.5))
        for (c in listOf(scene.controller, zero.controller)) {
            c.selectFilm(triX.id)
            c.setTargetShutter(60.0)
        }
        scene.controller.toggleNdOff()

        val off = scene.controller.state.value
        val reference = zero.controller.state.value
        assertEquals(reference.adjustedNotation, off.adjustedNotation)
        assertEquals(reference.correctedNotation, off.correctedNotation)
        assertEquals(reference.confidenceLabel, off.confidenceLabel)
        assertEquals(reference.hint, off.hint)
        assertEquals(reference.targetDisplay, off.targetDisplay)

        scene.controller.startFromCorrected()
        zero.controller.startFromCorrected()
        val (duration, identity) = scene.started.single()
        assertEquals(zero.started.single().first, duration, 1e-9)
        assertEquals(2.0.pow(2.5), identity.adjustedShutterSeconds!!, 1e-9)
        assertTrue("The film applies a numeric correction here.", duration > identity.adjustedShutterSeconds!!)
        assertEquals(2.5, identity.ndStops!!, 1e-9)
    }

    // --- S4: per camera, not saved ---

    @Test
    fun ndOffIsPerCameraAndNotSaved() {
        val scene = Scene(thirtieth, listOf(10.0, 6.0), listOf(2.5))
        val c = scene.controller
        c.selectSlot(CameraSlotId.camera2)
        c.setShutterIndex(shutterIndex(1.0))
        c.setNdIndex(3)
        c.selectSlot(CameraSlotId.camera1)
        val on = c.state.value
        val saved = c.exportCameraList()

        c.toggleNdOff()
        assertTrue(c.state.value.slotStates[0].isNdOffShown)
        assertEquals("The second camera stays on.", on.slotStates[1], c.state.value.slotStates[1])
        assertFalse(c.state.value.slotStates[1].canTurnNdOff)
        assertEquals("Nothing about ND off is stored.", saved, c.exportCameraList())

        val relaunched = CalculatorController(
            films = films,
            initialCameraList = c.exportCameraList(),
            inventoryModel = scene.inventory,
        )
        assertFalse(relaunched.isNdOffApplied)
        assertTrue(relaunched.state.value.slotStates.none { it.isNdOffShown })
        assertEquals(listOf(10.0, 6.0), wheelStops(relaunched))
        assertEquals(on.adjustedNotation, relaunched.state.value.adjustedNotation)

        assertTrue(c.isNdOffApplied)
        c.selectSlot(CameraSlotId.camera2)
        assertFalse(c.isNdOffApplied)
        c.selectSlot(CameraSlotId.camera1)
        assertFalse("Leaving the page turned ND on.", c.isNdOffApplied)
        assertEquals(listOf(10.0, 6.0), wheelStops(c))
        assertEquals(on.adjustedNotation, c.state.value.adjustedNotation)
    }

    // --- S5: everything but Start turns ND on ---

    @Test
    fun everythingButStartTurnsNdOn() {
        var now = Instant.parse("2027-01-01T00:00:00Z")
        val timers = ShootingViewModel(
            store = NoOpWorkspacePersistenceStore(),
            scope = CoroutineScope(Dispatchers.Unconfined),
            clock = { now },
            alarmPlayer = SilentAlarmPlayer(),
            persistenceWriter = PersistenceWriter { it() },
        )
        val c = Scene(thirtieth, listOf(10.0, 6.0), listOf(2.5)) { d, id ->
            timers.onEvent(ShootingIntent.StartTimer(d, id))
        }.controller
        val on = c.state.value

        // Counterexamples: Start, a timer finishing, Start again.
        c.toggleNdOff()
        c.startFromAdjusted()
        assertTrue(c.isNdOffApplied)
        now = now.plusSeconds(5)
        timers.tick(now)
        assertEquals(TimerStatus.completed, timers.uiState.value.history.single().status)
        assertTrue("A timer finishing is not an operation.", c.isNdOffApplied)
        c.startFromAdjusted()
        assertTrue(c.isNdOffApplied)
        val cards = timers.uiState.value.run { active + history }
        assertEquals(listOf(2.5, 2.5), cards.map { it.identity.ndStops })
        // A wheel re-emitting its committed row at rest is not an operation either.
        c.setNdWheelValue(c.state.value.filterWheels[0].id, c.state.value.filterWheels[0].committedIndex)
        c.setShutterIndex(c.state.value.shutterIndex)
        assertTrue(c.isNdOffApplied)

        // A wheel's first adjustment or removal only turns ND on.
        val wheel = c.state.value.filterWheels[0]
        c.setNdWheelValue(wheel.id, wheel.committedIndex - 1)
        assertFalse(c.isNdOffApplied)
        assertEquals(on, c.state.value)
        c.toggleNdOff()
        c.adjustFilterWheel(wheel.id, FilterWheelAdjustmentDirection.increment)
        assertFalse(c.isNdOffApplied)
        assertEquals(on, c.state.value)

        // Base Shutter: turned on, then handled as usual.
        c.toggleNdOff()
        c.setShutterIndex(shutterIndex(1.0 / 15.0))
        assertFalse(c.isNdOffApplied)
        val fifteenth = Scene(1.0 / 15.0, listOf(10.0, 6.0), listOf(2.5)).controller.state.value
        assertEquals(fifteenth.adjustedNotation, c.state.value.adjustedNotation)
        c.setShutterIndex(on.shutterIndex)

        // Choosing the current notation again.
        c.toggleNdOff()
        c.setNotationMode(c.state.value.ndNotationMode)
        assertFalse(c.isNdOffApplied)

        // Opening Shooting Filters and leaving the foreground call the one place.
        c.toggleNdOff()
        assertTrue(c.prepareForInput())
        assertEquals(on, c.state.value)

        // Adding a wheel returns the result to its value with ND on.
        c.toggleNdOff()
        c.addFilterWheel(FilterSource.Standard)
        assertFalse(c.isNdOffApplied)
        assertEquals(listOf(10.0, 6.0, 0.0), wheelStops(c))
        assertEquals(on.adjustedNotation, c.state.value.adjustedNotation)
    }

    // --- S6: preview ---

    @Test
    fun ndOffPreviewShowsOppositeAndYieldsToOtherInput() {
        val scene = Scene(thirtieth, listOf(10.0, 6.0), listOf(2.5))
        val c = scene.controller
        val on = c.state.value

        // On: the preview shows off; cancelling restores.
        c.beginNdOffPreview()
        assertTrue(c.state.value.isNdOffShown)
        assertFalse(c.isNdOffApplied)
        assertEquals("1/5 (0.189s)", c.state.value.adjustedNotation.fullText)
        assertEquals("2.5", c.state.value.filterStatus.totalStopsText)
        c.cancelNdOffPreview()
        assertEquals(on, c.state.value)

        // Off: the preview shows on.
        c.toggleNdOff()
        c.beginNdOffPreview()
        assertTrue(c.isNdOffApplied)
        assertEquals("Only the applied state differs from ND on.", on, c.state.value.copy(
            isNdOffApplied = false,
            slotStates = c.state.value.slotStates.map { it.copy(isNdOffApplied = false) },
        ))

        // Start ends the preview and uses the applied state.
        c.startFromAdjusted()
        assertTrue(c.state.value.isNdOffShown)
        assertTrue(c.isNdOffApplied)
        assertEquals(thirtieth * 2.0.pow(2.5), scene.started.single().first, 1e-9)
        assertEquals(2.5, scene.started.single().second.ndStops!!, 1e-9)
        c.applyNdOffPreview()
        assertTrue("Releasing after Start cancelled the preview changes nothing.", c.isNdOffApplied)

        // Any other input ends the preview and turns ND on.
        c.beginNdOffPreview()
        c.resetActiveSlotSettings()
        assertFalse(c.isNdOffApplied)
        assertFalse(c.state.value.isNdOffShown)

        // Releasing inside applies the preview; a release after another
        // input cancelled it does not.
        val released = Scene(thirtieth, listOf(10.0, 6.0), listOf(2.5)).controller
        released.beginNdOffPreview()
        released.applyNdOffPreview()
        assertTrue(released.isNdOffApplied)
        released.prepareForInput()
        released.beginNdOffPreview()
        released.prepareForInput()
        released.applyNdOffPreview()
        assertFalse(released.isNdOffApplied)

        // While an ND wheel moves the label does not respond, and the value
        // the wheel settles on is kept (FILTER-ND-OFF-002).
        val moving = released.state.value.filterWheels[0]
        released.setNdWheelActive(moving.id, true)
        released.setNdWheelValue(moving.id, 8)
        released.beginNdOffPreview()
        assertFalse(released.state.value.isNdOffShown)
        released.toggleNdOff()
        assertFalse(released.isNdOffApplied)
        released.setNdWheelActive(moving.id, false)
        assertEquals(listOf(8.0, 6.0), wheelStops(released))

        // A preview ends Required ND guidance.
        val guided = Scene(1.0, listOf(10.0, 6.0), listOf(2.5)).controller
        guided.setTargetShutter(1024.0)
        guided.beginBaseInteraction()
        guided.setShutterIndex(shutterIndex(2.0))
        assertNotEquals(RequiredNDGuidanceState.Phase.Ordinary, guided.state.value.requiredND.phase)
        guided.beginNdOffPreview()
        assertEquals(RequiredNDGuidanceState.Phase.Ordinary, guided.state.value.requiredND.phase)
        assertTrue(guided.state.value.isNdOffShown)
    }

    // --- Screen state ---

    /** V1: the label's wording, the Target comparison's name and whether the
     *  label takes a press follow the shown state (FILTER-ND-OFF-002/005). */
    @Test
    fun adjustedShutterWordingFollowsShownNdState() {
        val c = Scene(thirtieth, listOf(10.0, 6.0), listOf(2.5)).controller
        c.setTargetShutter(60.0)
        fun check(off: Boolean, isPressable: Boolean) {
            val label = adjustedShutterLabelState(c.state.value)
            val names = listOf("Adjusted Shutter" to "ND 적용 셔터", "Shutter without ND" to "ND 제외 셔터")
            val (shown, other) = if (off) names.reversed() else names
            assertEquals(shown, text("values", label.label) to text("values-ko", label.label))
            assertEquals(other, text("values", label.otherLabel) to text("values-ko", label.otherLabel))
            assertEquals(if (off) "ND off" else "ND on", text("values", label.stateDescription))
            assertEquals(
                if (off) "Start timer from shutter without ND" else "Start timer from adjusted shutter",
                text("values", label.startDescription),
            )
            assertEquals(isPressable, label.isPressable)
            val target = c.state.value.targetDisplay as TargetShutterDisplayState.Available
            assertEquals(shown.first, target.state.comparison!!.label)
        }
        check(off = false, isPressable = true)
        assertEquals("1/5 (0.189s)", c.state.value.otherNdAdjustedNotation?.fullText)
        c.beginNdOffPreview()
        check(off = true, isPressable = true)
        c.applyNdOffPreview()
        check(off = true, isPressable = true)
        // The switch assistive technology makes.
        c.toggleNdOff()
        check(off = false, isPressable = true)

        for (wheel in c.state.value.filterWheels) c.setNdWheelValue(wheel.id, 0)
        check(off = false, isPressable = false)
        assertNull(c.state.value.otherNdAdjustedNotation)
    }

    /** V5: the Shooting Filters value uses the working selection alone and no
     *  reciprocity, whatever the ND state (FILTER-ND-OFF-008). */
    @Test
    fun shutterWithoutNdFollowsWorkingSelection() {
        val c = Scene(thirtieth, listOf(10.0, 6.0), listOf(2.5)).controller
        c.selectFilm(triX.id)
        assertEquals("1/30 (0.033s)", c.shutterWithoutNd(emptyList()).fullText)
        val mounts = c.state.value.mountedAuxiliaryFilters
        assertEquals("1/5 (0.189s)", c.shutterWithoutNd(mounts).fullText)
        c.toggleNdOff()
        assertEquals(c.state.value.adjustedNotation, c.shutterWithoutNd(mounts))
    }

    // --- Helpers ---

    /** The text of a string resource, read from the source file. */
    private fun text(folder: String, id: Int): String {
        val name = R.string::class.java.fields.first { it.getInt(null) == id }.name
        return Regex("""<string name="$name">(.*)</string>""")
            .find(File("src/main/res/$folder/strings.xml").readText())!!.groupValues[1]
    }

    private inner class Scene(
        base: Double,
        wheels: List<Double>,
        auxiliary: List<Double>,
        onStart: (Double, TimerIdentity) -> Unit = { _, _ -> },
    ) {
        val started = mutableListOf<Pair<Double, TimerIdentity>>()
        val inventory: FilterInventoryModel
        val controller: CalculatorController

        init {
            val auxiliaryItems = auxiliary.mapIndexed { index, stops ->
                if (stops > 0) {
                    FilterItem("Red ${index + 1}", FilterItemBehavior.Color(FilterExposureLoss(stops), FilterSetColor.red))
                } else {
                    FilterItem("GND ${index + 1}", FilterItemBehavior.Gnd(FilterRegisteredValue(2.0, FilterValueUnit.stops)))
                }
            }
            // The Standard ladder holds whole stops; a non-whole wheel is a
            // Filter Set ND item.
            val wheelItems = wheels.filter { it % 1.0 != 0.0 }
                .map { FilterItem("ND $it", FilterItemBehavior.Fixed(FilterRegisteredValue(it, FilterValueUnit.stops))) }
            val kit = FilterSet("Kit", FilterSetColor.red, auxiliaryItems + wheelItems)
            inventory = FilterInventoryModel(
                initial = FilterInventory(listOf(kit)),
                persistenceWriter = PersistenceWriter { it() },
            )
            controller = CalculatorController(
                films = films,
                onStart = { d, id -> started += d to id; onStart(d, id) },
                inventoryModel = inventory,
            )
            controller.arrangeCandidateFilterSets(listOf(kit.id))
            controller.setShutterIndex(shutterIndex(base))
            wheels.forEachIndexed { index, stops ->
                val whole = stops % 1.0 == 0.0
                if (index > 0) controller.addFilterWheel(if (whole) FilterSource.Standard else FilterSource.FilterSet(kit.id))
                val wheel = controller.state.value.filterWheels[index]
                controller.setNdWheelValue(
                    wheel.id,
                    if (whole) stops.toInt() else wheel.rows.indexOfFirst { it.contributionStops == stops },
                )
            }
            val mounts = auxiliaryItems.map { MountedAuxiliaryFilter(kit.id, it.id, MountedAuxiliaryFilter.initialChoice(it)!!) }
            assertNull(controller.applyShootingFilters(listOf(kit.id), mounts))
            assertEquals(wheels, wheelStops(controller))
        }

        /** The exact result, as the timer it would start. */
        fun startedSeconds(): Double {
            controller.startFromAdjusted()
            return started.last().first
        }
    }

    private class SilentAlarmPlayer : TimerAlarmPlayer {
        override val soundingTimerId = MutableStateFlow<UUID?>(null)
        override fun playAlarm(timerId: UUID) = Unit
        override fun stop() = Unit
    }

    private fun sourceOf(seconds: Double, identity: TimerIdentity): String? = TimerCardState(
        id = UUID(0, 1),
        order = 1,
        identity = identity,
        status = TimerStatus.running,
        remainingSeconds = seconds,
        endDate = Instant.EPOCH,
        remainingAtCancelSeconds = null,
        durationSeconds = seconds,
    ).exposureLine()?.source

    private fun wheelStops(c: CalculatorController): List<Double> =
        c.state.value.filterWheels.map { it.rows[it.committedIndex].contributionStops }

    private fun shutterIndex(seconds: Double): Int =
        ExposureScale.oneThirdStop.shutterSteps.let { steps -> steps.indices.minBy { abs(steps[it].seconds / seconds - 1) } }

    private data class Example(
        val description: String,
        val base: Double,
        val wheels: List<Double>,
        val auxiliary: List<Double>,
        val canTurnOff: Boolean,
        val offSeconds: Double?,
        val offNotation: String?,
        val offTotal: String?,
        val tolerance: Double,
    )

    /** Read as text: this module's tests have no JSON parser. */
    private fun sharedExamples(): List<Example> {
        var dir: File? = File(System.getProperty("user.dir")!!).absoluteFile
        while (dir != null && !File(dir, FIXTURE).exists()) dir = dir.parentFile
        val cases = File(checkNotNull(dir) { "$FIXTURE not found" }, FIXTURE).readText().substringAfter("\"cases\"")
        return Regex("\\{[^}]*}").findAll(cases).map { it.value }.map { case ->
            fun raw(key: String) = Regex("\"$key\"\\s*:\\s*(\"[^\"]*\"|\\[[^]]*]|[^,\\s}]+)").find(case)!!.groupValues[1]
            fun text(key: String) = raw(key).takeIf { it != "null" }?.trim('"')
            fun list(key: String) = raw(key).trim('[', ']').split(",").filter { it.isNotBlank() }.map { it.trim().toDouble() }
            Example(
                description = text("description")!!,
                base = raw("baseShutterSeconds").toDouble(),
                wheels = list("wheelStops"),
                auxiliary = list("auxiliaryStops"),
                canTurnOff = raw("canTurnOff").toBooleanStrict(),
                offSeconds = text("expectedOffSeconds")?.toDouble(),
                offNotation = text("expectedOffNotation"),
                offTotal = text("expectedOffTotalStopsText"),
                tolerance = raw("tolerance").toDouble(),
            )
        }.toList()
    }

    private companion object {
        const val FIXTURE = "shared/test-fixtures/nd-off-golden.json"
    }
}
