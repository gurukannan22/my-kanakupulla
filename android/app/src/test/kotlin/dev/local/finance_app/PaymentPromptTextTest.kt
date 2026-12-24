package dev.local.finance_app

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class PaymentPromptTextTest {
    @Test
    fun promptsForDebits() {
        assertEquals(
            25000L,
            PaymentPromptText.debitPaise(
                "Sent Rs.250.00 From HDFC Bank A/C *1234 To SARAVANA BHAVAN On 05/12/26 Ref 434512345678",
            ),
        )
        assertEquals(9000L, PaymentPromptText.debitPaise("₹90 paid to Tea Stall"))
        assertEquals(
            125050L,
            PaymentPromptText.debitPaise("INR 1,250.50 debited from A/c XX1234 for UPI txn"),
        )
    }

    @Test
    fun skipsOtpsCreditsAndReminders() {
        assertNull(PaymentPromptText.debitPaise("123456 is your OTP for a payment of Rs 500"))
        assertNull(PaymentPromptText.debitPaise("Rs 500 credited to A/c XX1234 from RAVI; sent via UPI"))
        assertNull(PaymentPromptText.debitPaise("Rs 1,999 will be debited on 10 Dec for your plan"))
        assertNull(PaymentPromptText.debitPaise("Ravi requested money: Rs 200 sent to you?"))
        assertNull(PaymentPromptText.debitPaise("Your statement is ready"))
        assertNull(PaymentPromptText.debitPaise("Paid. Thank you"))
        assertNull(
            PaymentPromptText.debitPaise("Rs.500.00 debited from A/c XX1234 to add money to UPI Lite"),
        )
        assertEquals(5000L, PaymentPromptText.debitPaise("₹50 paid to Tea Stall via UPI Lite"))
    }

    @Test
    fun formatsRupeesWithIndianGrouping() {
        assertEquals("₹90", PaymentPromptText.rupees(9000))
        assertEquals("₹125.50", PaymentPromptText.rupees(12550))
        assertEquals("₹1,250", PaymentPromptText.rupees(125000))
        assertEquals("₹12,34,567.05", PaymentPromptText.rupees(123456705))
    }
}
