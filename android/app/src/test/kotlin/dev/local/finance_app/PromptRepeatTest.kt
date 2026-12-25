package dev.local.finance_app

import org.junit.Assert.*
import org.junit.Test

class PromptRepeatTest {
    private val minute = 60_000L
    private val gpay = "notification:com.google.android.apps.nbu.paisa.user"
    private val hdfcApp = "notification:com.snapwork.hdfc"
    private val sms = "sms:HDFCBK"
    private val first = RecentPrompt(2000, minute, 7, setOf(gpay), key = "first")
    private val second = RecentPrompt(2000, 2 * minute, 8, setOf(gpay), key = "second")

    @Test
    fun bankAppJoinsGooglePayButGooglePayTwiceMakesTwoPrompts() {
        assertEquals(first, PromptRepeat.match(listOf(first), 2000, 2 * minute, "notification", hdfcApp))
        assertNull(PromptRepeat.match(listOf(first), 2000, 2 * minute, "notification", gpay))
    }

    @Test
    fun lateSmsJoinBothTeasInOrder() {
        checkLateSms(listOf(first, second), firstAnswered = false)
    }

    @Test
    fun lateSmsStillConsumeTheFirstSpotIfItWasAnswered() {
        val history = PromptRepeat.answer(listOf(first, second), first.id, true)
        checkLateSms(history, firstAnswered = true)
        assertEquals(listOf(first, second), PromptRepeat.answer(history, first.id, false))
    }

    private fun checkLateSms(history: List<RecentPrompt>, firstAnswered: Boolean) {
        val matchedFirst = PromptRepeat.match(history, 2000, 3 * minute, "sms", sms)!!
        assertEquals(first.id, matchedFirst.id)
        assertEquals(firstAnswered, matchedFirst.answered)
        val withFirstSms = PromptRepeat.remember(history, matchedFirst.copy(senders = matchedFirst.senders + sms))
        val matchedSecond = PromptRepeat.match(withFirstSms, 2000, 4 * minute, "sms", sms)!!
        assertEquals(second.id, matchedSecond.id)
        assertFalse(matchedSecond.answered)
        val withBoth = PromptRepeat.remember(
            withFirstSms, matchedSecond.copy(senders = matchedSecond.senders + sms),
        )
        assertEquals(2, withBoth.size)
        assertNull(PromptRepeat.match(withBoth, 2000, 4 * minute, "sms", sms))
        assertEquals(withBoth, PromptRepeat.decode(PromptRepeat.encode(withBoth), emptyMap<String, Any>()))
    }

    @Test
    fun amountAndTimeWindowStillApply() {
        assertNull(PromptRepeat.match(listOf(first), 9000, minute, "sms", sms))
        assertNull(PromptRepeat.match(listOf(first), 2000, 7 * minute, "sms", sms))
        assertEquals(first, PromptRepeat.match(listOf(first), 2000, 20 * minute, "mail", "mail:HDFC"))
    }

    @Test
    fun oldSavedPromptStillLoads() {
        val legacy = mapOf(
            "id" to first.id, "paise" to first.paise, "at" to first.at,
            "sources" to setOf("notification"), "answered" to true,
        )
        val loaded = PromptRepeat.decode(null, legacy).single()
        assertEquals(first.id, loaded.id)
        assertTrue(loaded.answered)
        assertEquals(loaded, PromptRepeat.match(listOf(loaded), 2000, 2 * minute, "sms", sms))
        assertNull(PromptRepeat.match(listOf(loaded), 2000, 2 * minute, "notification", gpay))
    }
}
