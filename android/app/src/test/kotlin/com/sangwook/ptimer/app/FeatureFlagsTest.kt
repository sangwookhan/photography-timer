// Copyright © 2026 Sangwook Han
// SPDX-License-Identifier: Apache-2.0

package com.sangwook.ptimer.app

import com.sangwook.ptimer.BuildConfig
import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Test

/**
 * The feature flag rule (FLAG-002) is stated once in
 * `shared/test-fixtures/feature-flags.json`, which the iOS tests read too.
 * Gradle runs this test for the debug and the release variant, so the one
 * test covers both rows.
 */
class FeatureFlagsTest {

    @Test
    fun shootingSessionAvailabilityMatchesSharedExamples() {
        assertEquals(
            sharedExample(flag = "shootingRecord", buildType = BuildConfig.BUILD_TYPE),
            FeatureFlags.shootingRecord,
        )
    }

    /**
     * Reads the row as text: `org.json` is an Android stub in JVM unit tests
     * and would answer false for every row. Anything other than exactly one
     * flag section and one row for the build type fails; there is no default.
     */
    private fun sharedExample(flag: String, buildType: String): Boolean {
        val text = fixtureText()
        val marker = Regex("\"flag\"\\s*:\\s*\"")
        val starts = Regex("\"flag\"\\s*:\\s*\"${Regex.escape(flag)}\"").findAll(text).toList()
        check(starts.size == 1) { "Expected one \"$flag\" flag, found ${starts.size}" }
        val from = starts.single().range.first
        val next = marker.find(text, starts.single().range.last + 1)?.range?.first ?: text.length
        val section = text.substring(from, next)

        val rows = Regex(
            "\"buildType\"\\s*:\\s*\"${Regex.escape(buildType)}\"\\s*,\\s*\"enabled\"\\s*:\\s*(true|false)"
        ).findAll(section).toList()
        check(rows.size == 1) { "Expected one \"$buildType\" row for \"$flag\", found ${rows.size}" }
        return rows.single().groupValues[1].toBooleanStrict()
    }

    private fun fixtureText(): String {
        var dir: File? = File(System.getProperty("user.dir")).absoluteFile
        while (dir != null) {
            val candidate = File(dir, "shared/test-fixtures/feature-flags.json")
            if (candidate.exists()) return candidate.readText()
            dir = dir.parentFile
        }
        error("Fixture feature-flags.json not found")
    }
}
