package dev.local.finance_app

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject

/**
 * Names the likely category of a payment without starting Flutter, from what
 * the app last shared: known payees, merchant words and the categories used
 * most. The payment is still parsed and saved by the app.
 */
internal data class CaptureHints(
    val payees: List<Pair<String, String>> = emptyList(),
    val words: List<Pair<String, String>> = emptyList(),
    val top: List<String> = emptyList(),
) {
    /** The category of a payee or merchant word in [text], or null. */
    fun suggest(text: String): String? {
        val raw = text.lowercase()
        val plain = " " + raw.replace(NOT_WORD, " ").trim() + " "
        return payees.firstOrNull { (key, _) ->
            if ('@' in key) {
                raw.split(VPA_EDGE).any { it.trim('.') == key }
            } else {
                // A name counts only where a payee stands, so a record titled
                // "HDFC Bank" does not match every bank message.
                PAYEE_BEFORE.any { " $it $key " in plain } || " $key credited " in plain
            }
        }?.second ?: words.firstOrNull { (word, _) -> " $word " in plain }?.second
    }

    /** Up to three categories to offer, the suggested one first. */
    fun choices(text: String): List<String> =
        (listOfNotNull(suggest(text)) + top).distinct().take(MAX_CHOICES)

    companion object {
        const val MAX_CHOICES = 3
        private const val PREFS = "kanakupulla.capture.hints"
        private const val KEY = "hints"
        private val NOT_WORD = Regex("[^a-z0-9]+")
        private val VPA_EDGE = Regex("[^a-z0-9.@_-]+")
        private val PAYEE_BEFORE = listOf("to", "at", "towards")

        fun load(context: Context): CaptureHints = try {
            val json = JSONObject(prefs(context).getString(KEY, null) ?: "{}")
            CaptureHints(
                pairs(json.optJSONArray("payees")),
                pairs(json.optJSONArray("words")),
                json.optJSONArray("top")?.let { a -> (0 until a.length()).map(a::getString) }
                    ?: emptyList(),
            )
        } catch (_: Exception) {
            CaptureHints()
        }

        /** Keeps [value], a map from Dart, or clears it when capture is off. */
        fun save(context: Context, value: Any?) {
            val map = value as? Map<*, *>
            if (map == null || !PendingCaptureStore.isEnabled(context)) return clear(context)
            prefs(context).edit().putString(KEY, JSONObject(map).toString()).apply()
        }

        fun clear(context: Context) = prefs(context).edit().clear().apply()

        private fun prefs(context: Context) =
            context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

        private fun pairs(array: JSONArray?): List<Pair<String, String>> {
            if (array == null) return emptyList()
            return (0 until array.length()).map { i ->
                array.getJSONArray(i).let { it.getString(0) to it.getString(1) }
            }
        }
    }
}
