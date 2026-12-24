package dev.local.finance_app

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.util.UUID

/**
 * Allow-listed payment messages waiting for the Flutter app to open.
 *
 * Receivers append here, without starting a Flutter engine; Dart drains the
 * file on start and resume through `kanakupulla/capture`. The file lives in
 * no-backup storage, keeps at most [MAX_ENTRIES] messages and is only
 * written while the owner has turned capture on.
 */
internal object PendingCaptureStore {
    private const val PREFS = "kanakupulla.capture"
    private const val KEY_ENABLED = "enabled"
    private const val KEY_MAIL = "mail"
    private const val KEY_MAIL_MARKS = "mail_marks"
    private const val KEY_OVER_APPS = "over_apps"
    private const val CHOICES = "kanakupulla.capture.choices"
    private const val FILE_NAME = "pending_captures.json"
    const val MAX_ENTRIES = 200
    const val MAX_TEXT = 2000
    private val lock = Any()

    fun isEnabled(context: Context): Boolean =
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getBoolean(KEY_ENABLED, false)

    /** Bank mail is a separate choice, off until the owner turns it on. */
    fun isMailEnabled(context: Context): Boolean =
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getBoolean(KEY_MAIL, false)

    fun setMailEnabled(context: Context, enabled: Boolean) {
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .edit().putBoolean(KEY_MAIL, enabled).apply()
    }

    /** False when the mail app is showing a mail that was already read. */
    fun isNewMail(context: Context, text: String, at: Long): Boolean = synchronized(lock) {
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val marks = prefs.getString(KEY_MAIL_MARKS, null)
            ?.split(',')?.filter { it.isNotEmpty() } ?: emptyList()
        val next = MailRepeat.add(marks, MailRepeat.mark(text, at)) ?: return false
        prefs.edit().putString(KEY_MAIL_MARKS, next.joinToString(",")).commit()
        true
    }

    fun setEnabled(context: Context, enabled: Boolean) {
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .edit().putBoolean(KEY_ENABLED, enabled).apply()
        if (!enabled) {
            synchronized(lock) { file(context).delete() }
            choices(context).edit().clear().apply()
            CaptureHints.clear(context)
        }
    }

    /** A card over other apps is a separate choice, off until turned on. */
    fun isOverAppsEnabled(context: Context): Boolean =
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getBoolean(KEY_OVER_APPS, false)

    fun setOverAppsEnabled(context: Context, enabled: Boolean) {
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .edit().putBoolean(KEY_OVER_APPS, enabled).apply()
    }

    /** Keeps the category picked for the message [key]; null forgets it. */
    fun choose(context: Context, key: String, category: String?) {
        // Written at once: the process may end when the receiver returns.
        choices(context).edit().putString(key, category).commit()
    }

    /** Returns every picked category by message key, and forgets them. */
    fun takeChoices(context: Context): Map<String, String> {
        val picked = choices(context).all.mapNotNull { (key, value) ->
            (value as? String)?.let { key to it }
        }.toMap()
        if (picked.isNotEmpty()) choices(context).edit().clear().commit()
        return picked
    }

    private fun choices(context: Context) =
        context.getSharedPreferences(CHOICES, Context.MODE_PRIVATE)

    /**
     * Keeps one message. Returns its key, or null when capture is off or the
     * message was dropped as blank or an exact repeat.
     */
    fun append(
        context: Context,
        source: String,
        sender: String,
        text: String,
        receivedAt: Long,
    ): String? {
        if (!isEnabled(context) || text.isBlank()) return null
        val key = UUID.randomUUID().toString()
        synchronized(lock) {
            val entries = read(context)
            val entry = JSONObject()
                .put("key", key)
                .put("source", source)
                .put("sender", sender)
                .put("text", text.take(MAX_TEXT))
                .put("receivedAt", receivedAt)
            for (i in 0 until entries.length()) {
                val other = entries.getJSONObject(i)
                if (other.optString("source") == source &&
                    other.optString("sender") == sender &&
                    other.optString("text") == entry.getString("text")
                ) return null
            }
            entries.put(entry)
            val kept = JSONArray()
            val start = maxOf(0, entries.length() - MAX_ENTRIES)
            for (i in start until entries.length()) kept.put(entries.get(i))
            write(context, kept)
        }
        return key
    }

    /** Returns every waiting message and clears the file. */
    fun drain(context: Context): List<Map<String, Any>> = synchronized(lock) {
        val entries = read(context)
        file(context).delete()
        (0 until entries.length()).map { i ->
            val e = entries.getJSONObject(i)
            mapOf(
                "key" to e.optString("key"),
                "source" to e.optString("source"),
                "sender" to e.optString("sender"),
                "text" to e.optString("text"),
                "receivedAt" to e.optLong("receivedAt"),
            )
        }
    }

    private fun file(context: Context) = File(context.noBackupFilesDir, FILE_NAME)

    private fun read(context: Context): JSONArray {
        val f = file(context)
        if (!f.exists()) return JSONArray()
        return try {
            JSONArray(f.readText())
        } catch (_: Exception) {
            JSONArray()
        }
    }

    private fun write(context: Context, entries: JSONArray) {
        val f = file(context)
        val tmp = File(f.parentFile, "$FILE_NAME.tmp")
        tmp.writeText(entries.toString())
        if (!tmp.renameTo(f)) {
            f.writeText(entries.toString())
            tmp.delete()
        }
    }
}
