package dev.local.finance_app

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class CaptureHintsTest {
    private val hints = CaptureHints(
        payees = listOf(
            "saravana bhavan" to "Food",
            "teastall@okaxis" to "Snacks",
            "hdfc bank" to "Fees",
        ),
        words = listOf("bhavan" to "Dining out", "ola" to "Transport"),
        top = listOf("Groceries", "Food", "Fuel"),
    )

    @Test
    fun namesTheCategoryOfAKnownPayee() {
        assertEquals("Food", hints.suggest("Sent Rs.250.00 From HDFC Bank A/C *1234 To SARAVANA BHAVAN On 05/12/26"))
        assertEquals("Food", hints.suggest("INR 250 debited; Saravana Bhavan credited. UPI:434512345678"))
        assertEquals("Snacks", hints.suggest("Rs 20 paid to teastall@okaxis."))
        assertNull(hints.suggest("Rs 20 paid to myteastall@okaxis"))
    }

    @Test
    fun theOwnersBankIsNotThePayee() {
        assertNull(hints.suggest("Sent Rs.250.00 From HDFC Bank A/C *1234 To RAVI"))
    }

    @Test
    fun fallsBackToWholeMerchantWords() {
        assertEquals("Dining out", hints.suggest("₹90 paid to Anand Bhavan"))
        assertNull(hints.suggest("₹90 paid to Colaba Stores"))
    }

    @Test
    fun offersThreeChoicesWithTheBestFirst() {
        assertEquals(listOf("Food", "Groceries", "Fuel"), hints.choices("₹90 paid to Saravana Bhavan"))
        assertEquals(listOf("Groceries", "Food", "Fuel"), hints.choices("₹90 paid to Ravi"))
        assertEquals(emptyList<String>(), CaptureHints().choices("₹90 paid to Ravi"))
    }
}
