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

    /**
     * The phrase cut before every time but the first. Drawn piece by piece, a
     * range such as `02:00 (120s)-16:40 (1000s)` breaks only after its `-`.
     */
    val unbrokenPieces: List<ExposureTimePhrase>
        get() = parts.fold(emptyList<List<Part>>()) { pieces, part ->
            val current = pieces.lastOrNull()
            if (current == null || part is Part.Time && current.any { it is Part.Time }) {
                pieces.plusElement(listOf(part))
            } else {
                pieces.dropLast(1).plusElement(current + part)
            }
        }.map { ExposureTimePhrase(it) }

    /** The same characters without styling. */
    val plainText: String
        get() = parts.joinToString("") { part ->
            when (part) {
                is Part.Words -> part.text
                is Part.Time -> part.notation.fullText
            }
        }

    companion object {
        /** Puts the time in place of `%1$s` in a translated [sentence]. */
        fun inSentence(sentence: String, notation: ExposureTimeNotation): ExposureTimePhrase =
            ExposureTimePhrase(
                listOf(
                    Part.Words(sentence.substringBefore(PLACEHOLDER)),
                    Part.Time(notation),
                    Part.Words(sentence.substringAfter(PLACEHOLDER, "")),
                ).filterNot { it is Part.Words && it.text.isEmpty() },
            )

        private const val PLACEHOLDER = "%1\$s"
    }
}
