// Copyright © 2026 Sangwook Han
// SPDX-License-Identifier: Apache-2.0

package com.sangwook.ptimer.app.ui

import android.content.Context
import android.text.format.DateFormat
import java.time.Instant
import java.time.ZoneId
import java.time.chrono.IsoChronology
import java.time.format.DateTimeFormatter
import java.time.format.DateTimeFormatterBuilder
import java.time.format.FormatStyle
import java.util.Locale

/**
 * The clock time to the second, in [locale]'s own order, for a 12- or 24-hour
 * clock (L10N-013). Korean's own 24-hour pattern is in words (`15시 4분 5초`);
 * it reads `15:04:05` here, like the 12-hour `오후 3:04:05`.
 */
internal fun clockTimePattern(locale: Locale, is24Hour: Boolean): String = when {
    !is24Hour -> DateFormat.getBestDateTimePattern(locale, "hms")
    locale.language == "ko" -> "HH:mm:ss"
    else -> DateFormat.getBestDateTimePattern(locale, "Hms")
}

/** [locale]'s medium date and time, with only the time part following the hour setting. */
internal fun dateAndClockTimeFormatter(locale: Locale, is24Hour: Boolean): DateTimeFormatter {
    fun medium(date: FormatStyle?) =
        DateTimeFormatterBuilder.getLocalizedDateTimePattern(date, FormatStyle.MEDIUM, IsoChronology.INSTANCE, locale)
    val pattern = medium(FormatStyle.MEDIUM).replace(medium(null), clockTimePattern(locale, is24Hour))
    return DateTimeFormatter.ofPattern(pattern, locale).withZone(ZoneId.systemDefault())
}

/** [instant] as a clock time; reads the language, hour setting and time zone at every call. */
internal fun clockTimeText(context: Context, instant: Instant): String {
    val locale = context.resources.configuration.locales[0]
    return DateTimeFormatter.ofPattern(clockTimePattern(locale, DateFormat.is24HourFormat(context)), locale)
        .withZone(ZoneId.systemDefault())
        .format(instant)
}
