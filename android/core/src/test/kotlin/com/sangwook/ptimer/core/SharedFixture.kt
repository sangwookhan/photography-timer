// Copyright © 2026 Sangwook Han
// SPDX-License-Identifier: Apache-2.0

package com.sangwook.ptimer.core

import java.io.File
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.jsonObject

/** Reads a cross-platform fixture from `shared/test-fixtures/`. */
object SharedFixture {
    fun load(name: String): JsonObject {
        var dir: File? = File(System.getProperty("user.dir")).absoluteFile
        while (dir != null) {
            val candidate = File(dir, "shared/test-fixtures/$name")
            if (candidate.exists()) return Json.parseToJsonElement(candidate.readText()).jsonObject
            dir = dir.parentFile
        }
        throw IllegalStateException("$name not found walking up from ${System.getProperty("user.dir")}")
    }
}
