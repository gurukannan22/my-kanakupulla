package dev.local.finance_app

/** Conservative extraction for reviewed INR alerts. No original text leaves this parser. */
internal object BankMessageParser {
    data class Candidate(
        val amount: String,
        val income: Boolean,
        val lastFour: String? = null,
        val bankDate: String? = null,
        val reference: String? = null,
    )
    private val ignored = Regex("""\botp\b|one[ -]?time|password|verification|declined|failed|reversed|attempt|will be|scheduled|due on""", RegexOption.IGNORE_CASE)
    private const val NUMBER = """((?:\d{1,3}(?:,\d{2,3})+|\d+)(?:\.\d{1,2})?)(?![\d,.])"""
    private const val CURRENCY = """(?:INR|Rs\.?|₹)\s*"""
    private const val VERB = """\b(debited|credited|spent)\b"""
    private val after = Regex("""$VERB\s*(?:by\s+|with\s+|for\s+|of\s+|:\s*)?$CURRENCY$NUMBER""", RegexOption.IGNORE_CASE)
    private val before = Regex("""$CURRENCY$NUMBER\s+(?:(?:has been|was|is)\s+)?$VERB""", RegexOption.IGNORE_CASE)

    private val hdfcSender = Regex("""^(?:[A-Z]{2}-)?HDFCBK(?:-[A-Z])?$""", RegexOption.IGNORE_CASE)
    private val hdfcSent = Regex(
        """^Sent[ \t]+$CURRENCY$NUMBER[ \t]*\r?\nFrom[ \t]+HDFC Bank[ \t]+A/C[ \t]+(?:\*+|X+)(\d{4})[ \t]*\r?\nTo[ \t]+[^\r\n]+\r?\nOn[ \t]+(\d{2}/\d{2}/\d{2,4})[ \t]*\r?\nRef[ \t]+(\d{8,24})(?=[ \t]*(?:\r?\n|$))""",
        RegexOption.IGNORE_CASE,
    )
    private val hdfcCredit = Regex(
        """^Credit Alert![ \t]*$CURRENCY$NUMBER[ \t]+credited to HDFC Bank[ \t]+A/c[ \t]+(?:\*+|X+)(\d{4})[ \t]+on[ \t]+(\d{2}-\d{2}-\d{2,4})[ \t]+from[ \t]+VPA[ \t]+[^\s]+[ \t]+\(UPI[ \t]+(\d{8,24})\)(?:[ \t\r\n]*[.]?)?$""",
        RegexOption.IGNORE_CASE,
    )

    fun parse(body: String, sender: String? = null): Candidate? {
        val message = body.trim()
        if (sender != null && hdfcSender.matches(sender.trim())) {
            for ((pattern, income) in listOf(hdfcSent to false, hdfcCredit to true)) {
                val alert = pattern.find(message) ?: continue
                // The strict template already identifies the payee/VPA.
                // Those fields are not part of any trailing status message.
                if (ignored.containsMatchIn(message.substring(alert.range.last + 1))) return null
                val (amount, lastFour, date, reference) = alert.destructured
                return Candidate(amount, income, lastFour, date, reference)
            }
            // Other HDFC formats retain generic review support, with no bank
            // routing metadata attached.
        }
        if (ignored.containsMatchIn(message)) return null
        val forward = after.find(body)
        val backward = before.find(body)
        if (forward != null && backward != null) return null
        val (direction, amount) = when {
            forward != null -> forward.groupValues[1] to forward.groupValues[2]
            backward != null -> backward.groupValues[2] to backward.groupValues[1]
            else -> return null
        }
        return Candidate(amount, direction.equals("credited", ignoreCase = true))
    }
}
