// Copyright © 2026 Sangwook Han
// SPDX-License-Identifier: Apache-2.0

package com.sangwook.ptimer.app.ui.shooting

import org.junit.Assert.assertEquals
import org.junit.Test

class TargetShutterTextTest {
    /** The target follows the one notation; the presets stay as choices (TARGET-030). */
    @Test
    fun targetShutterUsesFullNotation() {
        assertEquals("03:20 (200s)", targetNotation(200.0).fullText)
        assertEquals("30s", targetNotation(30.0).fullText)
        assertEquals("0s", targetNotation(0.0).fullText)

        assertEquals(
            listOf(
                "1s", "2s", "4s", "8s", "15s", "30s", "1m", "2m", "4m", "8m", "15m", "30m",
                "1h", "2h", "4h", "8h",
            ),
            QuickPresets.map { presetLabel(it) },
        )
    }
}
