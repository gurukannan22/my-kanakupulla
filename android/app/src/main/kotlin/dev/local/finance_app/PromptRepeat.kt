package dev.local.finance_app

import kotlin.math.abs

/** The last payment prompted for, to show one prompt per payment. */
internal data class LastPrompt(
    val paise: Long,
    val at: Long,
    val id: Int,
    /** Where its messages came from: sms, notification or mail. */
    val sources: Set<String>,
    /** The owner chose a category, chose Later or swiped it away. */
    val answered: Boolean,
)

internal enum class PromptRepeat {
    /** A different payment: show a new prompt. */
    NEW,

    /** Another message for the prompt on screen: update it. */
    SAME,

    /** Another message for a prompt the owner already answered: stay quiet. */
    ANSWERED;

    companion object {
        private const val SAME_PAYMENT_MS = 5 * 60 * 1000L
        private const val SAME_MAIL_MS = 30 * 60 * 1000L

        /**
         * The bank SMS and the app notification for one payment carry the same
         * amount within five minutes. Bank mail arrives later, so it gets thirty.
         */
        fun of(last: LastPrompt?, paise: Long, at: Long, source: String): PromptRepeat {
            val window = if (source == "mail") SAME_MAIL_MS else SAME_PAYMENT_MS
            return when {
                last == null || last.paise != paise || abs(at - last.at) > window -> NEW
                !last.answered -> SAME
                // The same source again after an answer is a second payment.
                source in last.sources -> NEW
                else -> ANSWERED
            }
        }
    }
}
