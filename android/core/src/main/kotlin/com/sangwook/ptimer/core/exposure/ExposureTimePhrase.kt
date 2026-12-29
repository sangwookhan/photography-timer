// Copyright © 2026 Sangwook Han
// SPDX-License-Identifier: Apache-2.0

package com.sangwook.ptimer.core.exposure

/**
 * A sentence or a table cell that may hold exposure times. The times stay
 * separate from the words, so a surface can style and translate each part
 * without searching the text.
 */
data class ExposureTimePhrase(val parts: List<Part>) {
    constructor(vararg parts: Part) : this(parts.toList())
    constructor(words: String) : this(Part.Words(words))
    constructor(notation: ExposureTimeNotation) : this(Part.Time(notation))

    sealed interface Part {
        data class Words(val text: String) : Part
        data class Time(val notation: ExposureTimeNotation) : Part
    }

    /** The same characters without styling. */
    val plainText: String
        get() = parts.joinToString("") { part ->
            when (part) {
                is Part.Words -> part.text
                is Part.Time -> part.notation.fullText
            }
        }
}
