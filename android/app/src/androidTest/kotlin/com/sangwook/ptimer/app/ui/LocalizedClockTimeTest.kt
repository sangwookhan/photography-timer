// Copyright © 2026 Sangwook Han
// SPDX-License-Identifier: Apache-2.0

package com.sangwook.ptimer.app.ui

import android.content.Context
import android.content.res.Configuration
import android.os.ParcelFileDescriptor
import android.provider.Settings
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithText
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleOwner
import androidx.lifecycle.LifecycleRegistry
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.test.platform.app.InstrumentationRegistry
import com.sangwook.ptimer.app.ui.timer.FullTimerList
import com.sangwook.ptimer.app.vm.ShootingUiState
import com.sangwook.ptimer.app.vm.TimerCardState
import com.sangwook.ptimer.core.timer.TimerIdentity
import com.sangwook.ptimer.core.timer.TimerStatus
import com.sangwook.ptimer.ui.theme.PTimerTheme
import java.time.LocalDateTime
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.util.Locale
import java.util.UUID
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Before
import org.junit.Rule
import org.junit.Test

/**
 * L10N-013: a timer's end time follows the app's language and the user's
 * 12/24-hour setting, in the ongoing notification and on the timer card.
 */
class LocalizedClockTimeTest {
    @get:Rule val rule = createComposeRule()

    private val afternoon = LocalDateTime.of(2027, 1, 1, 15, 4, 5)
    private val instant = afternoon.atZone(ZoneId.systemDefault()).toInstant()
    private val context: Context get() = InstrumentationRegistry.getInstrumentation().targetContext
    private var savedSetting: String? = null

    @Before fun saveSetting() {
        savedSetting = Settings.System.getString(context.contentResolver, Settings.System.TIME_12_24)
    }

    @After fun restoreSetting() {
        shell(savedSetting?.let { "settings put system time_12_24 $it" } ?: "settings delete system time_12_24")
    }

    @Test
    fun theTimeFollowsTheHourSettingAndTheLanguage() {
        fun text(locale: Locale, is24Hour: Boolean) =
            plain(afternoon.format(DateTimeFormatter.ofPattern(clockTimePattern(locale, is24Hour), locale)))
        assertEquals(
            listOf("15:04:05", "3:04:05 PM", "15:04:05", "오후 3:04:05"),
            listOf(
                text(Locale.US, true), text(Locale.US, false),
                text(Locale.KOREA, true), text(Locale.KOREA, false),
            ),
        )
    }

    @Test
    fun theCardKeepsItsDateAndChangesOnlyTheTime() {
        fun text(locale: Locale, is24Hour: Boolean) =
            plain(dateAndClockTimeFormatter(locale, is24Hour).format(instant))
        assertEquals(
            listOf(
                "Jan 1, 2027, 15:04:05", "Jan 1, 2027, 3:04:05 PM",
                "2027. 1. 1. 15:04:05", "2027. 1. 1. 오후 3:04:05",
            ),
            listOf(
                text(Locale.US, true), text(Locale.US, false),
                text(Locale.KOREA, true), text(Locale.KOREA, false),
            ),
        )
    }

    @Test
    fun aNotificationMadeAfterTheSettingChangesUsesTheNewFormat() {
        val korean = localized(Locale.KOREA)
        setHours(24)
        assertEquals("15:04:05", clockTimeText(korean, instant))
        setHours(12)
        assertEquals("오후 3:04:05", plain(clockTimeText(korean, instant)))
    }

    /** The list state never changes here, so only the return itself can redraw the card. */
    @Test
    fun theCardShowsTheNewFormatAfterReturningToTheApp() {
        val owner = object : LifecycleOwner {
            override val lifecycle = LifecycleRegistry(this)
        }
        val korean = localized(Locale.KOREA)
        setHours(24)
        rule.runOnUiThread { owner.lifecycle.currentState = Lifecycle.State.RESUMED }
        rule.setContent {
            CompositionLocalProvider(
                LocalContext provides korean,
                LocalConfiguration provides korean.resources.configuration,
                LocalLifecycleOwner provides owner,
            ) {
                PTimerTheme { FullTimerList(state = runningTimer(), onEvent = {}, onCollapse = {}, focusId = null) }
            }
        }
        rule.onNodeWithText("15:04:05", substring = true).assertIsDisplayed()
        rule.runOnUiThread { owner.lifecycle.currentState = Lifecycle.State.STARTED }
        setHours(12)
        rule.runOnUiThread { owner.lifecycle.currentState = Lifecycle.State.RESUMED }
        rule.onNodeWithText("오후 3:04:05", substring = true).assertIsDisplayed()
    }

    private fun runningTimer() = ShootingUiState(
        active = listOf(
            TimerCardState(
                id = UUID.randomUUID(),
                order = 1,
                identity = TimerIdentity(title = "Camera 1"),
                status = TimerStatus.running,
                remainingSeconds = 120.0,
                endDate = instant,
                remainingAtCancelSeconds = null,
                durationSeconds = 120.0,
            ),
        ),
        now = instant.minusSeconds(120),
    )

    private fun localized(locale: Locale): Context =
        context.createConfigurationContext(
            Configuration(context.resources.configuration).apply { setLocale(locale) },
        )

    private fun setHours(hours: Int) = shell("settings put system time_12_24 $hours")

    /** Reads to the end, so the command has finished when this returns. */
    private fun shell(command: String) {
        val output = InstrumentationRegistry.getInstrumentation().uiAutomation.executeShellCommand(command)
        ParcelFileDescriptor.AutoCloseInputStream(output).use { it.readBytes() }
    }

    /** The space before AM/PM differs between system versions. */
    private fun plain(text: String) = text.replace('\u202F', ' ').replace('\u00A0', ' ')
}
