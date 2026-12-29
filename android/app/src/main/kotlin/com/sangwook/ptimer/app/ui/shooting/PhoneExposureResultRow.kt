// Copyright © 2026 Sangwook Han
// SPDX-License-Identifier: Apache-2.0

package com.sangwook.ptimer.app.ui.shooting

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.sangwook.ptimer.R
import com.sangwook.ptimer.core.exposure.ExposureTimeNotation
import com.sangwook.ptimer.ui.component.ExposureTimeText

/**
 * One result row, on every width. The label keeps its own width first and the
 * value takes the rest, so a time that does not fit beside the label moves its
 * seconds below the value. When even the value alone does not fit, it moves
 * below the label. The row height never changes.
 */
@Composable
internal fun PhoneExposureResultRow(
    label: String,
    /** Null shows the "no corrected value" status instead of a time. */
    notation: ExposureTimeNotation?,
    onStart: () -> Unit,
    startEnabled: Boolean,
    startContentDescription: String,
) {
    val labelStyle = mainLabelStyle()
    val baseValueStyle = MaterialTheme.typography.titleMedium.copy(fontWeight = FontWeight.Bold)
    val valueStyle = baseValueStyle.copy(
        fontSize = if (LocalPhoneShooting.current) 24.sp else baseValueStyle.fontSize,
        fontFamily = if (notation != null) FontFamily.Monospace else FontFamily.Default,
    )
    val secondsStyle = MaterialTheme.typography.labelSmall.copy(fontFamily = FontFamily.Monospace)
    val valueText = notation?.primaryText ?: stringResource(R.string.shooting_no_corrected_value)
    val measurer = rememberTextMeasurer()
    val density = LocalDensity.current
    fun width(text: String, style: TextStyle) = with(density) {
        measurer.measure(text, style, maxLines = 1, softWrap = false).size.width.toDp()
    }
    // The longest seconds the notation shows.
    val reservedSecondsWidth = width("(86399s)", secondsStyle)

    @Composable
    fun Value(alignment: Alignment.Horizontal, reserved: Dp?, modifier: Modifier = Modifier) {
        if (notation == null) {
            Text(
                valueText,
                modifier,
                style = valueStyle,
                color = MaterialTheme.colorScheme.tertiary,
                textAlign = if (alignment == Alignment.End) TextAlign.End else TextAlign.Start,
                maxLines = 1,
            )
        } else {
            ExposureTimeText(
                notation,
                primaryStyle = valueStyle,
                secondsStyle = secondsStyle,
                modifier = modifier,
                horizontalAlignment = alignment,
                reservedSecondsWidth = reserved,
            )
        }
    }

    BoxWithConstraints(Modifier.fillMaxWidth().height(mainResultRowHeight)) {
        val valueFitsBesideLabel =
            width(label, labelStyle) + RowSpacing + width(valueText, valueStyle) + RowSpacing + StartButtonSize <= maxWidth
        Row(
            modifier = Modifier.fillMaxSize(),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(RowSpacing),
        ) {
            if (valueFitsBesideLabel) {
                ResultLabel(label, labelStyle)
                Value(Alignment.End, reservedSecondsWidth, Modifier.weight(1f))
            } else {
                Column(Modifier.weight(1f)) {
                    ResultLabel(label, labelStyle)
                    Value(Alignment.Start, null)
                }
            }
            StartButton(onStart, startEnabled, startContentDescription)
        }
    }
}

private val RowSpacing = 8.dp
private val StartButtonSize = 48.dp

@Composable
private fun ResultLabel(text: String, style: TextStyle) {
    Text(text, style = style, maxLines = 1, color = MaterialTheme.colorScheme.onSurfaceVariant)
}
