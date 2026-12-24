package dev.local.finance_app

import java.security.MessageDigest

/**
 * A mail app shows the same notification again after a sync, a restart or a
 * new mail in the conversation. Some bank mail has no reference to tell a
 * repeat from a second payment, so marks of the last mails are kept.
 */
internal object MailRepeat {
    private const val DAY_MS = 24 * 60 * 60 * 1000L
    const val MAX_MARKS = 300

    /** When the mail came, if the notification says so, else when it was shown. */
    fun mailTime(notificationWhen: Long, postedAt: Long): Long =
        if (notificationWhen in (postedAt - DAY_MS)..postedAt) notificationWhen else postedAt

    /** A one-way mark, so no mail text is kept. */
    fun mark(text: String, at: Long): String =
        MessageDigest.getInstance("SHA-256")
            .digest("$at\n$text".toByteArray())
            .take(12)
            .joinToString("") { "%02x".format(it) }

    /** [marks] with [mark] added, oldest dropped, or null when it is a repeat. */
    fun add(marks: List<String>, mark: String): List<String>? =
        if (mark in marks) null else (marks + mark).takeLast(MAX_MARKS)
}
