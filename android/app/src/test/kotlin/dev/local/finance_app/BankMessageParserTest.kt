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
}
