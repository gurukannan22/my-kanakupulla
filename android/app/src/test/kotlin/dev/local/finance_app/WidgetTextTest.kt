package dev.local.finance_app

import java.time.LocalDate
import org.junit.Assert.assertEquals
import org.junit.Test

class WidgetTextTest {
    private val today = LocalDate.of(2026, 12, 25)

    @Test
    fun rupeesUseIndianCommas() {
        assertEquals("₹0", WidgetText.rupees(0))
        assertEquals("₹999", WidgetText.rupees(99_950))
        assertEquals("₹1,000", WidgetText.rupees(100_000))
        assertEquals("₹1,48,200", WidgetText.rupees(14_820_000))
        assertEquals("₹12,34,56,789", WidgetText.rupees(12_345_678_900))
    }

    @Test
    fun dueDaysReadNaturally() {
        assertEquals("2 days late", WidgetText.dueIn(today.minusDays(2), today))
        assertEquals("1 day late", WidgetText.dueIn(today.minusDays(1), today))
        assertEquals("Today", WidgetText.dueIn(today, today))
        assertEquals("Tomorrow", WidgetText.dueIn(today.plusDays(1), today))
        assertEquals("In 9 days", WidgetText.dueIn(today.plusDays(9), today))
    }

    @Test
    fun theMoneyLeftIsSpreadOverTheDaysLeft() {
        val days = WidgetText.daysLeft(LocalDate.of(2026, 12, 31), today)
        assertEquals(7, days)
        assertEquals("₹100 a day for 7 days", WidgetText.perDay(70_000, days))
        assertEquals("₹700 today", WidgetText.perDay(70_000, 1))
    }

    @Test
    fun rowsFollowTheHeight() {
        assertEquals(3, WidgetText.rowsFor(0))
        assertEquals(1, WidgetText.rowsFor(80))
        assertEquals(4, WidgetText.rowsFor(240))
        assertEquals(8, WidgetText.rowsFor(900))
    }
}
