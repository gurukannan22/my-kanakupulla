package dev.local.finance_app

import java.time.LocalDate
import java.time.temporal.ChronoUnit

/** Words on the widgets that change with the day, while the app is closed. */
internal object WidgetText {
    /** Whole rupees with Indian commas, such as ₹1,48,200. */
    fun rupees(paise: Long): String {
        val digits = (paise / 100).toString()
        if (digits.length <= 3) return "₹$digits"
        val head = digits.dropLast(3)
        val groups = head.reversed().chunked(2).joinToString(",").reversed()
        return "₹$groups,${digits.takeLast(3)}"
    }

    fun dueIn(date: LocalDate, today: LocalDate): String {
        val days = ChronoUnit.DAYS.between(today, date)
        return when {
            days < -1 -> "${-days} days late"
            days == -1L -> "1 day late"
            days == 0L -> "Today"
            days == 1L -> "Tomorrow"
            else -> "In $days days"
        }
    }

    /** Days a month's money has to last, today included. */
    fun daysLeft(lastDay: LocalDate, today: LocalDate): Long =
        ChronoUnit.DAYS.between(today, lastDay) + 1

    fun perDay(leftPaise: Long, daysLeft: Long): String {
        val days = if (daysLeft == 1L) "today" else "a day for $daysLeft days"
        return "${rupees(leftPaise / daysLeft)} $days"
    }

    /** Rows that fit in [heightDp], or a few when the launcher doesn't say. */
    fun rowsFor(heightDp: Int): Int =
        if (heightDp <= 0) 3 else ((heightDp - 60) / 44).coerceIn(1, 8)
}
