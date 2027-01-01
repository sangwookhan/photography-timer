// Copyright © 2026 Sangwook Han
// SPDX-License-Identifier: Apache-2.0

package com.sangwook.ptimer.app.ui

import android.app.LocaleManager
import android.content.Context
import android.content.res.Configuration
import android.os.LocaleList
import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performScrollTo
import androidx.test.core.app.ApplicationProvider
import androidx.test.filters.SdkSuppress
import com.sangwook.ptimer.app.ui.details.ReciprocityDetailsScreen
import com.sangwook.ptimer.app.ui.shooting.FilmPickerSheet
import com.sangwook.ptimer.app.ui.shooting.TargetShutterSheet
import com.sangwook.ptimer.app.vm.CalculatorController
import com.sangwook.ptimer.app.vm.FilmOption
import com.sangwook.ptimer.core.catalog.LaunchPresetFilmCatalogV2
import com.sangwook.ptimer.ui.theme.PTimerTheme
import java.util.Locale
import org.junit.AfterClass
import org.junit.Assert.assertEquals
import org.junit.BeforeClass
import org.junit.Rule
import org.junit.Test

/**
 * L10N-010: with the app in Korean, the Details table titles, the film picker, the target
 * wheels, and the timer notifications are Korean. The app's own language is set, not a composition local,
 * because a bottom sheet reads its resources from the activity.
 */
@SdkSuppress(minSdkVersion = 33)
class KoreanWordingTest {
    @get:Rule val rule = createComposeRule()

    @Test
    fun detailsReferenceTitlesAreKorean() {
        val controller = CalculatorController(films = LaunchPresetFilmCatalogV2.films)
        val state = LaunchPresetFilmCatalogV2.films.firstNotNullOf { film ->
            controller.selectFilm(film.id)
            controller.detailsState()
                ?.takeIf { it.sourceReferenceRows.isNotEmpty() && it.guidanceBoundaryRows.isNotEmpty() }
        }
        // The graph legend also says 출처 참조; without the graph only the title does.
        rule.setContent {
            PTimerTheme { ReciprocityDetailsScreen(state.copy(graph = null), onBack = {}, onSelectModel = {}) }
        }
        rule.onAllNodesWithText("Source reference").assertCountEquals(0)
        rule.onAllNodesWithText("Guidance boundary").assertCountEquals(0)
        rule.onNodeWithText("출처 참조").performScrollTo().assertIsDisplayed()
        rule.onNodeWithText("가이드 경계").performScrollTo().assertIsDisplayed()
    }

    /** A manufacturer-less film is grouped under a fixed English key; only its title is Korean. */
    @Test
    fun filmPickerBadgeAndOtherGroupAreKorean() {
        rule.setContent {
            PTimerTheme {
                FilmPickerSheet(
                    filmOptions = listOf(
                        FilmOption("a", "Film A", manufacturer = "ADOX", isUnofficial = true),
                        FilmOption("b", "Film B"),
                    ),
                    selectedFilmId = null, onSelect = {}, onCreateNew = {}, onEditFilm = {}, onDeleteFilm = {}, onDismiss = {},
                )
            }
        }
        rule.onNodeWithText("ADOX").assertIsDisplayed()
        rule.onNodeWithText("비공식").assertIsDisplayed()
        rule.onNodeWithText("기타").assertIsDisplayed()
    }

    @Test
    fun targetWheelsAreKoreanOnScreenAndToAScreenReader() {
        // 45 s is not a quick preset, so the sheet opens on the wheels.
        rule.setContent {
            PTimerTheme { TargetShutterSheet(initialSeconds = 45.0, onConfirm = {}, onDismiss = {}) }
        }
        for (unit in listOf("시간", "분", "초")) {
            rule.onNodeWithText(unit).assertIsDisplayed()
            rule.onNodeWithContentDescription(unit).assertIsDisplayed()
        }
    }

    @Test
    fun notificationWordsFollowTheLanguageAndKeepTheirEnglish() {
        fun words(tag: String): List<String> {
            val configuration = Configuration(context.resources.configuration).apply { setLocale(Locale.forLanguageTag(tag)) }
            val words = timerAlertWords(context.createConfigurationContext(configuration).resources)
            val sources =
                listOf("Calculated", "Adjusted Exposure", "Exposure without ND", "Corrected Exposure", "Target Exposure")
            return sources.map(words.sourceName) + words.noFilm + words.ongoing("10:00:00", 1) + words.ongoing("10:00:00", 2)
        }
        assertEquals(
            listOf(
                "Calculated", "Adjusted Exposure", "Exposure without ND", "Corrected Exposure", "Target Exposure",
                "No film", "Expected completion 10:00:00", "Expected completion 10:00:00 · 2 timers",
            ),
            words("en"),
        )
        assertEquals(
            listOf(
                "계산값", "ND 적용 노출", "ND 제외 노출", "상반칙 보정", "목표 노출",
                "필름 없음", "완료 예정 10:00:00", "완료 예정 10:00:00 · 타이머 2개",
            ),
            words("ko"),
        )
    }

    companion object {
        private val context: Context get() = ApplicationProvider.getApplicationContext()

        private fun useLanguage(tags: String) {
            context.getSystemService(LocaleManager::class.java).applicationLocales = LocaleList.forLanguageTags(tags)
        }

        @BeforeClass @JvmStatic
        fun useKorean() {
            useLanguage("ko")
            // The system hands the new language to the process a moment later.
            val deadline = System.currentTimeMillis() + 5_000
            while (context.resources.configuration.locales[0].language != "ko") {
                check(System.currentTimeMillis() < deadline) { "the app language did not change" }
                Thread.sleep(50)
            }
        }

        @AfterClass @JvmStatic
        fun restoreLanguage() = useLanguage("")
    }
}
