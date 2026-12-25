package dev.local.finance_app

import java.security.MessageDigest

/** Identifies redeliveries without keeping their text or Android keys. */
internal object CaptureRepeat {
    const val MAX_MARKS = 300

    private const val REFRESH_MS = 30_000L

    data class Decision(
        val marks: List<String>,
        val possibleDuplicate: Boolean = false,
        val keep: Boolean = true,
    )

    fun notification(marks: List<String>, key: String, at: Long, text: String): Decision? {
        if (at <= 0) return Decision(marks)
        val delivery = mark("notification", key, at.toString(), text)
        if (delivery in marks) return null
        val content = mark("notification content", key, text)
        val previous = marks.lastOrNull { it.substringBefore(':') == content }
        val previousAt = previous?.substringAfter(':', "")?.toLongOrNull()
        val latestAt = maxOf(previousAt ?: at, at)
        return Decision(
            (marks.filterNot { it == previous } + delivery + "$content:$latestAt").takeLast(MAX_MARKS),
            possibleDuplicate = previous != null,
            keep = previousAt == null || kotlin.math.abs(at - previousAt) > REFRESH_MS,
        )
    }

    fun sms(marks: List<String>, sender: String, at: Long?, text: String): Decision? {
        if (at == null || at <= 0) return Decision(marks)
        val delivery = mark("sms", sender, at.toString(), text)
        if (delivery in marks) return null
        return Decision((marks + delivery).takeLast(MAX_MARKS))
    }

    private fun mark(vararg fields: String): String {
        val framed = fields.joinToString("") { "${it.length}:$it" }
        return MessageDigest.getInstance("SHA-256")
            .digest(framed.toByteArray())
            .take(16)
            .joinToString("") { "%02x".format(it) }
    }
}
