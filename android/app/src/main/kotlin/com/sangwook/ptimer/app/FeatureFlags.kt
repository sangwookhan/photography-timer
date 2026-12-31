// Copyright © 2026 Sangwook Han
// SPDX-License-Identifier: Apache-2.0

package com.sangwook.ptimer.app

import com.sangwook.ptimer.BuildConfig

/**
 * Feature flags. A feature still in development lives on the main branch
 * and stays out of every release build behind its flag until it is complete:
 * a flag is on in debug builds and off in release builds. Product code reads
 * flags only here. To add a flag, add one line here and its value to every
 * build type in `build.gradle.kts`; nothing else decides what a build provides.
 */
object FeatureFlags {
    /**
     * Feature flag for the whole shooting record capability (SESSION-AVAIL).
     * Android has not implemented the capability yet; every part added later
     * goes behind this flag from its first build (FLAG-005, FLAG-007).
     */
    const val shootingRecord: Boolean = BuildConfig.FEATURE_SHOOTING_RECORD
}
