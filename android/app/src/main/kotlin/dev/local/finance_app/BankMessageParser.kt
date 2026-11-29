package dev.local.finance_app

/** Conservative extraction for reviewed INR alerts. No original text leaves this parser. */
internal object BankMessageParser {
    data class Candidate(val amount: String, val income: Boolean)
    private val ignored = Regex("""\botp\b|one[ -]?time|password|verification|declined|failed|reversed|attempt|will be|scheduled|due on""", RegexOption.IGNORE_CASE)
    private const val NUMBER = """((?:\d{1,3}(?:,\d{2,3})+|\d+)(?:\.\d{1,2})?)(?![\d,.])"""
    private const val CURRENCY = """(?:INR|Rs\.?|₹)\s*"""
    private const val VERB = """\b(debited|credited|spent)\b"""
    private val after = Regex("""$VERB\s*(?:by\s+|with\s+|for\s+|of\s+|:\s*)?$CURRENCY$NUMBER""", RegexOption.IGNORE_CASE)
    private val before = Regex("""$CURRENCY$NUMBER\s+(?:(?:has been|was|is)\s+)?$VERB""", RegexOption.IGNORE_CASE)

    fun parse(body: String): Candidate? {
        if (ignored.containsMatchIn(body)) return null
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
