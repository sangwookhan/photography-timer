// Copyright © 2026 Sangwook Han
// SPDX-License-Identifier: Apache-2.0

package com.sangwook.ptimer.app.ui.shooting

import androidx.compose.ui.res.stringResource
import com.sangwook.ptimer.R
import com.sangwook.ptimer.app.ui.localizedCoreText
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.text.TextAutoSize
import androidx.compose.material.icons.filled.Edit
import androidx.compose.material3.Button
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.BaselineShift
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.sangwook.ptimer.ui.component.ExposureTimeText
import com.sangwook.ptimer.ui.component.GraphLegend
import com.sangwook.ptimer.ui.component.ReciprocityGraphView
import com.sangwook.ptimer.ui.component.subduedSecondsColor
import com.sangwook.ptimer.core.customfilm.CustomFilmCheckpointRow
import com.sangwook.ptimer.core.customfilm.CustomFilmReferencePointRow
import com.sangwook.ptimer.core.customfilm.CustomTableFittedFormula
import com.sangwook.ptimer.core.exposure.ExposureTimeNotation
import com.sangwook.ptimer.core.reciprocity.ReciprocityGraph
import com.sangwook.ptimer.ui.theme.StatusWarning
import java.math.BigDecimal
import java.math.RoundingMode
/**
 * Inline "App-derived formula preview" under the table editor (iOS
 * PTIMER-179/180): the power-law fit from the current anchors, inspection-only,
 * with a per-anchor source-vs-fit comparison, a quality classification, and a
 * Create Custom Formula CTA. The table always stays the reliable calculation.
 */
@Composable
internal fun FittedFormulaSection(
    outcome: CustomTableFittedFormula.Outcome,
    onCreateFormula: () -> Unit,
) {
    Spacer(Modifier.height(16.dp))
    Text(
        stringResource(R.string.cf_app_derived_formula),
        style = MaterialTheme.typography.labelSmall,
        fontWeight = FontWeight.SemiBold,
        color = MaterialTheme.colorScheme.onSurfaceVariant,
    )
    Spacer(Modifier.height(8.dp))
    when (outcome) {
        is CustomTableFittedFormula.Outcome.Unavailable -> {
            Text(localizedCoreText(outcome.message), style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
        }
        is CustomTableFittedFormula.Outcome.Available -> {
            val f = outcome.formula
            Text(
                buildAnnotatedString {
                    append("Tc = ${fitNum(f.coefficientSeconds)} × Tm")
                    withStyle(SpanStyle(baselineShift = BaselineShift.Superscript, fontSize = 11.sp)) {
                        append(fitNum(f.exponent))
                    }
                },
                style = MaterialTheme.typography.titleMedium,
                fontFamily = FontFamily.Monospace,
            )
            Spacer(Modifier.height(2.dp))
            Text(
                "a ${fitNum(f.coefficientSeconds)} · p ${fitNum(f.exponent)} · b ${fitNum(f.offsetSeconds)}",
                style = MaterialTheme.typography.bodySmall,
                fontFamily = FontFamily.Monospace,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
            Spacer(Modifier.height(8.dp))
            // Per-anchor source-vs-fit comparison.
            Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                f.comparisonRows.forEach { row ->
                    Row {
                        TimeCell(row.meteredSeconds, weight = TIME_COLUMN_WEIGHT)
                        TimeCell(row.sourceCorrectedSeconds, weight = TIME_COLUMN_WEIGHT, isSubdued = true)
                        TimeCell(row.fittedCorrectedSeconds, weight = TIME_COLUMN_WEIGHT)
                        StopErrorCell(row.stopError)
                    }
                }
            }
            Spacer(Modifier.height(8.dp))
            Text(
                localizedCoreText(f.quality.displayLabel) + " · " +
                    stringResource(R.string.cf_fit_worst_error, fitNum(f.worstAbsoluteStopError)),
                style = MaterialTheme.typography.bodyMedium,
                fontWeight = FontWeight.Medium,
                color = when (f.quality) {
                    CustomTableFittedFormula.FitQuality.good -> MaterialTheme.colorScheme.primary
                    CustomTableFittedFormula.FitQuality.borderline -> StatusWarning
                    CustomTableFittedFormula.FitQuality.poor -> MaterialTheme.colorScheme.error
                },
            )
            if (f.isTwoAnchorExactFit) {
                Spacer(Modifier.height(4.dp))
                Text(
                    stringResource(R.string.cf_two_anchor_note),
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }
            Spacer(Modifier.height(8.dp))
            Text(
                stringResource(R.string.cf_not_manufacturer),
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
            Spacer(Modifier.height(12.dp))
            Button(onClick = onCreateFormula, modifier = Modifier.fillMaxWidth()) {
                Text(stringResource(R.string.cf_create_custom_formula))
            }
            Spacer(Modifier.height(4.dp))
            Text(
                stringResource(R.string.cf_table_saved_note),
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
        }
    }
}

/** Rounds to four decimals like the formula editor's numbers, and keeps `0.0` for zero. */
internal fun fitNum(value: Double): String =
    BigDecimal(value).setScale(4, RoundingMode.HALF_UP).toDouble().toString()

/**
 * "Preview" reciprocity curve at the foot of a custom-film editor (matches the
 * iOS editor's Preview section). Shows the live log-log graph once the inputs
 * form a buildable profile, with a placeholder hint until then.
 */
@Composable
internal fun ReciprocityPreviewSection(
    graph: ReciprocityGraph?,
    basis: String? = null,
    checkpoints: List<CustomFilmCheckpointRow> = emptyList(),
) {
    Spacer(Modifier.height(16.dp))
    Text(
        stringResource(R.string.cf_preview),
        style = MaterialTheme.typography.titleSmall,
        color = MaterialTheme.colorScheme.onSurfaceVariant,
    )
    Spacer(Modifier.height(8.dp))
    if (graph == null) {
        Text(
            stringResource(R.string.cf_preview_fill),
            style = MaterialTheme.typography.bodySmall,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
        )
    } else {
        ReciprocityGraphView(graph, Modifier.fillMaxWidth().height(220.dp))
        Spacer(Modifier.height(4.dp))
        Text(
            stringResource(R.string.cf_preview_axis_label),
            style = MaterialTheme.typography.labelSmall,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
        )
        Spacer(Modifier.height(8.dp))
        GraphLegend(graph)
        if (basis != null) {
            Spacer(Modifier.height(16.dp))
            CalculationBasisBlock(basis)
        }
        if (checkpoints.isNotEmpty()) {
            Spacer(Modifier.height(16.dp))
            CheckpointTable(checkpoints)
        }
    }
    Spacer(Modifier.height(8.dp))
}

/** "Calculation basis" line under the preview graph (iOS parity); the exponent
 *  after `Tm^` renders as a superscript. */
@Composable
internal fun CalculationBasisBlock(basis: String) {
    Text(
        stringResource(R.string.cf_calculation_basis),
        style = MaterialTheme.typography.labelSmall,
        fontWeight = FontWeight.SemiBold,
        color = MaterialTheme.colorScheme.onSurfaceVariant,
    )
    Spacer(Modifier.height(4.dp))
    val caret = basis.indexOf('^')
    val text = if (caret < 0) {
        buildAnnotatedString { append(basis) }
    } else {
        buildAnnotatedString {
            append(basis.substring(0, caret))
            withStyle(SpanStyle(baselineShift = BaselineShift.Superscript, fontSize = 11.sp)) {
                append(basis.substring(caret + 1))
            }
        }
    }
    Text(text, style = MaterialTheme.typography.titleMedium, fontFamily = FontFamily.Monospace)
}

/** Per-sample checkpoint table (metered → corrected → Δstop) mirroring the iOS
 *  editor preview, so the photographer can sanity-check the curve before saving. */
@Composable
internal fun CheckpointTable(rows: List<CustomFilmCheckpointRow>) {
    Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
        rows.forEach { row ->
            Row {
                TimeCell(row.meteredSeconds, weight = 1.15f)
                TimeCell(row.correctedSeconds, weight = 1.3f)
                val stopDelta = row.stopDelta
                Text(
                    if (stopDelta == null) {
                        stringResource(R.string.cf_checkpoint_no_correction)
                    } else {
                        stringResource(R.string.cf_checkpoint_stops_format, stopDelta)
                    },
                    style = MaterialTheme.typography.labelMedium,
                    color = when {
                        row.stopDelta == null -> MaterialTheme.colorScheme.onSurfaceVariant
                        row.beyondSourceRange -> StatusWarning
                        else -> MaterialTheme.colorScheme.primary
                    },
                    textAlign = TextAlign.End,
                    modifier = Modifier.weight(1f).alignByBaseline(),
                )
            }
        }
    }
}

/**
 * Reference points for a formula derived from a table (iOS PTIMER-180): the
 * source table's anchors with the formula's prediction and the stop error,
 * resolved against the table's current anchors so edits to the table appear.
 */
@Composable
internal fun ReferencePointsSection(rows: List<CustomFilmReferencePointRow>) {
    Spacer(Modifier.height(16.dp))
    Text(
        stringResource(R.string.cf_reference_points),
        style = MaterialTheme.typography.labelSmall,
        fontWeight = FontWeight.SemiBold,
        color = MaterialTheme.colorScheme.onSurfaceVariant,
    )
    Spacer(Modifier.height(6.dp))
    Row(verticalAlignment = Alignment.CenterVertically) {
        Text(stringResource(R.string.cf_ref_header_metered), style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.onSurfaceVariant, maxLines = 1, modifier = Modifier.weight(TIME_COLUMN_WEIGHT))
        Text(stringResource(R.string.cf_formula), style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.onSurfaceVariant, maxLines = 1, modifier = Modifier.weight(TIME_COLUMN_WEIGHT))
        Text(stringResource(R.string.cf_table), style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.onSurfaceVariant, maxLines = 1, modifier = Modifier.weight(TIME_COLUMN_WEIGHT))
        Text(stringResource(R.string.cf_ref_header_error), style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.onSurfaceVariant, textAlign = TextAlign.End, modifier = Modifier.weight(ERROR_COLUMN_WEIGHT))
    }
    Spacer(Modifier.height(4.dp))
    Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
        rows.forEach { row ->
            Row {
                TimeCell(row.meteredSeconds, weight = TIME_COLUMN_WEIGHT)
                TimeCell(row.formulaCorrectedSeconds, weight = TIME_COLUMN_WEIGHT)
                TimeCell(row.referenceCorrectedSeconds, weight = TIME_COLUMN_WEIGHT, isSubdued = true)
                StopErrorCell(
                    row.stopError,
                    color = row.stopError?.let { if (kotlin.math.abs(it) <= 0.1) MaterialTheme.colorScheme.onSurfaceVariant else StatusWarning }
                        ?: MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }
        }
    }
    Spacer(Modifier.height(4.dp))
    Text(
        stringResource(R.string.cf_reference_points_caption),
        style = MaterialTheme.typography.bodySmall,
        color = MaterialTheme.colorScheme.onSurfaceVariant,
    )
}

/**
 * Columns of the tables with three times and a stop error. A time from an hour
 * on just fits its column on a 360dp phone at the editor's largest text.
 */
private const val TIME_COLUMN_WEIGHT = 1.2f
private const val ERROR_COLUMN_WEIGHT = 0.9f

/** Two decimals with a sign. A value that rounds to zero has no sign. */
internal fun signedStops(stops: Double): String {
    val text = "%+.2f".format(stops)
    return if (text.any { it.isDigit() && it.digitToInt() != 0 }) text else text.drop(1)
}

/** The stop error of an editor table on one line. At large text sizes it shrinks to fit its column. */
@Composable
private fun RowScope.StopErrorCell(stops: Double?, color: Color = Color.Unspecified) {
    val style = MaterialTheme.typography.labelMedium
    Text(
        stops?.let { stringResource(R.string.cf_stop_error, signedStops(it)) } ?: "—",
        style = style,
        color = color,
        textAlign = TextAlign.End,
        maxLines = 1,
        softWrap = false,
        autoSize = TextAutoSize.StepBased(minFontSize = 9.sp, maxFontSize = style.fontSize, stepSize = 0.25.sp),
        modifier = Modifier.weight(ERROR_COLUMN_WEIGHT).alignByBaseline(),
    )
}

/** One time of an editor table. The seconds move below the value when the column is narrow. */
@Composable
private fun RowScope.TimeCell(seconds: Double?, weight: Float, isSubdued: Boolean = false) {
    val style = MaterialTheme.typography.bodySmall.copy(fontFamily = FontFamily.Monospace)
    // Keeps the columns apart.
    val modifier = Modifier.weight(weight).alignByBaseline().padding(end = 4.dp)
    if (seconds == null) {
        Text("—", modifier, style = style, maxLines = 1)
        return
    }
    val colors = MaterialTheme.colorScheme
    ExposureTimeText(
        ExposureTimeNotation.of(seconds),
        primaryStyle = style,
        secondsStyle = MaterialTheme.typography.labelSmall,
        modifier = modifier,
        color = if (isSubdued) colors.onSurfaceVariant else colors.onSurface,
        secondsColor = if (isSubdued) subduedSecondsColor else colors.onSurfaceVariant,
    )
}
