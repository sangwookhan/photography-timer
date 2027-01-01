// Copyright © 2026 Sangwook Han
// SPDX-License-Identifier: Apache-2.0

package com.sangwook.ptimer.ui.theme

import android.content.res.Configuration
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.test.junit4.createComposeRule
import com.sangwook.ptimer.core.exposure.FilterSetColor
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test

/** The app's own theme picks the filter colors, not the system's setting. */
class FilterColorThemeTest {
    @get:Rule
    val compose = createComposeRule()

    @Test
    fun darkAppOnALightSystemUsesTheDarkColors() = assertColors(
        systemNight = Configuration.UI_MODE_NIGHT_NO,
        appDark = true,
        nd = Color(0xFF64B5F6),
        setRed = Color(0xFFEF5350),
    )

    @Test
    fun lightAppOnADarkSystemUsesTheLightColors() = assertColors(
        systemNight = Configuration.UI_MODE_NIGHT_YES,
        appDark = false,
        nd = Color(0xFF1565C0),
        setRed = Color(0xFFD32F2F),
    )

    private fun assertColors(systemNight: Int, appDark: Boolean, nd: Color, setRed: Color) {
        var actual: Pair<Color, Color>? = null
        compose.setContent {
            val system = Configuration(LocalConfiguration.current).apply {
                uiMode = (uiMode and Configuration.UI_MODE_NIGHT_MASK.inv()) or systemNight
            }
            CompositionLocalProvider(LocalConfiguration provides system) {
                PTimerTheme(darkTheme = appDark, dynamicColor = false) {
                    actual = filterTypePalette().nd to filterSetColor(FilterSetColor.red)
                }
            }
        }
        compose.waitForIdle()
        // Both at once, so a failure shows which of the two is wrong.
        assertEquals(nd to setRed, actual)
    }
}
