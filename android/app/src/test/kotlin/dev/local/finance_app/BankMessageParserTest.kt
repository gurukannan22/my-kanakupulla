package dev.local.finance_app

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class BankMessageParserTest {
    @Test fun selectsPaymentAmountNextToDirection() {
        assertEquals(BankMessageParser.Candidate("125.50", false),
            BankMessageParser.parse("Balance INR 5000. Card debited by Rs.125.50 at Cafe"))
        assertEquals(BankMessageParser.Candidate("1,25,000", true),
            BankMessageParser.parse("INR 1,25,000 was credited to your account"))
    }

    @Test fun ignoresCredentialsFailuresAndFutureCharges() {
        for (prefix in listOf("OTP 1234", "Your payment failed", "Tomorrow you will be")) {
            assertNull(BankMessageParser.parse("$prefix debited INR 25"))
        }
        assertNull(BankMessageParser.parse("INR 100 balance remaining"))
    }

    private val outgoing = """
        Sent Rs.125.50
        From HDFC Bank A/C *1234
        To EXAMPLE SHOP
        On 25/11/26
        Ref 111122223333
        Not You?
        Call for help
    """.trimIndent()
    private val incoming = "Credit Alert! Rs.575.25 credited to HDFC Bank A/c XX5678 on 25-11-26 from VPA sample@upi (UPI 222233334444)"

    @Test fun recognizesBothHdfcDirectionsAndExtractsOnlyEvidenceFields() {
        assertEquals(
            BankMessageParser.Candidate("125.50", false, "1234", "25/11/26", "111122223333"),
            BankMessageParser.parse(outgoing.replace("\n", "\r\n"), "JX-HDFCBK-T"),
        )
        assertEquals(
            BankMessageParser.Candidate("575.25", true, "5678", "25-11-26", "222233334444"),
            BankMessageParser.parse(incoming, "VM-HDFCBK-S"),
        )
    }

    @Test fun statusWordsInHdfcPayeeOrVpaDoNotDiscardCompletedTransactions() {
        assertEquals(
            BankMessageParser.Candidate("125.50", false, "1234", "25/11/26", "111122223333"),
            BankMessageParser.parse(outgoing.replace("EXAMPLE SHOP", "Verification Services"), "JX-HDFCBK-T"),
        )
        assertEquals(
            BankMessageParser.Candidate("575.25", true, "5678", "25-11-26", "222233334444"),
            BankMessageParser.parse(incoming.replace("sample@upi", "failedstudio@upi"), "VM-HDFCBK-S"),
        )
        assertNull(BankMessageParser.parse("$outgoing\nPayment failed", "JX-HDFCBK-T"))
        assertNull(BankMessageParser.parse("OTP 6412. INR 500 credited", "VM-HDFCBK-S"))
    }

    @Test fun ignoresBalanceRemindersAndRejectsAmbiguousHdfcDebits() {
        assertNull(BankMessageParser.parse(outgoing, "unknown"))
        assertNull(BankMessageParser.parse(outgoing.replace("Ref ", "Failed Ref "), "JX-HDFCBK-T"))
        assertNull(BankMessageParser.parse(outgoing.replace("*1234", "1234"), "JX-HDFCBK-T"))
        assertNull(BankMessageParser.parse("Available Bal in HDFC Bank A/c XX1234 as on yesterday:25-NOV-26 is INR 999.99.", "VM-HDFCBK-S"))
        assertEquals(BankMessageParser.Candidate("575.25", true), BankMessageParser.parse(incoming, "unknown"))
    }
}
