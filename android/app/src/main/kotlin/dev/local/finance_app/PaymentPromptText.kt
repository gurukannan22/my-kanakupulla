package dev.local.finance_app

/**
 * Decides, without Flutter, whether a kept message looks like money leaving
 * an account and so deserves a prompt. Dart still parses every message; this
 * only keeps OTPs, credits and offers from raising a notification.
 */
internal object PaymentPromptText {
    private val amount = Regex(
        """(?:rs\.?|inr|₹)\s*([0-9][0-9,]*(?:\.[0-9]{1,2})?)""",
        RegexOption.IGNORE_CASE,
    )
    private val debit = Regex(
        """\b(debited|sent|paid|spent|withdrawn|purchase|transferred|payment of|used for a transaction of|standing instruction has been processed)\b""",
        RegexOption.IGNORE_CASE,
    )
    private val skip = Regex(
        """\b(otp|one[- ]time password|verification code|request(?:ed|s)? (?:money|rs|inr|₹)|cashback offer|will be debited|due on)\b""",
        RegexOption.IGNORE_CASE,
    )
    // Money moved into UPI Lite is a transfer, not spending.
    private val liteTopUp = Regex(
        """\b(top[ -]?up|topped up|added|loaded|load money|add money)\b""",
        RegexOption.IGNORE_CASE,
    )
    private val lite = Regex("""\bupi[ -]?lite\b""", RegexOption.IGNORE_CASE)
    private val credit = Regex("""\b(credited|received)\b""", RegexOption.IGNORE_CASE)

    // Advice at the end of a mail is not a sign that it carries an OTP.
    private val advice = Regex(
        """\b(?:never|do not|don't)\s+share\b[^.]*\.?""",
        RegexOption.IGNORE_CASE,
    )

    /** Mail text without its closing advice. */
    fun withoutAdvice(text: String): String = text.replace(advice, "")

    /**
     * Whether a bank's mail may be about money paid or received, so it is kept
     * for Dart to read. Offers, statements and OTPs are dropped here or there.
     */
    fun isMoneyMail(text: String): Boolean =
        !skip.containsMatchIn(text) &&
            amount.containsMatchIn(text) &&
            (debit.containsMatchIn(text) || credit.containsMatchIn(text))

    /** The paid amount in paise, or null when no prompt should show. */
    fun debitPaise(text: String): Long? {
        if (skip.containsMatchIn(text)) return null
        if (lite.containsMatchIn(text) && liteTopUp.containsMatchIn(text)) return null
        val debitAt = debit.find(text)?.range?.first ?: return null
        // "Credited ... from a/c debited" style texts read as credits first.
        val creditAt = credit.find(text)?.range?.first
        if (creditAt != null && creditAt < debitAt) return null
        val match = amount.find(text) ?: return null
        val rupees = match.groupValues[1].replace(",", "")
        val value = rupees.toBigDecimalOrNull() ?: return null
        val paise = value.movePointRight(2).toLong()
        return paise.takeIf { it > 0 }
    }

    /** Indian grouping: 125000 paise -> "₹1,250", 12550 -> "₹125.50". */
    fun rupees(paise: Long): String {
        val whole = paise / 100
        val fraction = paise % 100
        val digits = whole.toString()
        val grouped = if (digits.length <= 3) {
            digits
        } else {
            val head = digits.dropLast(3)
            head.reversed().chunked(2).joinToString(",").reversed() + "," + digits.takeLast(3)
        }
        return if (fraction == 0L) "₹$grouped" else "₹$grouped.%02d".format(fraction)
    }
}
