// Copyright © 2026 Sangwook Han
// SPDX-License-Identifier: Apache-2.0

package com.sangwook.ptimer.app.ui.shooting

import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowLeft
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowRight
import androidx.compose.material3.Button
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import kotlinx.coroutines.launch
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.ui.draw.clip
import com.sangwook.ptimer.app.ui.CappedFontScale
import com.sangwook.ptimer.core.exposure.ExposureTimeNotation
import com.sangwook.ptimer.core.target.TargetShutterDisplayState
import com.sangwook.ptimer.core.target.TargetShutterStopDifferenceKind
import com.sangwook.ptimer.ui.component.ExposureTimeText
import com.sangwook.ptimer.ui.component.SnapWheel
import com.sangwook.ptimer.ui.theme.StatusSuccess
import com.sangwook.ptimer.ui.theme.StatusWarning
import androidx.compose.ui.res.stringResource
import com.sangwook.ptimer.R

// Target Shutter UI (main-screen row + Quick/Fine input sheet) extracted
// from ShootingScreen. Same package; ShootingScreen calls TargetShutterRow
// and TargetShutterSheet directly.

/** The target time, on the row and as the sheet's total. Zero is a value the wheels can hold. */
internal fun targetNotation(seconds: Double): ExposureTimeNotation = ExposureTimeNotation.entered(seconds)

@Composable
internal fun TargetShutterRow(
    display: TargetShutterDisplayState,
    onEdit: () -> Unit,
    onStartTarget: () -> Unit,
) {
    Card(
        modifier = Modifier.fillMaxWidth().clickable { onEdit() },
        colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surfaceVariant),
    ) {
        Row(
            // Matches the film/wheel/result cards' shared 8dp padding
            // (PTIMER-219) instead of its own one-off value.
            modifier = Modifier.fillMaxWidth().padding(if (LocalPhoneShooting.current) 4.dp else 8.dp),
            horizontalArrangement = Arrangement.SpaceBetween,
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Text(
                stringResource(R.string.target_shutter_label),
                style = mainLabelStyle(),
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
            when (display) {
                is TargetShutterDisplayState.Unavailable -> {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text(stringResource(R.string.common_off), style = if (LocalPhoneShooting.current) MaterialTheme.typography.titleMedium else MaterialTheme.typography.bodyLarge, color = MaterialTheme.colorScheme.onSurfaceVariant)
                        Icon(
                            Icons.AutoMirrored.Filled.KeyboardArrowRight,
                            contentDescription = null,
                            tint = MaterialTheme.colorScheme.onSurfaceVariant,
                        )
                    }
                }
                is TargetShutterDisplayState.Available -> {
                    // The label keeps its own width; the rest shares what is
                    // left, and the time gives way first by moving its seconds
                    // below the value.
                    val isPhone = LocalPhoneShooting.current
                    // From an hour on, the usual sizes and gaps do not fit beside
                    // the longest stop difference in the narrowest column.
                    val isLong = display.state.targetSeconds >= 3_600
                    val isTight = isPhone || isLong
                    val stopsStyle = when {
                        isPhone && isLong -> MaterialTheme.typography.labelSmall
                        isTight -> MaterialTheme.typography.labelMedium
                        else -> MaterialTheme.typography.bodyMedium
                    }
                    Row(
                        modifier = Modifier.weight(1f),
                        verticalAlignment = Alignment.CenterVertically,
                        // A tight row has no room to spare: its texts carry their
                        // own gaps, and the start button's touch target adds one.
                        horizontalArrangement = Arrangement.spacedBy(if (isTight) 0.dp else 8.dp, Alignment.End),
                    ) {
                        // Stop-difference first so the variable-width arrow + text
                        // floats on the LEFT; the target value stays pinned next to
                        // ▶ on the right and no longer slides as the stops change.
                        display.state.stopDifference?.let { diff ->
                            // Arrow shows which way to turn the ND wheel to reach
                            // the target: ↑ = add stops (longer), ↓ = remove stops.
                            // Coloured by direction like iOS — calm accent for
                            // "longer", amber for "shorter", green for a match —
                            // at a quiet weight so the cue informs without shouting.
                            val arrow = when (diff.kind) {
                                TargetShutterStopDifferenceKind.longerThanComparison -> "↑"
                                TargetShutterStopDifferenceKind.shorterThanComparison -> "↓"
                                TargetShutterStopDifferenceKind.match -> "="
                            }
                            val tint = when (diff.kind) {
                                TargetShutterStopDifferenceKind.longerThanComparison -> MaterialTheme.colorScheme.primary
                                TargetShutterStopDifferenceKind.shorterThanComparison -> StatusWarning
                                TargetShutterStopDifferenceKind.match -> StatusSuccess
                            }
                            Text(
                                arrow,
                                style = stopsStyle,
                                fontWeight = FontWeight.SemiBold,
                                color = tint,
                            )
                            Text(
                                // Localized unit around the core's signed
                                // magnitude; values constructed without the
                                // decomposition fall back to the canonical
                                // English text.
                                if (diff.signedMagnitudeText.isEmpty()) {
                                    diff.formattedText
                                } else {
                                    stringResource(
                                        if (diff.isPluralStops) R.string.target_stops_format else R.string.target_stop_format,
                                        diff.signedMagnitudeText,
                                    )
                                },
                                modifier = Modifier.padding(start = if (isTight) 2.dp else 0.dp),
                                style = stopsStyle,
                                color = tint,
                            )
                        }
                        val valueStyle = if (isPhone) {
                            val size = if (isLong) 16.sp else 20.sp
                            MaterialTheme.typography.titleMedium.copy(fontSize = size, lineHeight = 26.sp)
                        } else {
                            MaterialTheme.typography.bodyLarge
                        }
                        ExposureTimeText(
                            targetNotation(display.state.targetSeconds),
                            primaryStyle = valueStyle.copy(fontWeight = FontWeight.SemiBold),
                            secondsStyle = MaterialTheme.typography.labelMedium,
                            // Keeps the stop difference and the time apart.
                            modifier = Modifier.weight(1f, fill = false)
                                .padding(start = if (isTight) 6.dp else 0.dp),
                            horizontalAlignment = Alignment.End,
                        )
                        StartButton(
                            onClick = onStartTarget,
                            enabled = true,
                            contentDescription = stringResource(R.string.start_timer_target_cd),
                        )
                    }
                }
            }
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun TargetShutterSheet(
    initialSeconds: Double?,
    onConfirm: (Double?) -> Unit,
    onDismiss: () -> Unit,
) {
    // Default the toggle ON (a fresh slot seeds to 1 minute) so opening the
    // sheet lands on an active, editable target instead of a confusing "Off".
    val initial = (initialSeconds ?: 60.0).toLong()
    var useTarget by remember { mutableStateOf(true) }
    var hours by remember { mutableStateOf((initial / 3600).toInt().coerceIn(0, 12)) }
    var minutes by remember { mutableStateOf(((initial % 3600) / 60).toInt()) }
    var seconds by remember { mutableStateOf((initial % 60).toInt()) }
    val total = hours * 3600 + minutes * 60 + seconds

    val hourLabels = remember { (0..12).map { it.toString() } }
    val minuteLabels = remember { (0..59).map { it.toString() } }
    val secondLabels = remember { (0..59).map { it.toString() } }

    // Quick mode: a single wheel of photographer-friendly presets (iOS Quick
    // page). Fine mode keeps the h/m/s wheels. Both edit the same total; Quick
    // parks on the nearest preset to the current value.
    val quickLabels = remember { QuickPresets.map { presetLabel(it) } }
    val quickIndex = QuickPresets.indices.minByOrNull { kotlin.math.abs(QuickPresets[it] - total) } ?: 0
    fun applyPreset(sec: Int) {
        hours = sec / 3600; minutes = (sec % 3600) / 60; seconds = sec % 60
    }
    val pagerScope = rememberCoroutineScope()

    ModalBottomSheet(
        onDismissRequest = onDismiss,
        sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
    ) {
        // ModalBottomSheet hosts its own dialog window, which re-derives
        // LocalDensity from the system Configuration rather than inheriting
        // ShootingApp's font-scale cap (PTIMER-219) — reapply it here.
        CappedFontScale {
        Column(Modifier.fillMaxWidth().padding(16.dp)) {
            // The labeled row is the accessible switch element: toggleable
            // merges the label text and the Switch into one named on/off
            // control for TalkBack; the Switch itself becomes display-only
            // (onCheckedChange = null) so it is not announced as a second,
            // unnamed toggle (PTIMER-182).
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .toggleable(
                        value = useTarget,
                        role = Role.Switch,
                        onValueChange = { useTarget = it },
                    ),
                horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Text(
                    stringResource(R.string.target_use),
                    style = MaterialTheme.typography.titleMedium,
                    modifier = Modifier.weight(1f, fill = false),
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
                Switch(checked = useTarget, onCheckedChange = null)
            }

            Spacer(Modifier.height(12.dp))
            val totalStyle = MaterialTheme.typography.headlineMedium.copy(fontWeight = FontWeight.Bold)
            if (useTarget) {
                ExposureTimeText(
                    targetNotation(total.toDouble()),
                    primaryStyle = totalStyle,
                    secondsStyle = MaterialTheme.typography.titleMedium,
                    modifier = Modifier.fillMaxWidth(),
                    horizontalAlignment = Alignment.CenterHorizontally,
                )
            } else {
                Text(
                    stringResource(R.string.common_off),
                    style = totalStyle,
                    modifier = Modifier.fillMaxWidth(),
                    textAlign = TextAlign.Center,
                )
            }
            Spacer(Modifier.height(12.dp))

            if (useTarget) {
                // Quick and Fine are swipeable pages (iOS Quick/Fine pages) with a
                // fixed height so the sheet doesn't jump between them. The mode
                // label sits above; page dots below. Quick parks on the nearest
                // preset; both pages edit the same value.
                val modePager = rememberPagerState(
                    initialPage = if (QuickPresets.contains(initial.toInt())) 0 else 1,
                ) { 2 }
                Text(
                    stringResource(if (modePager.currentPage == 0) R.string.target_mode_quick else R.string.target_mode_fine),
                    style = MaterialTheme.typography.labelMedium,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    modifier = Modifier.fillMaxWidth(),
                    textAlign = TextAlign.Center,
                )
                Spacer(Modifier.height(8.dp))
                HorizontalPager(state = modePager, modifier = Modifier.fillMaxWidth().height(150.dp)) { page ->
                    Row(Modifier.fillMaxSize(), verticalAlignment = Alignment.CenterVertically) {
                        if (page == 0) {
                            Box(Modifier.weight(1f), contentAlignment = Alignment.Center) {
                                SnapWheel(
                                    quickLabels,
                                    quickIndex,
                                    { applyPreset(QuickPresets[it]) },
                                    modifier = Modifier.fillMaxWidth(),
                                    visibleCount = 3,
                                    itemHeight = 44.dp,
                                    accessibilityLabel = stringResource(R.string.target_shutter_label),
                                )
                            }
                            // Right-edge cue: Fine lives one swipe away (iOS teaser).
                            ModeTeaser(stringResource(R.string.target_mode_fine), chevronLeading = false) {
                                pagerScope.launch { modePager.animateScrollToPage(1) }
                            }
                        } else {
                            // Left-edge cue: Quick lives one swipe away.
                            ModeTeaser(stringResource(R.string.target_mode_quick), chevronLeading = true) {
                                pagerScope.launch { modePager.animateScrollToPage(0) }
                            }
                            Box(Modifier.weight(1f)) {
                                Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceEvenly) {
                                    HmsWheel(stringResource(R.string.target_wheel_hours), hourLabels, hours) { hours = it }
                                    HmsWheel(stringResource(R.string.target_wheel_minutes), minuteLabels, minutes) { minutes = it }
                                    HmsWheel(stringResource(R.string.target_wheel_seconds), secondLabels, seconds) { seconds = it }
                                }
                            }
                        }
                    }
                }
                Spacer(Modifier.height(8.dp))
                PagerDots(count = 2, current = modePager.currentPage)
                Spacer(Modifier.height(12.dp))
            }

            Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                OutlinedButton(onClick = onDismiss, modifier = Modifier.weight(1f)) { Text(stringResource(R.string.action_cancel)) }
                Button(
                    onClick = { onConfirm(if (useTarget && total > 0) total.toDouble() else null) },
                    modifier = Modifier.weight(1f),
                ) { Text(stringResource(R.string.action_confirm)) }
            }
            Spacer(Modifier.height(8.dp))
        }
        }
    }
}

/**
 * Edge cue inside the Quick/Fine pager that another page is one swipe away
 * (iOS TargetShutterModeTeaser): a thin-outlined tall box with a chevron toward
 * the other page and its label; tapping it animates to that page.
 */
@Composable
private fun ModeTeaser(label: String, chevronLeading: Boolean, onTap: () -> Unit) {
    val shape = RoundedCornerShape(10.dp)
    Column(
        modifier = Modifier
            .fillMaxHeight()
            .width(52.dp)
            .padding(vertical = 12.dp)
            .clip(shape)
            .border(1.dp, MaterialTheme.colorScheme.outline.copy(alpha = 0.4f), shape)
            .clickable { onTap() },
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.Center,
    ) {
        Icon(
            if (chevronLeading) Icons.AutoMirrored.Filled.KeyboardArrowLeft else Icons.AutoMirrored.Filled.KeyboardArrowRight,
            contentDescription = null,
            tint = MaterialTheme.colorScheme.onSurfaceVariant,
        )
        Text(
            label,
            style = MaterialTheme.typography.labelSmall,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            textAlign = TextAlign.Center,
        )
    }
}

@Composable
private fun androidx.compose.foundation.layout.RowScope.HmsWheel(
    label: String,
    labels: List<String>,
    value: Int,
    onChange: (Int) -> Unit,
) {
    Column(modifier = Modifier.weight(1f), horizontalAlignment = Alignment.CenterHorizontally) {
        Text(label, style = MaterialTheme.typography.labelMedium)
        SnapWheel(
            labels,
            value.coerceIn(labels.indices),
            onChange,
            visibleCount = 3,
            itemHeight = 40.dp,
            accessibilityLabel = label,
        )
    }
}

/** The Quick page's choices, in seconds. */
internal val QuickPresets = listOf(1, 2, 4, 8, 15, 30, 60, 120, 240, 480, 900, 1800, 3600, 7200, 14_400, 28_800)

/** Quick preset label in h/m/s: drops zero parts; "0s" when empty. */
internal fun presetLabel(total: Int): String {
    if (total <= 0) return "0s"
    val h = total / 3600
    val m = (total % 3600) / 60
    val s = total % 60
    return buildString {
        if (h > 0) append("${h}h ")
        if (m > 0) append("${m}m ")
        if (s > 0) append("${s}s")
    }.trim()
}
