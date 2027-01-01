// Copyright © 2026 Sangwook Han
// SPDX-License-Identifier: Apache-2.0

package com.sangwook.ptimer.app.ui.shooting

import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.PressInteraction
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.layout.layout
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.DpSize
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.sangwook.ptimer.R
import com.sangwook.ptimer.core.exposure.ExposureTimeNotation
import com.sangwook.ptimer.ui.component.ExposureTimeText
import com.sangwook.ptimer.ui.theme.ndOffColor

/**
 * The press on a result row's label and what the row shows for the other
 * state. Both labels and both values decide the placement together, so the
 * label stays where it is, at one size, while a press switches them.
 */
internal class ResultLabelToggle(
    val isPressable: Boolean,
    /** The row is showing its temporary value. */
    val isEmphasized: Boolean,
    val otherLabel: String,
    val otherNotation: ExposureTimeNotation?,
    val stateDescription: String,
    val actionLabel: String,
    val onPress: () -> Unit,
    /** Released inside the label. */
    val onRelease: () -> Unit,
    /** Released outside, or the press was taken away, as by a page swipe. */
    val onCancel: () -> Unit,
    /** The same switch without a press, from assistive technology. */
    val onToggle: () -> Unit,
)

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
    /** Makes the label a button (FILTER-ND-OFF-003). */
    labelToggle: ResultLabelToggle? = null,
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
    fun size(text: String, style: TextStyle) = with(density) {
        measurer.measure(text, style, maxLines = 1, softWrap = false).size.let { DpSize(it.width.toDp(), it.height.toDp()) }
    }
    fun width(text: String, style: TextStyle) = size(text, style).width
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

    val rowHeight = mainResultRowHeight
    val labelSize = size(label, labelStyle)
    val labelWidth = maxOf(labelSize.width, labelToggle?.let { width(it.otherLabel, labelStyle) } ?: 0.dp)
    val valueWidth = maxOf(
        width(valueText, valueStyle),
        labelToggle?.otherNotation?.let { width(it.primaryText, valueStyle) } ?: 0.dp,
    )
    BoxWithConstraints(Modifier.fillMaxWidth().height(rowHeight)) {
        val valueFitsBesideLabel = labelWidth + RowSpacing + valueWidth + RowSpacing + StartButtonSize <= maxWidth

        @Composable
        fun Label() {
            if (labelToggle?.isPressable != true) {
                ResultLabel(label, labelStyle, labelToggle?.let { labelWidth })
                return
            }
            // The press target is a touch target high and centred on the row
            // wherever the label sits in it, so it never leaves the row.
            val targetHeight = maxOf(MinimumTargetHeight, labelSize.height)
            val labelTop = if (valueFitsBesideLabel) {
                (rowHeight - labelSize.height) / 2
            } else {
                ((rowHeight - labelSize.height - size(valueText, valueStyle).height) / 2).coerceAtLeast(0.dp)
            }
            val above = (labelTop - (rowHeight - targetHeight) / 2).coerceIn(0.dp, targetHeight - labelSize.height)
            PressableResultLabel(
                label, labelStyle, labelWidth, labelToggle,
                above = above, below = targetHeight - labelSize.height - above,
            )
        }
        Row(
            modifier = Modifier.fillMaxSize(),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(RowSpacing),
        ) {
            if (valueFitsBesideLabel) {
                Label()
                Value(Alignment.End, reservedSecondsWidth, Modifier.weight(1f))
            } else {
                Column(Modifier.weight(1f)) {
                    Label()
                    Value(Alignment.Start, null)
                }
            }
            StartButton(onStart, startEnabled, startContentDescription)
        }
    }
}

private val RowSpacing = 8.dp
private val StartButtonSize = 48.dp
private val MinimumTargetHeight = 48.dp

@Composable
private fun ResultLabel(text: String, style: TextStyle, width: Dp?) {
    Text(
        text,
        modifier = if (width != null) Modifier.width(width) else Modifier,
        style = style,
        maxLines = 1,
        color = MaterialTheme.colorScheme.onSurfaceVariant,
    )
}

/**
 * The label as a button. Pointer presses and releases are followed through
 * the interactions alone, in order, so a tap shorter than one frame and a
 * press the page swipe takes away both end as they should. The press area
 * reaches [above] and [below] the text without adding to the row's layout.
 */
@Composable
private fun PressableResultLabel(
    text: String,
    style: TextStyle,
    width: Dp,
    toggle: ResultLabelToggle,
    above: Dp,
    below: Dp,
) {
    val interactions = remember { MutableInteractionSource() }
    val isPressed by interactions.collectIsPressedAsState()
    val current by rememberUpdatedState(toggle)
    LaunchedEffect(interactions) {
        try {
            interactions.interactions.collect { interaction ->
                when (interaction) {
                    is PressInteraction.Press -> current.onPress()
                    is PressInteraction.Release -> current.onRelease()
                    is PressInteraction.Cancel -> current.onCancel()
                }
            }
        } finally {
            current.onCancel()
        }
    }
    Text(
        text,
        modifier = Modifier
            .layout { measurable, constraints ->
                val placeable = measurable.measure(constraints.copy(minHeight = 0, maxHeight = Constraints.Infinity))
                val reach = above.roundToPx()
                layout(placeable.width, placeable.height - reach - below.roundToPx()) { placeable.place(0, -reach) }
            }
            .testTag("nd-off-label")
            .semantics {
                stateDescription = toggle.stateDescription
                // Assistive technology switches without a press.
                onClick(label = toggle.actionLabel) { current.onToggle(); true }
            }
            .clickable(interactionSource = interactions, indication = null, role = Role.Button, onClick = {})
            .padding(top = above, bottom = below)
            .alpha(if (isPressed) PressedLabelAlpha else 1f)
            .width(width),
        style = style,
        maxLines = 1,
        color = if (toggle.isEmphasized) ndOffColor() else MaterialTheme.colorScheme.primary,
    )
}

/** Still readable while pressed, as on iOS. */
private const val PressedLabelAlpha = 0.8f
