// Copyright © 2026 Sangwook Han
// SPDX-License-Identifier: Apache-2.0

package com.sangwook.ptimer.app.vm

import androidx.lifecycle.ViewModel
import androidx.lifecycle.ViewModelProvider
import androidx.lifecycle.ViewModelStore
import com.sangwook.ptimer.app.notify.TimerAlarmPlayer
import com.sangwook.ptimer.app.persistence.PersistenceWriter
import com.sangwook.ptimer.app.persistence.ScopePersistenceWriter
import com.sangwook.ptimer.core.customfilm.CustomFilmLibrary
import com.sangwook.ptimer.core.exposure.AuxiliaryFilterChoice
import com.sangwook.ptimer.core.exposure.FilterExposureLoss
import com.sangwook.ptimer.core.exposure.FilterInventory
import com.sangwook.ptimer.core.exposure.FilterItem
import com.sangwook.ptimer.core.exposure.FilterItemBehavior
import com.sangwook.ptimer.core.exposure.FilterSet
import com.sangwook.ptimer.core.exposure.FilterSetColor
import com.sangwook.ptimer.core.exposure.MountedAuxiliaryFilter
import com.sangwook.ptimer.core.persistence.FilterInventoryStoring
import com.sangwook.ptimer.core.persistence.PersistentFilterInventorySnapshot
import com.sangwook.ptimer.core.persistence.CameraListPersistenceController
import com.sangwook.ptimer.core.persistence.CameraNameSequenceLoadResult
import com.sangwook.ptimer.core.persistence.InMemoryCameraNameSequenceStore
import com.sangwook.ptimer.core.persistence.InMemoryManagedCameraListStore
import com.sangwook.ptimer.core.persistence.ManagedCameraListCodec
import com.sangwook.ptimer.core.persistence.ManagedCameraListLoadResult
import com.sangwook.ptimer.core.persistence.ManagedCameraListStoring
import com.sangwook.ptimer.core.persistence.PersistentManagedCameraList
import com.sangwook.ptimer.core.persistence.PersistentWorkspaceSnapshot
import com.sangwook.ptimer.core.persistence.WorkspacePersistenceStoring
import com.sangwook.ptimer.core.slots.CameraListSnapshot
import com.sangwook.ptimer.core.slots.CameraSlotId
import com.sangwook.ptimer.core.timer.TimerIdentity
import com.sangwook.ptimer.core.timer.TimerStatus
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.test.StandardTestDispatcher
import kotlinx.coroutines.test.TestCoroutineScheduler
import kotlinx.coroutines.test.resetMain
import kotlinx.coroutines.test.setMain
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import java.time.Instant
import java.util.UUID
import kotlinx.coroutines.CoroutineScope

/**
 * Lifecycle-boundary tests for [ShootingAppViewModel] (PTIMER-223): the
 * one-shot timer restore, the debounced calculator persistence collector, the
 * tick loop, and the clear-time flush — all owned by `viewModelScope` rather
 * than the composition. Runs on the JVM: the main dispatcher is swapped for a
 * test dispatcher, and virtual time drives the debounce window and tick loop.
 */
@OptIn(ExperimentalCoroutinesApi::class)
class ShootingAppViewModelTest {

    private val t0: Instant = Instant.parse("2026-07-18T00:00:00Z")

    private val scheduler = TestCoroutineScheduler()
    private val dispatcher = StandardTestDispatcher(scheduler)

    @Before
    fun setUp() {
        Dispatchers.setMain(dispatcher)
    }

    @After
    fun tearDown() {
        Dispatchers.resetMain()
    }

    private class FakeWorkspaceStore : WorkspacePersistenceStoring {
        var toLoad: PersistentWorkspaceSnapshot? = null
        var loadCount = 0
            private set
        var saved: PersistentWorkspaceSnapshot? = null

        override fun loadSnapshot(): PersistentWorkspaceSnapshot? {
            loadCount++
            return toLoad
        }

        override fun saveSnapshot(snapshot: PersistentWorkspaceSnapshot) { saved = snapshot }
        override fun clearSnapshot() { saved = null }
    }

    /** Records every managed-list write the owner submits. */
    private class FakeSlotStore : ManagedCameraListStoring {
        val saved = mutableListOf<PersistentManagedCameraList>()
        override fun load(): ManagedCameraListLoadResult = ManagedCameraListLoadResult.Absent
        override fun save(payload: PersistentManagedCameraList): Boolean { saved += payload; return true }
    }

    private fun PersistentManagedCameraList.calculator(id: String) = cameras.first { it.id == id }.calculator

    private class FakeInventoryStore : FilterInventoryStoring {
        val saved = mutableListOf<PersistentFilterInventorySnapshot>()
        var loads = 0
            private set
        override fun loadSnapshot(): PersistentFilterInventorySnapshot? { loads++; return null }
        override fun saveSnapshot(snapshot: PersistentFilterInventorySnapshot) { saved += snapshot }
        override fun clearSnapshot() {}
    }

    /** In-memory alarm player; no Context, no real playback. */
    private class FakeAlarmPlayer : TimerAlarmPlayer {
        private val _soundingTimerId = MutableStateFlow<UUID?>(null)
        override val soundingTimerId: StateFlow<UUID?> = _soundingTimerId.asStateFlow()
        override fun playAlarm(timerId: UUID) { _soundingTimerId.value = timerId }
        override fun stop() { _soundingTimerId.value = null }
    }

    private val identity = TimerIdentity(title = "Camera 1 · No film", slotLabel = "C1")

    private fun holder(
        timerStore: WorkspacePersistenceStoring = FakeWorkspaceStore(),
        slotStore: ManagedCameraListStoring = FakeSlotStore(),
        initialCameraList: CameraListSnapshot? = null,
        completionNotifier: TimerCompletionNotifier = TimerCompletionNotifier {},
        clock: () -> Instant = { t0 },
        inventoryStore: FilterInventoryStoring = FakeInventoryStore(),
        initialInventory: FilterInventory? = null,
        initialInventoryIsStoreRead: Boolean = initialInventory != null,
        cameraListPersistence: CameraListPersistenceController = CameraListPersistenceController(
            managedStore = slotStore,
            sequenceStore = InMemoryCameraNameSequenceStore(CameraNameSequenceLoadResult.Value(5)),
        ),
        needsInitialCameraListSave: Boolean = false,
    ): ShootingAppViewModel = ShootingAppViewModel(
        films = emptyList(),
        library = CustomFilmLibrary(),
        initialCameraList = initialCameraList,
        timerStore = timerStore,
        alarmPlayer = FakeAlarmPlayer(),
        cameraListPersistence = cameraListPersistence,
        needsInitialCameraListSave = needsInitialCameraListSave,
        completionNotifier = completionNotifier,
        inventoryStore = inventoryStore,
        initialInventory = initialInventory,
        initialInventoryIsStoreRead = initialInventoryIsStoreRead,
        clock = clock,
        // Shares the test scheduler so ordered reads and submitted writes run
        // under virtual time and the tests can assert exact debounce timing.
        persistence = ScopePersistenceWriter(dispatcher),
    )

    /** A persisted workspace snapshot holding one running 100 s timer started at [t0]. */
    private fun seededWorkspaceSnapshot(): PersistentWorkspaceSnapshot {
        val seed = FakeWorkspaceStore()
        val seeder = ShootingViewModel(
            store = seed,
            scope = CoroutineScope(Dispatchers.Unconfined),
            clock = { t0 },
            alarmPlayer = FakeAlarmPlayer(),
            persistenceWriter = PersistenceWriter { it() },
        )
        seeder.onEvent(ShootingIntent.StartTimer(100.0, identity))
        return seed.saved!!
    }

    @Test
    fun initRestoresPersistedTimersExactlyOnce() {
        val store = FakeWorkspaceStore().apply { toLoad = seededWorkspaceSnapshot() }
        val sut = holder(timerStore = store, clock = { t0.plusSeconds(40) })

        // runCurrent, not advanceUntilIdle: the restored timer is running, so
        // the tick loop would keep rescheduling forever under a fixed clock.
        scheduler.runCurrent()

        assertEquals(1, sut.timers.uiState.value.active.size)
        assertEquals(60.0, sut.timers.uiState.value.active.first().remainingSeconds, 1e-6)
        // One read per ViewModel lifetime: a recreation reuses the retained
        // instance, so no further composition-driven read can happen.
        assertEquals(1, store.loadCount)
    }

    /** A start pressed while the saved timers are still being read joins them. */
    @Test
    fun startPressedBeforeRestoreKeepsStoredTimers() {
        val store = FakeWorkspaceStore().apply { toLoad = seededWorkspaceSnapshot() }
        val sut = holder(timerStore = store)
        sut.onTimerEvent(ShootingIntent.StartTimer(20.0, identity))
        scheduler.runCurrent()

        assertEquals(listOf(20.0, 100.0), sut.timers.uiState.value.active.map { it.durationSeconds })
        assertEquals(listOf(100.0, 20.0), store.saved!!.timers.map { it.snapshot.duration })
    }

    @Test
    fun timersAndTheirCapturedCameraIdentitySurviveCameraDataRecovery() {
        listOf(ManagedCameraListLoadResult.Undecodable, ManagedCameraListLoadResult.ReadFailed).forEach { stored ->
            val timerStore = FakeWorkspaceStore().apply { toLoad = seededWorkspaceSnapshot() }
            val persistence = CameraListPersistenceController(
                managedStore = InMemoryManagedCameraListStore(stored),
                sequenceStore = InMemoryCameraNameSequenceStore(CameraNameSequenceLoadResult.Value(5)),
            )
            val restored = persistence.restore()
            val sut = holder(
                timerStore = timerStore,
                initialCameraList = restored.list,
                cameraListPersistence = persistence,
                needsInitialCameraListSave = restored.needsInitialSave,
                clock = { t0.plusSeconds(40) },
            )
            scheduler.runCurrent()

            val timer = sut.timers.uiState.value.active.single()
            assertEquals(identity, timer.identity)
            assertEquals(60.0, timer.remainingSeconds, 1e-6)
            // Timer persistence is independent: whatever it rewrites keeps the captured identity.
            timerStore.saved?.let { assertEquals(identity, it.timers.single().identity) }
        }
    }

    @Test
    fun calculatorChangePersistsOnlyAfterTheDebounceWindow() {
        val slotStore = FakeSlotStore()
        val sut = holder(slotStore = slotStore)
        scheduler.advanceUntilIdle()

        sut.calculator.setShutterIndex(5)
        scheduler.advanceTimeBy(399)
        scheduler.runCurrent()
        assertEquals(0, slotStore.saved.size)

        scheduler.advanceTimeBy(1)
        scheduler.advanceUntilIdle()
        assertEquals(1, slotStore.saved.size)
        assertEquals(5, slotStore.saved.single().calculator("camera1")?.shutterIndex)
    }

    @Test
    fun rapidCalculatorChangesCoalesceIntoOneLatestWrite() {
        val slotStore = FakeSlotStore()
        val sut = holder(slotStore = slotStore)
        scheduler.advanceUntilIdle()

        sut.calculator.setShutterIndex(3)
        scheduler.advanceTimeBy(200)
        sut.calculator.setShutterIndex(7)
        scheduler.advanceTimeBy(400)
        scheduler.advanceUntilIdle()

        assertEquals(1, slotStore.saved.size)
        assertEquals(7, slotStore.saved.single().calculator("camera1")?.shutterIndex)
    }

    @Test
    fun freshLaunchWithoutCalculatorChangesWritesNoSlotSession() {
        val slotStore = FakeSlotStore()
        holder(slotStore = slotStore)
        scheduler.advanceUntilIdle()
        scheduler.advanceTimeBy(1_000)
        scheduler.advanceUntilIdle()

        assertEquals(0, slotStore.saved.size)
    }

    @Test
    fun tickLoopAdvancesAndAutoCompletesRunningTimers() {
        var now = t0
        val sut = holder(clock = { now })
        scheduler.advanceUntilIdle()

        sut.timers.onEvent(ShootingIntent.StartTimer(10.0, identity))
        scheduler.runCurrent()
        assertTrue(sut.timers.hasRunningTimers)

        now = t0.plusSeconds(1)
        scheduler.advanceTimeBy(1_000)
        assertEquals(9.0, sut.timers.uiState.value.active.first().remainingSeconds, 1e-6)

        now = t0.plusSeconds(11)
        scheduler.advanceTimeBy(10_000)
        scheduler.advanceUntilIdle()
        assertEquals(0, sut.timers.uiState.value.active.size)
        assertEquals(TimerStatus.completed, sut.timers.uiState.value.history.first().status)
        assertTrue(!sut.timers.hasRunningTimers)
    }

    @Test
    fun completionWhileNoUiIsAttachedNotifiesExactlyOnce() {
        // JVM tests have no composition at all, so this exercises exactly the
        // reviewed gap: the tick loop completes a timer while no UI collector
        // exists (mid-recreation), and the owner-scoped transition tracking
        // must still deliver the alert — once.
        var now = t0
        var saveSeconds = 0L
        val notified = mutableListOf<UUID>()
        val sut = holder(
            timerStore = object : WorkspacePersistenceStoring by FakeWorkspaceStore() {
                override fun saveSnapshot(snapshot: PersistentWorkspaceSnapshot) {
                    now = now.plusSeconds(saveSeconds)
                }
            },
            completionNotifier = { card -> notified += card.id },
            clock = { now },
        )
        scheduler.advanceUntilIdle()

        sut.timers.onEvent(ShootingIntent.StartTimer(5.0, identity))
        scheduler.runCurrent()

        now = t0.plusSeconds(6)
        scheduler.advanceTimeBy(6_000)
        scheduler.advanceUntilIdle()
        assertEquals(1, notified.size)

        // Later state emissions in which the completed entry is still present
        // in history (here: a second timer starting) must not re-notify it.
        val completedId = sut.timers.uiState.value.history.single().id
        sut.timers.onEvent(ShootingIntent.StartTimer(100.0, identity))
        scheduler.runCurrent()
        assertEquals(TimerStatus.completed, sut.timers.uiState.value.history.single().status)
        assertEquals(listOf(completedId), notified)

        // A timer that ends while its start is still being saved notifies too.
        saveSeconds = 2
        sut.timers.onEvent(ShootingIntent.StartTimer(1.0, identity))
        scheduler.advanceTimeBy(1_000)
        assertEquals(2, notified.size)
    }

    @Test
    fun notifierFailureDoesNotKillTheCollectorAndRetriesOnTheNextEmission() {
        // The notifier shares a collector with the tick-loop control, so a
        // throwing notification path must not terminate it. Retry policy: a
        // failed id is not marked notified and is retried on the next state
        // emission.
        var now = t0
        var failNext = true
        val notified = mutableListOf<UUID>()
        val sut = holder(
            completionNotifier = { card ->
                if (failNext) {
                    failNext = false
                    throw RuntimeException("notification path failed")
                }
                notified += card.id
            },
            clock = { now },
        )
        scheduler.advanceUntilIdle()

        sut.timers.onEvent(ShootingIntent.StartTimer(5.0, identity))
        scheduler.runCurrent()
        now = t0.plusSeconds(6)
        scheduler.advanceTimeBy(6_000)
        scheduler.advanceUntilIdle()
        // The delivery attempt threw; the failed id was not marked notified.
        assertEquals(0, notified.size)

        // The collector is still alive: starting a second timer produces the
        // next emission, which retries the failed id, and the tick loop keeps
        // being driven — the second timer still auto-completes and notifies.
        sut.timers.onEvent(ShootingIntent.StartTimer(5.0, identity))
        scheduler.runCurrent()
        assertEquals(1, notified.size)
        assertTrue(sut.timers.hasRunningTimers)

        now = t0.plusSeconds(12)
        scheduler.advanceTimeBy(6_000)
        scheduler.advanceUntilIdle()
        assertEquals(2, notified.size)
        assertEquals(0, sut.timers.uiState.value.active.size)
    }

    @Test
    fun restoredCompletedTimersDoNotNotifyOnLaunch() {
        // Contract: completed history entries restored into a new owner are
        // not retroactively re-notified solely because they were restored —
        // this owner never saw them running.
        var now = t0
        val seed = FakeWorkspaceStore()
        val seeder = ShootingViewModel(
            store = seed,
            scope = CoroutineScope(Dispatchers.Unconfined),
            clock = { now },
            alarmPlayer = FakeAlarmPlayer(),
            persistenceWriter = PersistenceWriter { it() },
        )
        seeder.onEvent(ShootingIntent.StartTimer(5.0, identity))
        now = t0.plusSeconds(6)
        seeder.tick(now)
        val snapshotWithCompleted = seed.saved!!

        val notified = mutableListOf<UUID>()
        val store = FakeWorkspaceStore().apply { toLoad = snapshotWithCompleted }
        holder(
            timerStore = store,
            completionNotifier = { card -> notified += card.id },
            clock = { now },
        )
        scheduler.advanceUntilIdle()
        assertEquals(0, notified.size)
    }

    @Test
    fun secondActivityGenerationReceivesTheRetainedOwnerAndSlotState() {
        val slotStore = FakeSlotStore()
        val timerStore = FakeWorkspaceStore()
        val vmStore = ViewModelStore()
        var built = 0
        val factory = object : ViewModelProvider.Factory {
            override fun <T : ViewModel> create(modelClass: Class<T>): T {
                built++
                @Suppress("UNCHECKED_CAST")
                return holder(timerStore = timerStore, slotStore = slotStore) as T
            }
        }

        // First Activity generation: distinct state on both camera slots,
        // Camera 2 active, and a change still inside the debounce window
        // when the recreation happens.
        val gen1 = ViewModelProvider(vmStore, factory)[ShootingAppViewModel::class.java]
        scheduler.advanceUntilIdle()
        gen1.calculator.setShutterIndex(3)
        gen1.calculator.selectSlot(CameraSlotId.camera2)
        gen1.calculator.setShutterIndex(9)

        // Second generation (Activity recreation): the same ViewModelStore
        // must hand back the same owner, factory untouched.
        val gen2 = ViewModelProvider(vmStore, factory)[ShootingAppViewModel::class.java]
        assertSame(gen1, gen2)
        assertEquals(1, built)

        val session = gen2.calculator.exportCameraList()
        assertEquals(CameraSlotId.camera2, session.activeSlotId)
        assertEquals(3, session.snapshots[CameraSlotId.camera1]?.shutterIndex)
        assertEquals(9, session.snapshots[CameraSlotId.camera2]?.shutterIndex)
        // Retention did not depend on a persistence round trip: one workspace
        // read for the whole owner lifetime, across both generations.
        assertEquals(1, timerStore.loadCount)

        // The debounce window that was open across the generation swap still
        // closes with the latest committed state.
        scheduler.advanceTimeBy(400)
        scheduler.advanceUntilIdle()
        assertEquals("camera2", slotStore.saved.last().activeCameraId)
        assertEquals(9, slotStore.saved.last().calculator("camera2")?.shutterIndex)

        vmStore.clear()
    }

    @Test
    fun aNewOwnerRestoresFromTheHandedPersistedSessionOnly() {
        // Scope: this verifies the owner-level boundary — a brand-new owner
        // reconstructs calculator state from a persisted session snapshot and
        // shares nothing with the previous owner's memory. It does NOT
        // exercise the bootstrap/DataStore read path itself (that is the
        // stores' own test territory plus the manual relaunch procedure).
        val slotStore = FakeSlotStore()
        val first = holder(slotStore = slotStore)
        scheduler.advanceUntilIdle()
        first.calculator.selectSlot(CameraSlotId.camera2)
        first.calculator.setShutterIndex(9)
        scheduler.advanceTimeBy(400)
        scheduler.advanceUntilIdle()
        val durable = CameraListPersistenceController(
            managedStore = InMemoryManagedCameraListStore(
                ManagedCameraListCodec.decode(ManagedCameraListCodec.encode(slotStore.saved.last())),
            ),
            sequenceStore = InMemoryCameraNameSequenceStore(CameraNameSequenceLoadResult.Value(5)),
        ).restore().list

        val second = holder(initialCameraList = durable)
        scheduler.advanceUntilIdle()
        val restored = second.calculator.exportCameraList()
        assertEquals(CameraSlotId.camera2, restored.activeSlotId)
        assertEquals(9, restored.snapshots[CameraSlotId.camera2]?.shutterIndex)
    }

    @Test
    fun nearExpiryRestoredTimerStillNotifiesOnItsFirstTickCompletion() {
        // Pins the exact ordering boundary: restore publishes a RUNNING timer
        // (the clock is pre-expiry while the owner constructs and restores),
        // and the coordinator's very first immediate tick already sees a
        // post-expiry clock and completes it — all within one runCurrent().
        // The single ordered collector records the running id before it
        // starts the tick loop, so the completion still notifies, exactly
        // once. With two independent collectors this ordering would be
        // unspecified and the alert could be skipped.
        //
        // Clock call sites, in order: (1) ShootingViewModel construction,
        // (2) restore reconciliation, (3+) coordinator ticks. Calls 1–2 are
        // pre-expiry, calls 3+ post-expiry.
        var clockCalls = 0
        val clock = {
            clockCalls++
            if (clockCalls <= 2) t0.plusMillis(99_900) else t0.plusMillis(100_100)
        }
        val notified = mutableListOf<UUID>()
        val store = FakeWorkspaceStore().apply { toLoad = seededWorkspaceSnapshot() }
        val sut = holder(
            timerStore = store,
            completionNotifier = { card -> notified += card.id },
            clock = clock,
        )

        scheduler.runCurrent()

        assertEquals(0, sut.timers.uiState.value.active.size)
        assertEquals(TimerStatus.completed, sut.timers.uiState.value.history.single().status)
        assertEquals(1, notified.size)
    }

    @Test
    fun theRetainedFilterInventoryIsTheOneTheCalculatorReconcilesAndItPersistsThroughTheWriter() {
        // PTIMER-221: the owner holds ONE inventory model, hands it to the
        // calculator facade, and its writes go through the injected ordered
        // writer (not the calling thread).
        val inventoryStore = FakeInventoryStore()
        val bootstrapped = FilterInventory(listOf(FilterSet("Bootstrap kit", FilterSetColor.teal)))
        val sut = holder(inventoryStore = inventoryStore, initialInventory = bootstrapped)
        scheduler.advanceUntilIdle()

        assertEquals(bootstrapped, sut.filterInventory.value)

        sut.calculator.createFilterSet("NiSi kit", FilterSetColor.red)
        assertEquals(
            listOf("Bootstrap kit", "NiSi kit"),
            sut.filterInventory.value.filterSets.map { it.name },
        )
        assertTrue("The store write is submitted, not run inline.", inventoryStore.saved.isEmpty())

        scheduler.advanceUntilIdle()
        assertEquals(
            listOf("Bootstrap kit", "NiSi kit"),
            inventoryStore.saved.last().filterSets.map { it.name },
        )
    }

    /** FILTER-ND-OFF-004/007 through the app's own assembly: Start with ND
     *  off records the auxiliary filter only and leaves ND off; operating
     *  the started timer turns ND on. */
    @Test
    fun ndOffThroughAppViewModelRecordsAuxiliaryOnly() {
        val red = FilterItem("Red", FilterItemBehavior.Color(FilterExposureLoss(2.5), FilterSetColor.red))
        val kit = FilterSet("Kit", FilterSetColor.red, listOf(red))
        val sut = holder(initialInventory = FilterInventory(listOf(kit)))
        scheduler.runCurrent()
        val calculator = sut.calculator
        calculator.setNdIndex(10)
        calculator.addFilterWheel()
        calculator.setNdWheelValue(calculator.state.value.filterWheels[1].id, 6)
        assertNull(
            calculator.applyShootingFilters(
                listOf(kit.id),
                listOf(MountedAuxiliaryFilter(kit.id, red.id, AuxiliaryFilterChoice.RegisteredLoss)),
            ),
        )
        assertEquals("18.5", calculator.state.value.filterStatus.totalStopsText)

        calculator.toggleNdOff()
        calculator.startFromAdjusted()
        scheduler.runCurrent()
        val card = sut.timers.uiState.value.active.single()
        assertEquals(2.5, card.identity.ndStops!!, 1e-9)
        assertEquals("Kit: Red 2.5 stops", card.identity.filterReferenceText)
        assertEquals(listOf("Red"), card.identity.filterSummary!!.map { it.itemName })
        assertTrue(calculator.isNdOffApplied)

        sut.onTimerEvent(ShootingIntent.Pause(card.id))
        scheduler.runCurrent()
        assertFalse(calculator.isNdOffApplied)
        assertEquals(TimerStatus.paused, sut.timers.uiState.value.active.single().status)
    }

    /** The bootstrap reads the inventory off the main thread; when it
     *  found nothing saved, the owner does not read the store again. */
    @Test
    fun anAbsentInventoryTheBootstrapReadIsNotReadAgain() {
        val inventoryStore = FakeInventoryStore()
        val sut = holder(inventoryStore = inventoryStore, initialInventory = null, initialInventoryIsStoreRead = true)
        scheduler.advanceUntilIdle()

        assertEquals("No second store read.", 0, inventoryStore.loads)
        assertTrue(sut.filterInventory.value.filterSets.isEmpty())
    }

    @Test
    fun clearingTheOwnerFlushesAPendingDebouncedSlotSessionWrite() {
        val slotStore = FakeSlotStore()
        val sut = holder(slotStore = slotStore)
        scheduler.advanceUntilIdle()

        // Change committed, then the owner is cleared inside the debounce
        // window (Activity finish) — the pending state must still land.
        sut.calculator.setShutterIndex(9)
        val store = ViewModelStore()
        store.put("holder", sut)
        store.clear()
        scheduler.advanceUntilIdle()

        assertEquals(9, slotStore.saved.last().calculator("camera1")?.shutterIndex)
    }
}
