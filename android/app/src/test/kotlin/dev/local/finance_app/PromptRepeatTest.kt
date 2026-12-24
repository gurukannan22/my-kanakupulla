package dev.local.finance_app

import org.junit.Assert.assertEquals
import org.junit.Test

class PromptRepeatTest {
    private val minute = 60_000L
    private val shown = LastPrompt(25000, 0, 7, setOf("notification"), answered = false)

    @Test
    fun theBankSmsUpdatesTheAppsPrompt() {
        assertEquals(PromptRepeat.SAME, PromptRepeat.of(shown, 25000, minute, "sms"))
        assertEquals(PromptRepeat.SAME, PromptRepeat.of(shown, 25000, 20 * minute, "mail"))
    }

    @Test
    fun anAnsweredPaymentIsNotAskedAgain() {
        val answered = shown.copy(answered = true)
        assertEquals(PromptRepeat.ANSWERED, PromptRepeat.of(answered, 25000, minute, "sms"))
    }

    @Test
    fun aSecondPaymentGetsItsOwnPrompt() {
        assertEquals(PromptRepeat.NEW, PromptRepeat.of(null, 25000, 0, "sms"))
        assertEquals(PromptRepeat.NEW, PromptRepeat.of(shown, 9000, minute, "sms"))
        assertEquals(PromptRepeat.NEW, PromptRepeat.of(shown, 25000, 6 * minute, "sms"))
        assertEquals(
            PromptRepeat.NEW,
            PromptRepeat.of(shown.copy(answered = true), 25000, minute, "notification"),
        )
    }
}
