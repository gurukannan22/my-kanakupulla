package dev.local.finance_app

import org.json.JSONArray
import org.json.JSONObject
import org.json.JSONException
import kotlin.math.abs

internal data class RecentPrompt(
    val paise: Long,
    val at: Long,
    val id: Int,
    val senders: Set<String>,
    val answered: Boolean = false,
    val key: String? = null,
)

internal object PromptRepeat {
    private const val SAME_PAYMENT_MS = 5 * 60 * 1000L
    private const val SAME_MAIL_MS = 30 * 60 * 1000L
    private const val MAX_PROMPTS = 20

    fun match(history: List<RecentPrompt>, paise: Long, at: Long, source: String, sender: String): RecentPrompt? {
        val window = if (source == "mail") SAME_MAIL_MS else SAME_PAYMENT_MS
        return history.firstOrNull {
            it.paise == paise && abs(at - it.at) <= window &&
                sender !in it.senders && source !in it.senders
        }
    }

    fun remember(history: List<RecentPrompt>, prompt: RecentPrompt): List<RecentPrompt> =
        if (history.any { it.id == prompt.id }) {
            history.map { if (it.id == prompt.id) prompt else it }
        } else {
            (history + prompt).takeLast(MAX_PROMPTS)
        }

    fun answer(history: List<RecentPrompt>, id: Int, answered: Boolean): List<RecentPrompt> =
        history.map { if (it.id == id) it.copy(answered = answered) else it }

    fun encode(history: List<RecentPrompt>): String = JSONArray(history.map {
        JSONObject().put("paise", it.paise).put("at", it.at).put("id", it.id)
            .put("senders", JSONArray(it.senders.toList())).put("answered", it.answered)
            .put("key", it.key)
    }).toString()

    fun decode(saved: String?, legacy: Map<String, *>): List<RecentPrompt> {
        if (saved == null) {
            val id = legacy["id"] as? Int ?: return emptyList()
            if (id == 0) return emptyList()
            return listOf(RecentPrompt(
                legacy["paise"] as? Long ?: -1,
                legacy["at"] as? Long ?: 0,
                id,
                (legacy["sources"] as? Set<*>)?.filterIsInstance<String>()?.toSet().orEmpty(),
                legacy["answered"] == true,
            ))
        }
        val array = try {
            JSONArray(saved)
        } catch (_: JSONException) {
            return emptyList()
        }
        return (maxOf(0, array.length() - MAX_PROMPTS) until array.length()).mapNotNull { i ->
            val row = array.optJSONObject(i) ?: return@mapNotNull null
            val id = row.optInt("id")
            if (id == 0) return@mapNotNull null
            val senders = row.optJSONArray("senders") ?: JSONArray()
            RecentPrompt(
                row.optLong("paise", -1), row.optLong("at"), id,
                (0 until senders.length()).mapNotNull { senders.opt(it) as? String }.toSet(),
                row.optBoolean("answered"),
                row.opt("key") as? String,
            )
        }
    }
}
