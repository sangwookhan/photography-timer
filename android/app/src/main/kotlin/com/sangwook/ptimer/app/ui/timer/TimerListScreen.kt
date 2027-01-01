// Copyright © 2026 Sangwook Han
// SPDX-License-Identifier: Apache-2.0

package com.sangwook.ptimer.app.ui.timer

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.defaultMinSize
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.foundation.background
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.TextAutoSize
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.PlayArrow
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.FilledTonalButton
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.minimumInteractiveComponentSize
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.layout
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.graphics.vector.path
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import android.text.format.DateFormat
import androidx.annotation.StringRes
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LifecycleEventEffect
import com.sangwook.ptimer.R
import com.sangwook.ptimer.app.ui.CappedFontScale
import com.sangwook.ptimer.app.ui.dateAndClockTimeFormatter
import com.sangwook.ptimer.app.ui.localizedFilmName
import com.sangwook.ptimer.app.ui.localizedTimerTitle
import com.sangwook.ptimer.app.ui.shooting.localizedFilterReferenceText
import com.sangwook.ptimer.app.ui.timerSourceRes
import com.sangwook.ptimer.app.timer.TimerExposureLine
import com.sangwook.ptimer.app.timer.exposureLine
import com.sangwook.ptimer.app.timer.totalTime
import com.sangwook.ptimer.app.vm.ShootingIntent
import com.sangwook.ptimer.app.vm.ShootingUiState
import com.sangwook.ptimer.app.vm.TimerCardState
import com.sangwook.ptimer.core.exposure.ExposureTimeNotation
import com.sangwook.ptimer.core.exposure.FilterSummaryEntry
import com.sangwook.ptimer.core.exposure.NDNotationMode
import com.sangwook.ptimer.app.ui.shooting.filterNotationText
import com.sangwook.ptimer.app.ui.shooting.filterStopsText
import com.sangwook.ptimer.core.timer.TimerBasisPresenter
import com.sangwook.ptimer.core.timer.TimerStatus
import com.sangwook.ptimer.ui.component.ExposureTimeText
import com.sangwook.ptimer.ui.component.subduedSecondsColor
import kotlinx.coroutines.delay
import java.time.Instant
import java.util.UUID

/** Fixed bottom-strip height: tall enough to show one mini card without clipping. */
val MiniTimerBarHeight = 128.dp

/** Side padding of the expanded timer list's cards. */
private val TimerListSidePadding = 16.dp

/** The compact dock shows the top few timers across all statuses (iOS parity). */
private const val MiniDockLimit = 3

/** Height of a mini card and the overflow tile, in the strip and the rail. */
private val MiniCardHeight = 116.dp

/**
 * Bottom-strip content: a headerless, horizontally scrollable row of compact
 * portrait timer cards across ALL statuses — active first, then most-recent
 * history — newest first (left), capped with a "+N / View all" overflow tile.
 * Showing terminal timers too means a just-finished or very short timer stays
 * briefly visible instead of vanishing the instant it leaves the active set
 * (matches the iOS compact dock). Cards are display-only; tapping one (or the
 * overflow) opens the full list, where the controls live.
 */
@Composable
fun MiniTimerBar(
    state: ShootingUiState,
    onOpen: (UUID?) -> Unit,
    modifier: Modifier = Modifier,
    soundingAlarmId: UUID? = null,
    onStopAlarm: () -> Unit = {},
    readablePhoneText: Boolean = false,
) {
    // active/history already carry their final newest-first order (PTIMER-194);
    // consumed verbatim, no reversal here.
    val dock = state.active + state.history
    if (dock.isEmpty()) {
        Box(
            modifier = modifier
                .fillMaxWidth()
                .height(MiniTimerBarHeight)
                .clickable { onOpen(null) },
            contentAlignment = Alignment.Center,
        ) {
            Text(
                stringResource(R.string.no_timers),
                style = MaterialTheme.typography.bodyMedium,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
        }
        return
    }
    val shown = dock.take(MiniDockLimit)
    val overflow = dock.size - shown.size
    // Terminal mini cards show relative completion time; refresh it from a
    // UI-local clock so it advances while the dock stays visible.
    val now = rememberPresentationNow(fallback = state.now, enabled = state.history.isNotEmpty())
    // Auto-scroll to the newest (leftmost) when the lead timer changes.
    val rowState = rememberLazyListState()
    LaunchedEffect(dock.firstOrNull()?.id) { rowState.animateScrollToItem(0) }
    LazyRow(
        state = rowState,
        modifier = modifier
            .fillMaxWidth()
            .height(MiniTimerBarHeight),
        contentPadding = PaddingValues(horizontal = 16.dp, vertical = 6.dp),
        horizontalArrangement = Arrangement.spacedBy(10.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        items(shown, key = { it.id }) { card ->
            // While this timer's alarm is sounding, a tap stops it; otherwise a
            // tap expands the sheet and focuses this timer.
            val alarmSounding = card.id == soundingAlarmId
            MiniTimerCard(card, now, isAlarmSounding = alarmSounding, readablePhoneText = readablePhoneText) {
                if (alarmSounding) onStopAlarm() else onOpen(card.id)
            }
        }
        if (overflow > 0) {
            item { MiniOverflowTile(overflow) { onOpen(null) } }
        }
    }
}

/** Space between the side rail's cards. */
private val RailCardGap = 8.dp

/**
 * The compact summary as a trailing side rail (WORKSPACE-032..035): the same
 * cards and order as the bottom strip, at most three of them, followed by the
 * overflow entry for the rest. When the rail's height holds fewer complete
 * cards, fewer are shown and the overflow counts the remainder; cards are
 * never clipped or compressed, and the rail does not scroll.
 */
@Composable
fun MiniTimerRail(
    state: ShootingUiState,
    onOpen: (UUID?) -> Unit,
    modifier: Modifier = Modifier,
    soundingAlarmId: UUID? = null,
    onStopAlarm: () -> Unit = {},
) {
    val dock = state.active + state.history
    val now = rememberPresentationNow(fallback = state.now, enabled = state.history.isNotEmpty())
    BoxWithConstraints(modifier) {
        val slots = ((maxHeight + RailCardGap) / (MiniCardHeight + RailCardGap)).toInt().coerceAtLeast(0)
        val cardCount = if (dock.size <= minOf(MiniDockLimit, slots)) {
            dock.size
        } else {
            minOf(MiniDockLimit, slots - 1).coerceAtLeast(0)
        }
        val shown = dock.take(cardCount)
        val overflow = dock.size - shown.size
        Column(
            modifier = Modifier.fillMaxWidth(),
            verticalArrangement = Arrangement.spacedBy(RailCardGap),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            shown.forEach { card ->
                val alarmSounding = card.id == soundingAlarmId
                MiniTimerCard(card, now, isAlarmSounding = alarmSounding) {
                    if (alarmSounding) onStopAlarm() else onOpen(card.id)
                }
            }
            if (overflow > 0 && slots > shown.size) {
                MiniOverflowTile(overflow) { onOpen(null) }
            }
        }
    }
}

/**
 * Expanded-state content: full Active and History sections with the complete
 * card controls and a Close action. Shown only when the sheet is expanded.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun FullTimerList(
    state: ShootingUiState,
    onEvent: (ShootingIntent) -> Unit,
    onCollapse: () -> Unit,
    focusId: UUID?,
    ndNotationMode: NDNotationMode = NDNotationMode.DEFAULT,
    modifier: Modifier = Modifier,
    contentPadding: PaddingValues = PaddingValues(),
    soundingAlarmId: UUID? = null,
    onStopAlarm: () -> Unit = {},
) {
    // state.active already carries its final newest-first order (PTIMER-194);
    // consumed verbatim, no reversal here.
    val active = state.active
    val listState = rememberLazyListState()
    // History rows show relative completion/cancellation time; refresh it from
    // a UI-local clock so it advances while the list stays open.
    val now = rememberPresentationNow(fallback = state.now, enabled = state.history.isNotEmpty())
    // The system 12/24-hour setting, read again on return to the app: changing
    // it does not redraw the list by itself (L10N-013).
    val context = LocalContext.current
    var is24Hour by remember(context) { mutableStateOf(DateFormat.is24HourFormat(context)) }
    LifecycleEventEffect(Lifecycle.Event.ON_RESUME) { is24Hour = DateFormat.is24HourFormat(context) }
    // Pending Clone/Cancel/Remove confirmation; null when no dialog is shown.
    var confirm by remember { mutableStateOf<ConfirmRequest?>(null) }
    // Bring the focused card into view and highlight it: a mini-card tap focuses
    // an active timer; a tapped completion notification focuses a finished timer
    // in History. (Row at index 0 is the header; for the first active card, anchor
    // on the header so the close X stays visible.)
    LaunchedEffect(focusId, active.size, state.history.size) {
        if (focusId == null) return@LaunchedEffect
        val activePos = active.indexOfFirst { it.id == focusId }
        if (activePos >= 0) {
            listState.animateScrollToItem(if (activePos == 0) 0 else activePos + 1)
            return@LaunchedEffect
        }
        val historyPos = state.history.indexOfFirst { it.id == focusId }
        if (historyPos < 0) return@LaunchedEffect
        // header(1) + active cards + History header(1) + the card's position.
        listState.animateScrollToItem(1 + active.size + 1 + historyPos)
    }
    LazyColumn(
        state = listState,
        modifier = modifier
            .fillMaxWidth()
            .padding(horizontal = TimerListSidePadding),
        contentPadding = contentPadding,
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        // Header with a leading close (X) that closes the full list.
        // Material places the dismiss control top-left; the trailing side is for
        // actions (History's Clear) only.
        // The same top app bar as the app's other full-screen destinations, so
        // "Timers" reads as the screen title rather than a section label. It
        // spans the list's side padding like a screen-wide bar.
        item {
            TopAppBar(
                title = { Text(stringResource(R.string.timers_header)) },
                navigationIcon = {
                    IconButton(onClick = onCollapse) {
                        Icon(Icons.Filled.Close, contentDescription = stringResource(R.string.action_close))
                    }
                },
                windowInsets = WindowInsets(0, 0, 0, 0),
                colors = TopAppBarDefaults.topAppBarColors(containerColor = Color.Transparent),
                modifier = Modifier.layout { measurable, constraints ->
                    val bleed = TimerListSidePadding.roundToPx() * 2
                    val placeable = measurable.measure(
                        constraints.copy(
                            minWidth = constraints.maxWidth + bleed,
                            maxWidth = constraints.maxWidth + bleed,
                        ),
                    )
                    layout(constraints.maxWidth, placeable.height) { placeable.place(-bleed / 2, 0) }
                },
            )
        }
        if (state.active.isEmpty() && state.history.isEmpty()) {
            item { EmptyState() }
        }
        // Active timers as full cards, newest first to match the compact order.
        if (state.active.isNotEmpty()) {
            items(active, key = { it.id }) { card ->
                TimerCard(
                    card, now, is24Hour, ndNotationMode, onEvent, onConfirm = { confirm = it },
                    highlighted = card.id == focusId,
                    isAlarmSounding = card.id == soundingAlarmId,
                    onStopAlarm = onStopAlarm,
                )
            }
        }
        if (state.history.isNotEmpty()) {
            item {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    // weight(1f, fill = false) (PTIMER-219): keeps the Clear button
                    // from being squeezed at large font scale.
                    SectionHeader(
                        stringResource(R.string.history_header),
                        modifier = Modifier.weight(1f, fill = false),
                    )
                    Spacer(Modifier.width(8.dp))
                    // Clear removes completed records only; canceled history is
                    // preserved (iOS clearCompletedTimers, label kept "Clear").
                    // Routed through the confirmation dialog like the card actions.
                    TextButton(onClick = { confirm = clearCompletedConfirm() }) { Text(stringResource(R.string.action_clear)) }
                }
            }
            items(state.history, key = { it.id }) { card ->
                TimerCard(
                    card, now, is24Hour, ndNotationMode, onEvent, onConfirm = { confirm = it },
                    highlighted = card.id == focusId,
                    isAlarmSounding = card.id == soundingAlarmId,
                    onStopAlarm = onStopAlarm,
                )
            }
        }
    }

    confirm?.let { req ->
        // AlertDialog composes each slot inside its own dialog window, which
        // re-derives LocalDensity from the system Configuration rather than
        // inheriting ShootingApp's font-scale cap (PTIMER-219) — every slot
        // needs its own CappedFontScale wrap, not just the AlertDialog call site.
        AlertDialog(
            onDismissRequest = { confirm = null },
            title = { CappedFontScale { Text(stringResource(req.titleRes)) } },
            text = { CappedFontScale { Text(stringResource(req.messageRes)) } },
            confirmButton = {
                CappedFontScale {
                    TextButton(onClick = {
                        onEvent(req.intent)
                        confirm = null
                    }) {
                        Text(
                            stringResource(req.confirmRes),
                            color = if (req.destructive) MaterialTheme.colorScheme.error else Color.Unspecified,
                        )
                    }
                }
            },
            dismissButton = {
                CappedFontScale {
                    TextButton(onClick = { confirm = null }) { Text(stringResource(R.string.action_cancel)) }
                }
            },
        )
    }
}

@Composable
private fun SectionHeader(text: String, modifier: Modifier = Modifier) {
    Text(
        text = text,
        style = MaterialTheme.typography.titleSmall,
        color = MaterialTheme.colorScheme.onSurfaceVariant,
        modifier = modifier.padding(top = 8.dp),
    )
}

@Composable
private fun EmptyState() {
    Box(modifier = Modifier.fillMaxWidth().padding(top = 64.dp), contentAlignment = Alignment.Center) {
        Text(stringResource(R.string.no_timers), color = MaterialTheme.colorScheme.onSurfaceVariant)
    }
}

/**
 * Two-bar pause glyph for the mini timer's paused state. A tiny inline vector
 * so the one missing icon needs no material-icons-extended dependency; tinted
 * by the caller like any [Icons] vector.
 */
private val miniPauseIcon: ImageVector by lazy {
    ImageVector.Builder(
        name = "MiniPause",
        defaultWidth = 24.dp,
        defaultHeight = 24.dp,
        viewportWidth = 24f,
        viewportHeight = 24f,
    ).apply {
        path(fill = SolidColor(Color.Black)) {
            moveTo(6.5f, 5f); horizontalLineTo(9.5f); verticalLineTo(19f); horizontalLineTo(6.5f); close()
            moveTo(14.5f, 5f); horizontalLineTo(17.5f); verticalLineTo(19f); horizontalLineTo(14.5f); close()
        }
    }.build()
}

/**
 * Compact, display-only card for a timer in the bottom strip or side rail:
 * title + slot, the remaining countdown, and a paused hint. Tapping it expands
 * the sheet to [FullTimerList], where Pause/Resume/Cancel live.
 */
@Composable
private fun MiniTimerCard(
    card: TimerCardState,
    now: Instant,
    isAlarmSounding: Boolean = false,
    readablePhoneText: Boolean = false,
    onClick: () -> Unit,
) {
    val terminal = card.status == TimerStatus.completed || card.status == TimerStatus.canceled
    val active = card.status == TimerStatus.running || card.status == TimerStatus.paused
    val primaryText = when (card.status) {
        TimerStatus.completed -> stringResource(R.string.status_done)
        TimerStatus.canceled -> stringResource(R.string.status_canceled)
        else -> ExposureTimeNotation.compactTimeLeftText(card.remainingSeconds)
    }
    val primaryStyle = MaterialTheme.typography.titleMedium.copy(
        fontSize = if (readablePhoneText) 18.sp else MaterialTheme.typography.titleMedium.fontSize,
        fontWeight = FontWeight.Bold,
        fontFamily = if (terminal) FontFamily.Default else FontFamily.Monospace,
    )
    val measurer = rememberTextMeasurer()
    val density = LocalDensity.current
    // Widen only the phone strip's card, never the existing side rail. From one
    // hour it has room for `HH:MM:SS` in every state, so its width does not change
    // when `1d` becomes `23:59:59` or the timer ends.
    val cardWidth = if (readablePhoneText) {
        fun widthOf(text: String, style: TextStyle) =
            measurer.measure(text, style, maxLines = 1, softWrap = false).size.width
        val timeLength = maxOf(
            if (terminal) 0 else primaryText.length,
            ExposureTimeNotation.compactTimeLeftText(card.durationSeconds).length,
            if (card.durationSeconds >= 3_600) "HH:MM:SS".length else 0,
        )
        val measured = maxOf(
            widthOf("8".repeat(timeLength), primaryStyle.copy(fontFamily = FontFamily.Monospace)),
            widthOf(primaryText, primaryStyle),
        )
        maxOf(96.dp, with(density) { measured.toDp() } + 22.dp)
    } else 96.dp
    // Tall portrait card mirroring the iOS compact dock, top→bottom:
    // [status dot+label · compact total cue] / big remaining (or relative
    // terminal) value / film cue / layered progress + slot badge at the foot.
    Card(
        modifier = Modifier.width(cardWidth).height(MiniCardHeight).clickable { onClick() },
        shape = RoundedCornerShape(18.dp),
        // Alarm-sounding cue: tapping (handled by the caller) stops the alarm.
        colors = CardDefaults.cardColors(
            containerColor = if (isAlarmSounding) {
                MaterialTheme.colorScheme.errorContainer
            } else {
                MaterialTheme.colorScheme.surfaceVariant
            },
        ),
        border = if (isAlarmSounding) BorderStroke(2.dp, MaterialTheme.colorScheme.error) else null,
    ) {
        Column(
            // The 96 dp card holds `HH:MM:SS` only with the narrower sides.
            modifier = Modifier.fillMaxSize()
                .padding(horizontal = if (readablePhoneText) 10.dp else 8.dp, vertical = 9.dp),
            verticalArrangement = Arrangement.SpaceBetween,
        ) {
            // Top row: status dot + label (left), compact total/reference time
            // (right) — the iOS `secondaryTotalText`, a quiet identity cue that
            // does not compete with the big remaining value.
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                // State cue: a small meaningful icon (play = running, bars =
                // paused, check = done, close = canceled), tinted by state, so
                // the mini matches the iOS icon cue's intent. contentDescription
                // keeps it accessible (not color-only); kept compact so it does
                // not crowd the total cue.
                Icon(
                    imageVector = when (card.status) {
                        TimerStatus.running -> Icons.Filled.PlayArrow
                        TimerStatus.paused -> miniPauseIcon
                        TimerStatus.completed -> Icons.Filled.Check
                        TimerStatus.canceled -> Icons.Filled.Close
                    },
                    contentDescription = when (card.status) {
                        TimerStatus.running -> stringResource(R.string.status_running)
                        TimerStatus.paused -> stringResource(R.string.status_paused)
                        TimerStatus.completed -> stringResource(R.string.status_done)
                        TimerStatus.canceled -> stringResource(R.string.status_canceled)
                    },
                    tint = when (card.status) {
                        TimerStatus.running -> MaterialTheme.colorScheme.primary
                        TimerStatus.paused -> MaterialTheme.colorScheme.secondary
                        TimerStatus.canceled -> MaterialTheme.colorScheme.error
                        TimerStatus.completed -> MaterialTheme.colorScheme.onSurfaceVariant
                    },
                    modifier = Modifier.size(14.dp),
                )
                Spacer(Modifier.weight(1f))
                card.totalTime()?.let { total ->
                    Text(
                        total.shortText,
                        style = MaterialTheme.typography.labelSmall,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        maxLines = 1,
                    )
                }
            }
            // Centre, matching the iOS mini: active shows the big remaining
            // countdown with the film cue below; terminal shows the explicit
            // Done/Canceled state with the relative completion time below.
            Column(modifier = Modifier.fillMaxWidth()) {
                Text(
                    primaryText,
                    style = primaryStyle,
                    textAlign = TextAlign.Center,
                    maxLines = 1,
                    modifier = Modifier.fillMaxWidth(),
                )
                Text(
                    if (terminal) relativeTimeCompactLocalized(card.endDate, now)
                    else card.identity.filmName?.takeIf { it.isNotBlank() }?.let { localizedFilmName(it) }
                        ?: stringResource(R.string.no_film),
                    style = MaterialTheme.typography.labelSmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    textAlign = TextAlign.Center,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.fillMaxWidth(),
                )
            }
            // Foot: layered progress (active only) then the slot badge, matching
            // the iOS mini's lower zone.
            Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                if (active) {
                    MiniProgressStack(
                        durationSeconds = card.durationSeconds,
                        remainingSeconds = card.remainingSeconds,
                        status = card.status,
                    )
                }
                Row(modifier = Modifier.fillMaxWidth()) {
                    Spacer(Modifier.weight(1f))
                    Text(
                        card.identity.slotLabel,
                        style = MaterialTheme.typography.labelMedium,
                        fontWeight = FontWeight.SemiBold,
                        color = MaterialTheme.colorScheme.primary,
                    )
                }
            }
        }
    }
}

/**
 * iOS-parity layered progress for the mini timer: 1–3 thin repeating-fraction
 * bars chosen by duration — sub-minute → 1 (60s), sub-hour → 2 (60m + 60s),
 * longer → 3 (whole-duration + 60m + 60s) — most-significant on top, the
 * 60-second bar at the foot, so a running mini shows progress at multiple time
 * scales like the iOS compact dock rather than one flat bar. Fractions mirror
 * iOS `repeatingRemainingFraction` / `compactLayerCount`; display only.
 */
@Composable
private fun MiniProgressStack(durationSeconds: Double, remainingSeconds: Double, status: TimerStatus) {
    fun repeating(unit: Double): Float {
        if (remainingSeconds <= 0.0) return 0f
        val r = remainingSeconds % unit
        return (if (r == 0.0) 1.0 else r / unit).toFloat().coerceIn(0f, 1f)
    }
    // Per-layer palette ported from the iOS mini (warm 60-second → cooler
    // 60-minute → calm whole-duration), so the multi-scale progress reads the
    // same on both platforms. Paused shifts to the iOS amber/yellow/green set.
    val running = status == TimerStatus.running
    val secColor = if (running) Color(0xFFFF3B30) else Color(0xFFFF9500)
    val secFill = secColor.copy(alpha = if (running) 0.92f else 0.88f)
    val secTrack = secColor.copy(alpha = if (running) 0.18f else 0.16f)
    val minColor = if (running) Color(0xFFFF9500) else Color(0xFFFFCC00)
    val minFill = minColor.copy(alpha = if (running) 0.74f else 0.72f)
    val minTrack = minColor.copy(alpha = if (running) 0.12f else 0.11f)
    val origColor = if (running) Color(0xFF30B0C7) else Color(0xFF34C759)
    val origFill = origColor.copy(alpha = if (running) 0.46f else 0.48f)
    val origTrack = origColor.copy(alpha = 0.08f)
    // Most-significant layer on top, the 60-second layer at the foot (iOS order).
    val layers = buildList {
        if (durationSeconds >= 3600.0) {
            add(Triple((remainingSeconds / 86_400.0).toFloat().coerceIn(0f, 1f), origFill, origTrack))
        }
        if (durationSeconds >= 60.0) add(Triple(repeating(3600.0), minFill, minTrack))
        add(Triple(repeating(60.0), secFill, secTrack))
    }
    Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
        layers.forEach { (fraction, fill, track) ->
            CompactBar(fraction = fraction, fill = fill, track = track)
        }
    }
}

/** A single thin (1.5dp) capsule progress hairline — matches the calm iOS
 *  CompactProgressBar look (custom-drawn so it can be thinner than a Material
 *  LinearProgressIndicator). */
@Composable
private fun CompactBar(fraction: Float, fill: Color, track: Color) {
    Box(
        modifier = Modifier
            .fillMaxWidth()
            .height(1.5.dp)
            .clip(CircleShape)
            .background(track),
    ) {
        Box(
            modifier = Modifier
                .fillMaxWidth(fraction.coerceIn(0f, 1f))
                .fillMaxHeight()
                .clip(CircleShape)
                .background(fill),
        )
    }
}

/** Trailing "+N / View all" tile shown when the dock holds more than it lists. */
@Composable
private fun MiniOverflowTile(count: Int, onClick: () -> Unit) {
    Card(
        modifier = Modifier.width(86.dp).height(MiniCardHeight).clickable { onClick() },
        shape = RoundedCornerShape(18.dp),
        colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surfaceVariant),
    ) {
        Column(
            modifier = Modifier.fillMaxSize().padding(12.dp),
            verticalArrangement = Arrangement.Center,
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            Text("+$count", style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.Bold)
            Text(
                stringResource(R.string.view_all),
                style = MaterialTheme.typography.labelSmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
        }
    }
}

/** The card's second line. A long name gives way first, so the line stays single. */
@Composable
private fun ExposureLine(line: TimerExposureLine) {
    val style = MaterialTheme.typography.bodySmall.copy(fontSize = 13.sp)
    Row(horizontalArrangement = Arrangement.spacedBy(4.dp)) {
        Text(
            timerSourceRes(line.source)?.let { stringResource(it) } ?: line.source,
            style = style,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier.weight(1f, fill = false).alignByBaseline(),
        )
        ExposureTimeText(
            line.notation,
            primaryStyle = style,
            // No line height of its own, so the line is as tall as the name.
            secondsStyle = MaterialTheme.typography.labelSmall.copy(lineHeight = TextUnit.Unspecified),
            modifier = Modifier.alignByBaseline(),
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            secondsColor = subduedSecondsColor,
        )
    }
}

@Composable
private fun TimerCard(
    card: TimerCardState,
    now: Instant,
    is24Hour: Boolean,
    ndNotationMode: NDNotationMode,
    onEvent: (ShootingIntent) -> Unit,
    onConfirm: (ConfirmRequest) -> Unit,
    highlighted: Boolean = false,
    isAlarmSounding: Boolean = false,
    onStopAlarm: () -> Unit = {},
) {
    // Locale-aware (PTIMER-218): was a fixed "yyyy-MM-dd HH:mm:ss" pattern,
    // which ignores the user's locale conventions entirely. Recomputed on
    // locale/configuration change via LocalConfiguration.
    val locale = LocalConfiguration.current.locales[0]
    val resources = LocalContext.current.resources
    val endFormatter = remember(locale, is24Hour) { dateAndClockTimeFormatter(locale, is24Hour) }
    Card(
        // While this timer's alarm is sounding the whole card is a stop control;
        // when it is not, the row keeps its existing (display-only) behaviour.
        modifier = if (isAlarmSounding) Modifier.clickable { onStopAlarm() } else Modifier,
        colors = CardDefaults.cardColors(
            containerColor = if (isAlarmSounding) {
                MaterialTheme.colorScheme.errorContainer
            } else {
                MaterialTheme.colorScheme.surfaceVariant
            },
        ),
        border = when {
            isAlarmSounding -> BorderStroke(2.dp, MaterialTheme.colorScheme.error)
            highlighted -> BorderStroke(2.dp, MaterialTheme.colorScheme.primary)
            else -> null
        },
    ) {
        Column(modifier = Modifier.fillMaxWidth().padding(16.dp)) {
            if (isAlarmSounding) {
                Text(
                    stringResource(R.string.alarm_sounding),
                    style = MaterialTheme.typography.labelMedium,
                    color = MaterialTheme.colorScheme.error,
                )
            }
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.CenterVertically,
            ) {
                // weight(1f, fill = false) + maxLines/ellipsis (PTIMER-219): without
                // it, a long title at large font scale claims unbounded width and
                // squeezes StatusBadge into a near-zero, character-wrapped column.
                Text(
                    localizedTimerTitle(card.identity.title),
                    style = MaterialTheme.typography.titleMedium,
                    fontWeight = FontWeight.Bold,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.weight(1f, fill = false),
                )
                Spacer(Modifier.width(8.dp))
                StatusBadge(card.status)
            }
            val exposureLine = card.exposureLine()
            if (exposureLine != null) {
                ExposureLine(exposureLine)
            } else if (card.identity.subtitle.isNotEmpty()) {
                // A record with no known source or duration keeps its stored text.
                Text(
                    card.identity.subtitle,
                    style = MaterialTheme.typography.bodySmall.copy(fontSize = 13.sp),
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }

            Spacer(Modifier.size(8.dp))

            // Primary line: remaining-time countdown for active timers (with a
            // `left` qualifier so it reads as remaining time, not the final
            // exposure value on the second line), terminal label for history.
            // Right-aligned to match the iOS timer card (PTIMER-187).
            // Canceled shows just "Canceled" as the primary state value; the
            // remaining-at-cancel moves to the meta line so a stopped timer is
            // not presented as one dominant "Canceled · N left" string
            // (PTIMER-198). headlineSmall (was headlineMedium) keeps long
            // values like "16:09:49.829 left" readable without dominating.
            when (card.status) {
                TimerStatus.running, TimerStatus.paused ->
                    // The countdown number is the star; "left" is a quieter,
                    // smaller qualifier so the two don't compete (PTIMER-198).
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.End,
                        verticalAlignment = Alignment.Bottom,
                    ) {
                        // Shrinks before it would cut the clock or squeeze
                        // "left" into a column (PTIMER-290).
                        val countdownStyle = MaterialTheme.typography.headlineSmall
                        Text(
                            ExposureTimeNotation.timeLeftText(card.remainingSeconds),
                            style = countdownStyle,
                            fontFamily = FontFamily.Monospace,
                            fontWeight = FontWeight.Bold,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                            autoSize = TextAutoSize.StepBased(
                                minFontSize = countdownStyle.fontSize * 0.5f,
                                maxFontSize = countdownStyle.fontSize,
                            ),
                            modifier = Modifier.weight(1f, fill = false),
                        )
                        Spacer(Modifier.width(4.dp))
                        Text(
                            stringResource(R.string.timer_remaining_qualifier),
                            style = MaterialTheme.typography.bodyMedium,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                            modifier = Modifier.padding(bottom = 2.dp),
                            maxLines = 1,
                        )
                    }
                TimerStatus.completed, TimerStatus.canceled ->
                    // Terminal state is clear but calmer — not the heavy mono
                    // headline used for a live countdown (PTIMER-198).
                    Text(
                        if (card.status == TimerStatus.completed) stringResource(R.string.status_done) else stringResource(R.string.status_canceled),
                        modifier = Modifier.fillMaxWidth(),
                        textAlign = TextAlign.End,
                        style = MaterialTheme.typography.titleMedium,
                        fontWeight = FontWeight.SemiBold,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        maxLines = 1,
                    )
            }

            val secondary = when (card.status) {
                TimerStatus.running ->
                    stringResource(R.string.timer_ends, endFormatter.format(card.endDate))
                TimerStatus.paused -> stringResource(R.string.status_paused)
                TimerStatus.completed ->
                    stringResource(
                        R.string.timer_completed,
                        endFormatter.format(card.endDate),
                        relativeTimeLongLocalized(card.endDate, now),
                    )
                TimerStatus.canceled -> {
                    val time = endFormatter.format(card.endDate)
                    val rel = relativeTimeLongLocalized(card.endDate, now)
                    val leftSeconds = card.remainingAtCancelSeconds?.takeIf { it > 0.0 }
                    if (leftSeconds != null) {
                        stringResource(
                            R.string.timer_canceled_left,
                            time, rel, ExposureTimeNotation.compactTimeLeftText(leftSeconds),
                        )
                    } else {
                        stringResource(R.string.timer_canceled, time, rel)
                    }
                }
            }
            Text(
                secondary,
                style = MaterialTheme.typography.bodySmall.copy(fontSize = 13.sp),
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
            // Whether this timer captured at least one Filter Set row. It
            // decides both the basis line's number form and whether the
            // reference line below exists at all (FILTER-PERSIST-003).
            val capturedSummary = card.identity.filterSummary
            val showsReference = capturedSummary
                ?.any { it.sourceKind == FilterSummaryEntry.SourceKind.filterSet } == true
            // Basis line rendered from structured ND/base inputs in the current
            // notation mode (PTIMER-187); falls back to any precomposed baseLine
            // from a pre-update timer that has no structured fields.
            val basisText = TimerBasisPresenter.basisText(
                ndStops = card.identity.ndStops,
                baseShutterSeconds = card.identity.baseShutterSeconds,
                adjustedShutterSeconds = card.identity.adjustedShutterSeconds,
                includesAdjusted = card.identity.basisIncludesAdjusted,
                mode = ndNotationMode,
                baseNdFormat = stringResource(R.string.timer_basis_base_nd),
                baseNdAdjustedFormat = stringResource(R.string.timer_basis_base_nd_adj),
                // FILTER-PERSIST-003: a mixed Filter Stack's primary value is
                // the captured canonical total, which is a plain decimal in
                // stops — neither the global OD/ND notation nor the ladder's
                // reserved third-stop fractions describe it. A 29.6-stop
                // stack reads `29.6 스톱`, not `29 2/3 스톱` and not `OD 8.9`.
                // A Standard-only timer keeps following the global notation.
                // FILTER-A11Y-003: either way the unit is a word, so the
                // core default would leave an English `stops` in a Korean
                // line.
                formatNotation = { stops, notation ->
                    if (showsReference) {
                        filterStopsText(stops, resources)
                    } else {
                        filterNotationText(stops, notation, resources)
                    }
                },
            ) ?: card.identity.baseLine.takeIf { it.isNotEmpty() }
            if (basisText != null) {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceBetween,
                ) {
                    // weight(1f, fill = false) + maxLines/ellipsis (PTIMER-219):
                    // prevents the order/slot Row from being squeezed at large
                    // font scale (see the title/StatusBadge row above).
                    Text(
                        basisText,
                        style = MaterialTheme.typography.bodySmall.copy(fontSize = 13.sp),
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                        modifier = Modifier.weight(1f, fill = false),
                    )
                    Spacer(Modifier.width(8.dp))
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(8.dp),
                    ) {
                        // Bare creation-order number beside the slot badge (iOS
                        // RunningTimerItem.order) so repeated timers are distinct.
                        Text(
                            "${card.order}",
                            style = MaterialTheme.typography.labelMedium,
                            fontFamily = FontFamily.Monospace,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                        )
                        if (card.identity.slotLabel.isNotEmpty()) {
                            Text(card.identity.slotLabel, style = MaterialTheme.typography.labelMedium)
                        }
                    }
                }
            }
            // Filter Set reference (FILTER-PERSIST-003): a descriptive second
            // line composed from the summary captured at start, so renaming,
            // editing, or deleting the inventory afterwards never rewrites it.
            // The basis line above keeps the canonical total. A Standard-only
            // timer has no Filter Set entry and shows no extra line.
            val filterReference = when {
                !showsReference -> null
                // What the timer captured at start, in the language then
                // in use. Renames, edits, deletions and a later app-language
                // change all leave it alone.
                card.identity.filterReferenceText != null -> card.identity.filterReferenceText
                // Legacy or damaged payload with no captured string.
                else -> localizedFilterReferenceText(capturedSummary!!)
            }
            if (filterReference != null) {
                Text(
                    filterReference,
                    style = MaterialTheme.typography.bodySmall.copy(fontSize = 13.sp),
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    // FILTER-PERSIST-003 asks the list to present the
                    // reference string, and a realistic one — two Filter Set
                    // items plus a Standard segment — does not fit a single
                    // line on a phone. One line truncated it to a fragment
                    // that no longer said which filters the timer used. Wrap
                    // to a second line, as iOS does; the ellipsis stays for
                    // anything longer still, and the node keeps the complete
                    // string for accessibility either way.
                    maxLines = FilterReferenceMaxLines,
                    overflow = TextOverflow.Ellipsis,
                )
            }

            Spacer(Modifier.size(12.dp))
            CardActions(card, onEvent, onConfirm)
        }
    }
}

/** Lines the timer card's Filter Set reference may occupy. */
private const val FilterReferenceMaxLines = 2

@Composable
private fun StatusBadge(status: TimerStatus) {
    val label = when (status) {
        TimerStatus.running -> stringResource(R.string.status_running)
        TimerStatus.paused -> stringResource(R.string.status_paused)
        TimerStatus.completed -> stringResource(R.string.status_done)
        TimerStatus.canceled -> stringResource(R.string.status_canceled)
    }
    // Active states use the accent color so the live status reads first;
    // terminal states stay muted so stacked history cards don't shout.
    val color = when (status) {
        TimerStatus.running, TimerStatus.paused -> MaterialTheme.colorScheme.primary
        TimerStatus.completed, TimerStatus.canceled -> MaterialTheme.colorScheme.onSurfaceVariant
    }
    Text(
        label,
        style = MaterialTheme.typography.labelMedium,
        fontWeight = FontWeight.Medium,
        color = color,
        maxLines = 1,
        overflow = TextOverflow.Ellipsis,
    )
}

/**
 * A pending confirmation for a timer action. Clone, Cancel, and Remove never
 * execute straight from the card — each opens an [AlertDialog] first. Clone is
 * non-destructive (it keeps the source timer); Cancel and Remove are
 * destructive and shown with destructive styling.
 */
private data class ConfirmRequest(
    val intent: ShootingIntent,
    @StringRes val titleRes: Int,
    @StringRes val messageRes: Int,
    @StringRes val confirmRes: Int,
    val destructive: Boolean,
)

// The user-facing "clone" action reads as Repeat Shot / 다시 촬영; the internal
// ShootingIntent.Clone name is unchanged.
private fun cloneConfirm(id: UUID) = ConfirmRequest(
    intent = ShootingIntent.Clone(id),
    titleRes = R.string.repeat_shot_title,
    messageRes = R.string.repeat_shot_message,
    confirmRes = R.string.action_repeat_shot,
    destructive = false,
)

private fun cancelConfirm(id: UUID) = ConfirmRequest(
    intent = ShootingIntent.Cancel(id),
    titleRes = R.string.cancel_timer_title,
    messageRes = R.string.cancel_timer_message,
    confirmRes = R.string.cancel_timer_confirm,
    destructive = true,
)

private fun removeConfirm(id: UUID) = ConfirmRequest(
    intent = ShootingIntent.Remove(id),
    titleRes = R.string.remove_timer_title,
    messageRes = R.string.remove_timer_message,
    confirmRes = R.string.action_remove,
    destructive = true,
)

private fun clearCompletedConfirm() = ConfirmRequest(
    intent = ShootingIntent.ClearCompleted,
    titleRes = R.string.clear_completed_title,
    messageRes = R.string.clear_completed_message,
    confirmRes = R.string.action_clear,
    destructive = true,
)

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun CardActions(
    card: TimerCardState,
    onEvent: (ShootingIntent) -> Unit,
    onConfirm: (ConfirmRequest) -> Unit,
) {
    // FlowRow so the paused set (Resume, Clone, Cancel, Remove) wraps instead of
    // clipping on a narrow card. Pause/Resume run immediately; Clone, Cancel and
    // Remove are routed through a confirmation dialog.
    FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        when (card.status) {
            TimerStatus.running -> {
                CompactFilledAction(stringResource(R.string.action_pause)) { onEvent(ShootingIntent.Pause(card.id)) }
                CompactOutlinedAction(stringResource(R.string.action_repeat_shot)) { onConfirm(cloneConfirm(card.id)) }
                CompactOutlinedAction(stringResource(R.string.action_cancel)) { onConfirm(cancelConfirm(card.id)) }
            }
            TimerStatus.paused -> {
                CompactFilledAction(stringResource(R.string.action_resume)) { onEvent(ShootingIntent.Resume(card.id)) }
                CompactOutlinedAction(stringResource(R.string.action_repeat_shot)) { onConfirm(cloneConfirm(card.id)) }
                CompactOutlinedAction(stringResource(R.string.action_cancel)) { onConfirm(cancelConfirm(card.id)) }
                CompactOutlinedAction(stringResource(R.string.action_remove)) { onConfirm(removeConfirm(card.id)) }
            }
            TimerStatus.completed, TimerStatus.canceled -> {
                CompactFilledAction(stringResource(R.string.action_repeat_shot)) { onConfirm(cloneConfirm(card.id)) }
                CompactOutlinedAction(stringResource(R.string.action_remove)) { onConfirm(removeConfirm(card.id)) }
            }
        }
    }
}

// Compact action buttons keep the timer-card action row dense (closer to the
// iOS small-control weight): reduced height + horizontal padding, no oversized
// pill, while staying readable with a reasonable tap target. Action policy is
// unchanged — these are styling-only wrappers. minimumInteractiveComponentSize()
// (PTIMER-218) pads the actual touch/semantics bounds out to 48dp without
// stretching the visible 34dp pill, same technique as ShootingScreen's
// StartButton.
private val CompactActionPadding = PaddingValues(horizontal = 14.dp, vertical = 6.dp)
private val CompactActionMinHeight = 34.dp

@Composable
internal fun CompactFilledAction(text: String, onClick: () -> Unit) {
    FilledTonalButton(
        onClick = onClick,
        contentPadding = CompactActionPadding,
        modifier = Modifier
            .minimumInteractiveComponentSize()
            .defaultMinSize(minWidth = 0.dp, minHeight = CompactActionMinHeight),
    ) { Text(text, style = MaterialTheme.typography.labelLarge) }
}

@Composable
internal fun CompactOutlinedAction(text: String, onClick: () -> Unit) {
    OutlinedButton(
        onClick = onClick,
        contentPadding = CompactActionPadding,
        modifier = Modifier
            .minimumInteractiveComponentSize()
            .defaultMinSize(minWidth = 0.dp, minHeight = CompactActionMinHeight),
    ) { Text(text, style = MaterialTheme.typography.labelLarge) }
}

/**
 * A presentation clock that advances about once per second while this
 * composable is in composition, so visible History relative-time labels
 * ("just now" -> "1 min ago" -> "1 hr ago" ...) refresh even when no timer
 * is running and the coordinator has stopped ticking [state.now].
 *
 * Seeded from [fallback] (the coordinator's last published now) so it never
 * reads behind the model. Presentation-only: it does not call
 * [ShootingViewModel.tick], keep the coordinator running, or persist — and
 * it stops as soon as the hosting UI leaves composition. Ticking is gated on
 * [enabled] so an active-only workspace (already driven by the coordinator)
 * does not recompose every second for nothing.
 */
@Composable
private fun rememberPresentationNow(fallback: Instant, enabled: Boolean): Instant {
    var tick by remember { mutableStateOf(fallback) }
    LaunchedEffect(enabled) {
        if (!enabled) return@LaunchedEffect
        while (true) {
            tick = Instant.now()
            delay(1000)
        }
    }
    return maxOf(tick, fallback)
}

internal fun relativeTime(instant: Instant, now: Instant): String {
    val seconds = java.time.Duration.between(instant, now).seconds
    return when {
        seconds < 5 -> "just now"
        seconds < 60 -> "${seconds}s ago"
        seconds < 3600 -> "${seconds / 60}m ago"
        seconds < 86400 -> "${seconds / 3600}h ago"
        else -> "${seconds / 86400}d ago"
    }
}

/**
 * Long relative time for the full history line, matching the iOS regular
 * wording (just now / N min ago / N hr ago / N day(s) ago) so the
 * Completed/Canceled copy does not diverge across platforms.
 */
internal fun relativeTimeLong(instant: Instant, now: Instant): String {
    val seconds = java.time.Duration.between(instant, now).seconds
    return when {
        seconds < 60 -> "just now"
        seconds < 3600 -> "${seconds / 60} min ago"
        seconds < 86400 -> "${seconds / 3600} hr ago"
        else -> {
            val days = seconds / 86400
            "$days ${if (days == 1L) "day" else "days"} ago"
        }
    }
}

// Localized presentation wrappers used by the UI (PTIMER-183). The pure-JVM
// [relativeTime]/[relativeTimeLong] above stay English and back the unit tests;
// these Composable variants resolve the same thresholds through string
// resources so the visible copy localizes.
@Composable
private fun relativeTimeCompactLocalized(instant: Instant, now: Instant): String {
    val seconds = java.time.Duration.between(instant, now).seconds
    return when {
        seconds < 5 -> stringResource(R.string.rel_just_now)
        seconds < 60 -> stringResource(R.string.rel_seconds_ago, seconds.toInt())
        seconds < 3600 -> stringResource(R.string.rel_minutes_ago, (seconds / 60).toInt())
        seconds < 86400 -> stringResource(R.string.rel_hours_ago, (seconds / 3600).toInt())
        else -> stringResource(R.string.rel_days_ago, (seconds / 86400).toInt())
    }
}

@Composable
private fun relativeTimeLongLocalized(instant: Instant, now: Instant): String {
    val seconds = java.time.Duration.between(instant, now).seconds
    return when {
        seconds < 60 -> stringResource(R.string.rel_just_now)
        seconds < 3600 -> stringResource(R.string.rel_min_ago, (seconds / 60).toInt())
        seconds < 86400 -> stringResource(R.string.rel_hr_ago, (seconds / 3600).toInt())
        else -> {
            val days = (seconds / 86400).toInt()
            pluralStringResource(R.plurals.rel_days_ago_long, days, days)
        }
    }
}
