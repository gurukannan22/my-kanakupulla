package dev.local.finance_app

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class BankMailTest {
    private val icici = "credit_cards\nTransaction alert for your ICICI Bank Credit Card\n" +
        "Dear Customer, Your ICICI Bank Credit Card XX9876 has been used for a transaction of " +
        "INR 20.00 on Dec 22, 2026 at 05:04:47. Info: UPI-612345678904-Tea cup. The Available " +
        "Credit Limit on your card is INR 1,19,571.00."

    @Test
    fun keepsBankSendersOnly() {
        assertTrue(CaptureAllowList.allowsMailSender("HDFC Bank InstaAlerts"))
        assertTrue(CaptureAllowList.allowsMailSender("SBI Card Transaction Alert"))
        assertTrue(CaptureAllowList.allowsMailSender("credit_cards"))
        assertTrue(CaptureAllowList.allowsMailSender("bankalerts@kotak.bank.in"))
        assertFalse(CaptureAllowList.allowsMailSender("credit_cards@icici.example.com"))
        assertFalse(CaptureAllowList.allowsMailSender("Offers from HDFC Bank"))
        assertFalse(CaptureAllowList.allowsMailSender("Ravi"))
        assertFalse(CaptureAllowList.allowsMailSender(null))
    }

    @Test
    fun keepsMoneyMailOnly() {
        assertTrue(PaymentPromptText.isMoneyMail(icici))
        assertEquals(2000L, PaymentPromptText.debitPaise(icici))
        val advice = "$icici Never share your OTP, URN, CVV or passwords with anyone."
        assertFalse(PaymentPromptText.isMoneyMail(advice))
        assertTrue(PaymentPromptText.isMoneyMail(PaymentPromptText.withoutAdvice(advice)))
        // Money received is kept, without a prompt.
        val received = "Rs.75.00 has been successfully credited to your account ending in 1234"
        assertTrue(PaymentPromptText.isMoneyMail(received))
        assertNull(PaymentPromptText.debitPaise(received))
        assertFalse(
            PaymentPromptText.isMoneyMail(
                PaymentPromptText.withoutAdvice(
                    "123456 is your OTP for a payment of Rs 500. Do not share it.",
                ),
            ),
        )
        assertFalse(PaymentPromptText.isMoneyMail("Your statement is ready"))
        assertFalse(PaymentPromptText.isMoneyMail("Rs 999 will be debited on 10 Dec"))
    }

    @Test
    fun aRepeatedNotificationIsReadOnce() {
        val day = 24 * 60 * 60 * 1000L
        val mark = MailRepeat.mark(icici, 1000L)
        val marks = MailRepeat.add(emptyList(), mark)!!
        assertNull(MailRepeat.add(marks, MailRepeat.mark(icici, 1000L)))
        // The same words at another time are a second payment.
        assertNotEquals(mark, MailRepeat.mark(icici, 2000L))
        val many = (1..MailRepeat.MAX_MARKS).fold(marks) { all, i -> MailRepeat.add(all, "m$i")!! }
        assertEquals(MailRepeat.MAX_MARKS, many.size)
        assertFalse(mark in many)

        assertEquals(5 * day - 60_000, MailRepeat.mailTime(5 * day - 60_000, 5 * day))
        assertEquals(5 * day, MailRepeat.mailTime(0, 5 * day))
        assertEquals(5 * day, MailRepeat.mailTime(5 * day + 1, 5 * day))
    }
}
