// Copyright © 2026 Sangwook Han
// SPDX-License-Identifier: Apache-2.0

package com.sangwook.ptimer.app.ui

import org.junit.Assert.assertEquals
import org.junit.Test
import java.io.File

/** The unsaved-timer alert (TIMER-SAVE-002) says the same as on iPhone. */
class TimerSaveFailureStringsTest {
    private fun values(dir: String): List<String> {
        val xml = File("src/main/res/$dir/strings.xml").readText()
        return listOf(
            "timer_start_failed_title",
            "timer_change_failed_title",
            "timer_save_failed_no_space",
            "timer_save_failed",
            "action_ok",
        ).map { name ->
            requireNotNull(Regex("""<string name="$name">(.*?)</string>""").find(xml)) { "$name missing in $dir" }
                .groupValues[1]
        }
    }

    @Test
    fun timerSaveFailureTextMatchesIPhone() {
        assertEquals(
            listOf(
                "Timer could not start",
                "Timer not changed",
                "There is not enough storage space. Free up space and try again.",
                "It could not be saved. Try again.",
                "OK",
            ),
            values("values"),
        )
        assertEquals(
            listOf(
                "타이머를 시작하지 못했습니다",
                "타이머를 변경하지 못했습니다",
                "저장 공간이 부족합니다. 공간을 확보한 뒤 다시 시도해 주세요.",
                "저장하지 못했습니다. 다시 시도해 주세요.",
                "확인",
            ),
            values("values-ko"),
        )
    }
}
