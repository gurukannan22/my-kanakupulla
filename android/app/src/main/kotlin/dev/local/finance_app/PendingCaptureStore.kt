package dev.local.finance_app

import android.content.Context
import android.util.AtomicFile
import org.json.JSONArray
import java.io.File
import java.io.IOException
import java.util.UUID

/**
 * Allow-listed payment messages waiting for the Flutter app to open.
 *
 * Receivers append here, without starting a Flutter engine; Dart drains the
 * file on start and resume through `kanakupulla/capture`. The file lives in
 * no-backup storage, keeps at most [PendingCaptureFile.MAX_ENTRIES] messages and is only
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
    private val lock = Any()

    fun isEnabled(context: Context): Boolean =
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getBoolean(KEY_ENABLED, false)

    /** Bank mail is a separate choice, off until the owner turns it on. */
    fun isMailEnabled(context: Context): Boolean =
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getBoolean(KEY_MAIL, false)

    fun setMailEnabled(context: Context, enabled: Boolean) = synchronized(lock) {
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .edit().putBoolean(KEY_MAIL, enabled).apply()
    }

    fun setEnabled(context: Context, enabled: Boolean) = synchronized(lock) {
        val settings = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .edit().putBoolean(KEY_ENABLED, enabled)
        if (!enabled) {
            settings.remove(KEY_MAIL_MARKS)
            file(context).delete()
            choices(context).edit().clear().apply()
            CaptureHints.clear(context)
        }
        settings.commit()
        Unit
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

    data class Appended(val key: String, val possibleDuplicate: Boolean)

    /** Checks for a repeat and saves the message and history under one lock. */
    fun append(
        context: Context,
        source: String,
        sender: String,
        text: String,
        receivedAt: Long,
        notificationKey: String? = null,
        sourceAt: Long? = null,
    ): Appended? = synchronized(lock) {
        if (!isEnabled(context)) return null
        if (source == "mail" && !isMailEnabled(context)) return null
        val key = UUID.randomUUID().toString()
        val (updated, possibleDuplicate) = read(context).append(
            key, source, sender, text, receivedAt, notificationKey, sourceAt,
        ) ?: return null
        if (!write(context, updated)) return null
        Appended(key, possibleDuplicate ?: return null)
    }

    /** Returns the waiting messages and leaves their repeat marks on disk. */
    fun drain(context: Context): List<Map<String, Any>> = synchronized(lock) {
        val stored = read(context)
        if (stored.entries.length() == 0 ||
            !write(context, stored.copy(entries = JSONArray()))
        ) return emptyList()
        stored.messages()
    }

    private fun file(context: Context) = AtomicFile(File(context.noBackupFilesDir, FILE_NAME))

    private fun read(context: Context): PendingCaptureFile {
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val legacyMailMarks = prefs.getString(KEY_MAIL_MARKS, null)
            ?.split(',')?.filter { it.isNotEmpty() } ?: emptyList()
        return try {
            PendingCaptureFile.decode(file(context).readFully().decodeToString(), legacyMailMarks)
        } catch (_: Exception) {
            PendingCaptureFile(mailMarks = legacyMailMarks)
        }
    }

    private fun write(context: Context, stored: PendingCaptureFile): Boolean {
        val file = file(context)
        val bytes = stored.encode().encodeToByteArray()
        val output = try {
            file.startWrite()
        } catch (_: IOException) {
            return false
        }
        return try {
            output.write(bytes)
            file.finishWrite(output)
            true
        } catch (_: IOException) {
            file.failWrite(output)
            false
        }
    }
}
