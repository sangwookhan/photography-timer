// Copyright © 2026 Sangwook Han
// SPDX-License-Identifier: Apache-2.0

package com.sangwook.ptimer.app.ui.details

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.clickable
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import com.sangwook.ptimer.ui.component.ExposureTimeSentence
import com.sangwook.ptimer.ui.component.ExposureTimeText
import com.sangwook.ptimer.ui.component.GraphLegend
import com.sangwook.ptimer.ui.component.subduedSecondsColor
import androidx.compose.ui.res.stringResource
import com.sangwook.ptimer.R
import com.sangwook.ptimer.app.ui.localizedCoreText
import com.sangwook.ptimer.app.ui.localizedDetailsSubtitle
import com.sangwook.ptimer.ui.component.ReciprocityGraphView
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilterChip
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Close
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.material3.TopAppBar
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.sangwook.ptimer.core.exposure.ExposureTimeNotation
import com.sangwook.ptimer.core.reciprocity.ReciprocityDetailsDisplayState
import com.sangwook.ptimer.core.reciprocity.ReciprocityReferenceRow
import com.sangwook.ptimer.core.reciprocity.ReciprocityStatusTone
import com.sangwook.ptimer.ui.theme.StatusSuccess
import com.sangwook.ptimer.ui.theme.StatusWarning

/**
 * Reciprocity details, structured like the iOS Film Details sheet: subtitle,
 * the current result (Adjusted | Corrected + Status), the reciprocity model
 * (Source + Calculation), and the formula equation. The formula-curve graph is
 * added separately.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ReciprocityDetailsScreen(
    state: ReciprocityDetailsDisplayState,
    onBack: () -> Unit,
    onSelectModel: (String) -> Unit,
    modifier: Modifier = Modifier,
) {
    Scaffold(
        modifier = modifier,
        topBar = {
            TopAppBar(
                title = { Text(localizedCoreText(state.title)) },
                navigationIcon = {
                    IconButton(onClick = onBack) {
                        Icon(Icons.Filled.Close, contentDescription = stringResource(R.string.action_close))
                    }
                },
            )
        },
    ) { padding ->
        Column(
            modifier = Modifier
                .fillMaxSize()
                .padding(padding)
                .padding(horizontal = 16.dp)
                .verticalScroll(rememberScrollState()),
            verticalArrangement = Arrangement.spacedBy(16.dp),
        ) {
            Spacer(Modifier.height(2.dp))
            Text(localizedDetailsSubtitle(state.subtitle), style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.Bold)
            Text(
                stringResource(
                    R.string.recip_details_film_identity,
                    stringResource(if (state.filmColor == com.sangwook.ptimer.core.reciprocity.FilmColor.color) R.string.film_color else R.string.film_black_and_white),
                    stringResource(if (state.filmPolarity == com.sangwook.ptimer.core.reciprocity.FilmPolarity.positive) R.string.film_positive else R.string.film_negative),
                    state.filmISO,
                ),
                style = MaterialTheme.typography.bodyMedium,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )

            // Current result: Adjusted | Corrected side by side, then Status.
            Card(colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surfaceVariant)) {
                Column(Modifier.fillMaxWidth().padding(16.dp)) {
                    // The labels share one row and the values the next, so the two
                    // values start at one height even when only one label or value
                    // takes two lines.
                    Row(horizontalArrangement = Arrangement.spacedBy(16.dp), verticalAlignment = Alignment.Bottom) {
                        ResultLabel(stringResource(R.string.shooting_adjusted_shutter), Modifier.weight(1f))
                        ResultLabel(stringResource(R.string.shooting_corrected_exposure), Modifier.weight(1f))
                    }
                    Row(horizontalArrangement = Arrangement.spacedBy(16.dp), verticalAlignment = Alignment.Top) {
                        ResultValue(state.adjustedNotation, Modifier.weight(1f))
                        ResultValue(state.correctedNotation, Modifier.weight(1f))
                    }
                    Spacer(Modifier.height(12.dp))
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        Text(stringResource(R.string.recip_status), style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
                        Text(
                            localizedCoreText(state.statusText),
                            style = MaterialTheme.typography.titleSmall,
                            fontWeight = FontWeight.Bold,
                            color = toneColor(state.statusTone),
                        )
                    }
                    // Explanatory sentence under the status (iOS parity); only for
                    // beyond-range / limited / warned results.
                    state.statusDetailText?.let { detail ->
                        Spacer(Modifier.height(6.dp))
                        Text(
                            localizedCoreText(detail),
                            style = MaterialTheme.typography.bodyMedium,
                            color = if (state.statusTone == ReciprocityStatusTone.warning) {
                                StatusWarning
                            } else {
                                MaterialTheme.colorScheme.onSurfaceVariant
                            },
                        )
                    }
                }
            }

            // Reciprocity model: optional model toggle + Source + Calculation.
            Column(Modifier.fillMaxWidth()) {
                Text(stringResource(R.string.recip_model), style = MaterialTheme.typography.titleSmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                if (state.modelOptions.size > 1) {
                    Spacer(Modifier.height(8.dp))
                    // Equal width per option (PTIMER-219): without weight(),
                    // the first chip's wrap-content width claims whatever it
                    // needs and squeezes a longer-labeled sibling into a
                    // narrow, character-wrapped column at large font scale.
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.spacedBy(8.dp),
                    ) {
                        state.modelOptions.forEach { option ->
                            FilterChip(
                                selected = option.id == state.selectedModelId,
                                onClick = { onSelectModel(option.id) },
                                label = { com.sangwook.ptimer.app.ui.shooting.ModelChipLabel(option.label) },
                                modifier = Modifier.weight(1f),
                            )
                        }
                    }
                }
                Spacer(Modifier.height(8.dp))
                ModelRow(stringResource(R.string.recip_source), localizedCoreText(state.sourceText))
                Spacer(Modifier.height(6.dp))
                ModelRow(stringResource(R.string.recip_calculation), localizedCoreText(state.calculationText))
            }

            // Custom-profile provenance (notes / reference URL), shown only when
            // the photographer supplied them — iOS parity with the editor Details.
            if (state.notesText != null || state.referenceUrlText != null) {
                HorizontalDivider()
                Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    Text(stringResource(R.string.recip_details), style = MaterialTheme.typography.titleSmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    state.notesText?.let { notes ->
                        Column {
                            Text(stringResource(R.string.recip_notes), style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
                            Text(notes, style = MaterialTheme.typography.bodyMedium)
                        }
                    }
                    state.referenceUrlText?.let { url ->
                        Column {
                            Text(stringResource(R.string.recip_reference_url), style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
                            Text(url, style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.primary)
                        }
                    }
                }
            }

            state.equationText?.let { equation ->
                HorizontalDivider()
                Column(Modifier.fillMaxWidth()) {
                    Text(stringResource(R.string.recip_equation), style = MaterialTheme.typography.titleSmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    Spacer(Modifier.height(6.dp))
                    Text(equation, style = MaterialTheme.typography.titleMedium, fontFamily = FontFamily.Monospace)
                }
            }

            state.graph?.let { graph ->
                HorizontalDivider()
                Column(Modifier.fillMaxWidth()) {
                    Text(stringResource(R.string.recip_graph), style = MaterialTheme.typography.titleSmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    Spacer(Modifier.height(8.dp))
                    ReciprocityGraphView(graph, Modifier.fillMaxWidth().height(240.dp))
                    Spacer(Modifier.height(8.dp))
                    GraphLegend(graph)
                }
            }

            // Source reference table (metered exposure → published correction,
            // with the color filter / development note on an indented sub-line)
            // and the guidance-boundary rows — matching iOS Film Details. Sit
            // below the graph, above the legend.
            if (state.referenceRows.isNotEmpty()) {
                HorizontalDivider()
                ReferenceTable(stringResource(R.string.recip_reference), state.referenceRows, warningTone = false)
            }
            if (state.sourceReferenceRows.isNotEmpty()) {
                HorizontalDivider()
                ReferenceTable(stringResource(R.string.graph_legend_source_reference), state.sourceReferenceRows, warningTone = false)
            }
            if (state.guidanceBoundaryRows.isNotEmpty()) {
                HorizontalDivider()
                ReferenceTable(stringResource(R.string.recip_guidance_boundary), state.guidanceBoundaryRows, warningTone = true)
            }

            // Legend glossary explaining the reference annotations — at the very
            // bottom, matching iOS.
            if (state.legendLines.isNotEmpty()) {
                HorizontalDivider()
                Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    Text(stringResource(R.string.recip_legend), style = MaterialTheme.typography.titleSmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    state.legendLines.forEach { line ->
                        Text(localizedCoreText(line), style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    }
                }
            }

            // Sources citation (publisher · title · version) + reference line,
            // last, matching iOS "Sources". Shown for every published profile.
            // PTIMER-158 adds tappable official Source page / Download link rows
            // (full URL text) plus an optional no-reciprocity-data note.
            if (state.sourceCitationText != null || state.sourceCitationLink != null ||
                state.sourcePageUrl != null || state.downloadUrl != null || state.sourceNote != null
            ) {
                HorizontalDivider()
                val uriHandler = LocalUriHandler.current
                Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    Text(stringResource(R.string.recip_sources), style = MaterialTheme.typography.titleSmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    state.sourceCitationText?.let { Text(it, style = MaterialTheme.typography.bodyMedium) }
                    state.sourceCitationLink?.let {
                        Text(it, style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.primary)
                    }
                    state.sourcePageUrl?.let { url ->
                        Text(stringResource(R.string.recip_source_page), style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
                        Text(
                            url,
                            style = MaterialTheme.typography.bodyMedium,
                            color = MaterialTheme.colorScheme.primary,
                            modifier = Modifier.clickable { uriHandler.openUri(url) },
                        )
                    }
                    state.downloadUrl?.let { url ->
                        Text(stringResource(R.string.recip_download_link), style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
                        Text(
                            url,
                            style = MaterialTheme.typography.bodyMedium,
                            color = MaterialTheme.colorScheme.primary,
                            modifier = Modifier.clickable { uriHandler.openUri(url) },
                        )
                    }
                    state.sourceNote?.let {
                        Text(localizedCoreText(it), style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    }
                }
            }

            Spacer(Modifier.height(8.dp))
        }
    }
}

@Composable
private fun ResultLabel(text: String, modifier: Modifier = Modifier) {
    Text(text, modifier, style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
}

@Composable
private fun ResultValue(notation: ExposureTimeNotation?, modifier: Modifier = Modifier) {
    if (notation == null) {
        Text(stringResource(R.string.shooting_no_corrected_value), modifier, style = MaterialTheme.typography.titleMedium)
        return
    }
    ExposureTimeText(
        notation,
        primaryStyle = MaterialTheme.typography.headlineSmall.copy(fontFamily = FontFamily.Monospace),
        secondsStyle = MaterialTheme.typography.labelMedium.copy(fontFamily = FontFamily.Monospace),
        modifier = modifier,
    )
}

@Composable
private fun ReferenceTable(title: String, rows: List<ReciprocityReferenceRow>, warningTone: Boolean) {
    Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Text(title, style = MaterialTheme.typography.titleSmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
        rows.forEach { row -> ReferenceRowView(row, warningTone) }
    }
}

/** Holds each side of a range on one line, such as `02:00 (120s)-` or `16:40 (1000s)`. */
private val MeteredColumnWidth = 108.dp
private val ReferenceColumnSpacing = 12.dp

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun ReferenceRowView(row: ReciprocityReferenceRow, warningTone: Boolean) {
    val valueColor = if (warningTone) StatusWarning else MaterialTheme.colorScheme.onSurface
    Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
        Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(ReferenceColumnSpacing)) {
            FlowRow(Modifier.width(MeteredColumnWidth).semantics(mergeDescendants = true) {}) {
                row.metered.unbrokenPieces.forEach { piece ->
                    ExposureTimeSentence(
                        piece,
                        style = MaterialTheme.typography.bodyMedium.copy(fontFamily = FontFamily.Monospace),
                        localizedWords = { localizedCoreText(it) },
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        secondsColor = subduedSecondsColor,
                    )
                }
            }
            ExposureTimeSentence(
                row.value,
                style = MaterialTheme.typography.bodyMedium,
                localizedWords = { localizedCoreText(it) },
                color = valueColor,
            )
        }
        // Color filter / development note, indented under the value column so it
        // stays tied to this metered exposure.
        row.belowNote?.let { note ->
            Text(
                note,
                style = MaterialTheme.typography.bodyMedium,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                modifier = Modifier.padding(start = MeteredColumnWidth + ReferenceColumnSpacing),
            )
        }
    }
}

@Composable
private fun ModelRow(label: String, value: String) {
    Row(
        modifier = Modifier.fillMaxWidth(),
        horizontalArrangement = Arrangement.spacedBy(16.dp),
    ) {
        Text(label, style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
        Text(value, style = MaterialTheme.typography.bodyMedium, fontWeight = FontWeight.Medium)
    }
}

@Composable
private fun toneColor(tone: ReciprocityStatusTone): Color = when (tone) {
    ReciprocityStatusTone.success -> StatusSuccess
    ReciprocityStatusTone.info -> MaterialTheme.colorScheme.primary
    ReciprocityStatusTone.warning -> StatusWarning
    ReciprocityStatusTone.neutral -> MaterialTheme.colorScheme.onSurface
}
