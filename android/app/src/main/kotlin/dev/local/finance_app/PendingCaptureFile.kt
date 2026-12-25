package dev.local.finance_app

import org.json.JSONArray
import org.json.JSONObject
import org.json.JSONTokener

/** The waiting rows and the repeat history are saved together. */
internal data class PendingCaptureFile(
    val entries: JSONArray = JSONArray(),
    val marks: List<String> = emptyList(),
    val mailMarks: List<String> = emptyList(),
) {
    data class Appended(val file: PendingCaptureFile, val possibleDuplicate: Boolean?)

    fun append(
        key: String,
        source: String,
        sender: String,
        text: String,
        receivedAt: Long,
        notificationKey: String? = null,
        sourceAt: Long? = null,
    ): Appended? {
        if (text.isBlank()) return null
        val decision = when (source) {
            "notification" -> CaptureRepeat.notification(
                marks, requireNotNull(notificationKey), sourceAt ?: 0, text,
            )
            "sms" -> CaptureRepeat.sms(marks, sender, sourceAt, text)
            else -> CaptureRepeat.Decision(marks)
        } ?: return null
        if (!decision.keep) return Appended(copy(marks = decision.marks), null)
        val nextMailMarks = if (source == "mail") {
            MailRepeat.add(mailMarks, MailRepeat.mark(text, receivedAt)) ?: return null
        } else {
            mailMarks
        }
        val kept = JSONArray()
        for (i in maxOf(0, entries.length() - MAX_ENTRIES + 1) until entries.length()) {
            kept.put(entries.get(i))
        }
        kept.put(
            JSONObject()
                .put("key", key)
                .put("source", source)
                .put("sender", sender)
                .put("text", text.take(MAX_TEXT))
                .put("receivedAt", receivedAt)
                .put("possibleDuplicate", decision.possibleDuplicate),
        )
        return Appended(PendingCaptureFile(kept, decision.marks, nextMailMarks), decision.possibleDuplicate)
    }

    fun encode(): String = JSONObject()
        .put("entries", entries)
        .put("marks", JSONArray(marks))
        .put("mailMarks", JSONArray(mailMarks))
        .toString()

    fun messages(): List<Map<String, Any>> = (0 until entries.length()).mapNotNull { i ->
        val entry = entries.optJSONObject(i) ?: return@mapNotNull null
        mapOf(
            "key" to entry.optString("key"),
            "source" to entry.optString("source"),
            "sender" to entry.optString("sender"),
            "text" to entry.optString("text"),
            "receivedAt" to entry.optLong("receivedAt"),
            "possibleDuplicate" to entry.optBoolean("possibleDuplicate"),
        )
    }

    companion object {
        const val MAX_ENTRIES = 200
        private const val MAX_TEXT = 2000

        fun decode(text: String, legacyMailMarks: List<String> = emptyList()): PendingCaptureFile =
            when (val stored = JSONTokener(text).nextValue()) {
                is JSONArray -> PendingCaptureFile(stored, mailMarks = legacyMailMarks)
                is JSONObject -> PendingCaptureFile(
                    stored.optJSONArray("entries") ?: JSONArray(),
                    readMarks(stored.optJSONArray("marks"), CaptureRepeat.MAX_MARKS),
                    readMarks(stored.optJSONArray("mailMarks"), MailRepeat.MAX_MARKS),
                )
                else -> PendingCaptureFile(mailMarks = legacyMailMarks)
            }

        private fun readMarks(array: JSONArray?, limit: Int): List<String> {
            if (array == null) return emptyList()
            return (maxOf(0, array.length() - limit) until array.length()).mapNotNull {
                array.opt(it) as? String
            }
        }
    }
}
