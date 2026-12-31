// Copyright © 2026 Sangwook Han
// SPDX-License-Identifier: Apache-2.0

package com.sangwook.ptimer.ui.component

import androidx.annotation.StringRes
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.layout.AlignmentLine
import androidx.compose.ui.layout.FirstBaseline
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.layout.Placeable
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.constrainHeight
import androidx.compose.ui.unit.constrainWidth
import androidx.compose.ui.unit.dp
import com.sangwook.ptimer.core.exposure.ExposureTimeNotation
import com.sangwook.ptimer.core.exposure.ExposureTimePhrase
import kotlin.math.max
import kotlin.math.min

/** Space between the primary value and the seconds on one line. */
private val ExposureTimeSpacing = 5.dp

/** The seconds beside a primary value in the normal text color. */
private val normalSecondsColor: Color
    @Composable get() = MaterialTheme.colorScheme.onSurfaceVariant

/** The seconds on a line that is already subdued as a whole. */
internal val subduedSecondsColor: Color
    @Composable get() = MaterialTheme.colorScheme.onSurfaceVariant.copy(alpha = 0.8f)

/**
 * Draws one exposure time: the primary value followed by the smaller, subdued
 * seconds. When both do not fit on one line, the whole parenthesized part
 * moves below; it is never shrunk, split or cut (EXPOSURE-067).
 *
 * [reservedSecondsWidth] keeps at least that much room for the seconds even
 * when there are none, so the primary value stays in place while its value
 * changes. Where that room does not fit, none is kept.
 */
@Composable
internal fun ExposureTimeText(
    notation: ExposureTimeNotation,
    primaryStyle: TextStyle,
    secondsStyle: TextStyle,
    modifier: Modifier = Modifier,
    color: Color = MaterialTheme.colorScheme.onSurface,
    secondsColor: Color = normalSecondsColor,
    horizontalAlignment: Alignment.Horizontal = Alignment.Start,
    reservedSecondsWidth: Dp? = null,
) {
    Layout(
        content = {
            Text(notation.primaryText, style = primaryStyle, color = color, maxLines = 1, softWrap = false)
            notation.secondsText?.let {
                Text(it, style = secondsStyle, color = secondsColor, maxLines = 1, softWrap = false)
            }
        },
        // One item for assistive technology.
        modifier = modifier.semantics(mergeDescendants = true) {},
    ) { measurables, constraints ->
        val loose = constraints.copy(minWidth = 0, minHeight = 0)
        val secondsWidth = max(
            measurables.getOrNull(1)?.maxIntrinsicWidth(Constraints.Infinity) ?: 0,
            reservedSecondsWidth?.roundToPx() ?: 0,
        )
        val oneLineWidth = measurables[0].maxIntrinsicWidth(Constraints.Infinity) +
            if (secondsWidth > 0) ExposureTimeSpacing.roundToPx() + secondsWidth else 0
        // A time wider than the space shrinks instead of losing its end.
        val primary = measurables[0].measure(loose.copy(maxWidth = Constraints.Infinity))
        val primaryScale = min(1f, constraints.maxWidth / primary.width.coerceAtLeast(1).toFloat())
        val primaryWidth = (primary.width * primaryScale).toInt()
        val seconds = measurables.getOrNull(1)?.measure(loose)

        if (oneLineWidth <= constraints.maxWidth) {
            val baseline = max(primary.baseline, seconds?.baseline ?: 0)
            val primaryTop = baseline - primary.baseline
            val secondsTop = baseline - (seconds?.baseline ?: 0)
            val width = constraints.constrainWidth(oneLineWidth)
            val height = constraints.constrainHeight(
                max(primaryTop + primary.height, seconds?.let { secondsTop + it.height } ?: 0),
            )
            layout(width, height) {
                val left = horizontalAlignment.align(oneLineWidth, width, layoutDirection)
                primary.place(left, primaryTop)
                seconds?.place(left + oneLineWidth - seconds.width, secondsTop)
            }
        } else {
            val width = constraints.constrainWidth(max(primaryWidth, seconds?.width ?: 0))
            val height = constraints.constrainHeight(primary.height + (seconds?.height ?: 0))
            layout(width, height) {
                primary.placeWithLayer(horizontalAlignment.align(primaryWidth, width, layoutDirection), 0) {
                    scaleX = primaryScale
                    scaleY = primaryScale
                    transformOrigin = TransformOrigin(0f, 0.5f)
                }
                seconds?.place(horizontalAlignment.align(seconds.width, width, layoutDirection), primary.height)
            }
        }
    }
}

/** Intrinsic measuring reports no baseline; the bottom edge stands in for it. */
private val Placeable.baseline: Int
    get() = this[FirstBaseline].takeIf { it != AlignmentLine.Unspecified } ?: height

/** The translated sentence [id] with the time in place of its `%1$s`. */
@Composable
internal fun phraseResource(@StringRes id: Int, notation: ExposureTimeNotation): ExposureTimePhrase =
    ExposureTimePhrase.inSentence(stringResource(id), notation)

/**
 * Draws a sentence or a table cell that may hold exposure times. Only the
 * seconds are restyled, and they hold no space, so word wrapping moves them
 * whole. [localizedWords] translates the words between the times.
 */
@Composable
internal fun ExposureTimeSentence(
    phrase: ExposureTimePhrase,
    style: TextStyle,
    localizedWords: @Composable (String) -> String,
    modifier: Modifier = Modifier,
    color: Color = MaterialTheme.colorScheme.onSurface,
    secondsColor: Color = normalSecondsColor,
    secondsStyle: SpanStyle = SpanStyle(fontSize = MaterialTheme.typography.labelMedium.fontSize),
) {
    val words = phrase.parts.map { part ->
        when (part) {
            is ExposureTimePhrase.Part.Words -> localizedWords(part.text)
            is ExposureTimePhrase.Part.Time -> part.notation.primaryText
        }
    }
    val text = buildAnnotatedString {
        phrase.parts.forEachIndexed { index, part ->
            append(words[index])
            val seconds = (part as? ExposureTimePhrase.Part.Time)?.notation?.secondsText ?: return@forEachIndexed
            append(" ")
            withStyle(secondsStyle.copy(color = secondsColor)) { append(seconds) }
        }
    }
    Text(text, modifier, style = style, color = color)
}
