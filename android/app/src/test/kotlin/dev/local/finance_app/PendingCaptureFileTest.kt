package dev.local.finance_app

import org.junit.Assert.*
import org.junit.Test

class PendingCaptureFileTest {
    private val text = "₹20 paid to Tea Stall"
    private val firstAt = 1_000L
    private val secondAt = firstAt + 120_000L

    private fun PendingCaptureFile.notice(key: String, at: Long) =
        append("row-$key-$at", "notification", "test.payments", text, at, key, at)

    private fun PendingCaptureFile.sms(at: Long, messageAt: Long? = at) =
        append("sms-$at", "sms", "HDFCBK", text, at, sourceAt = messageAt)

    @Test
    fun identicalTeasOnDifferentKeysBothRaisePrompts() {
        val first = PendingCaptureFile().notice("first", firstAt)!!
        val second = first.file.notice("second", secondAt)!!
        assertEquals(false, first.possibleDuplicate)
        assertEquals(false, second.possibleDuplicate)
        assertEquals(2, second.file.messages().size)
        assertNotEquals(second.file.messages()[0]["key"], second.file.messages()[1]["key"])
    }

    @Test
    fun reconnectAfterDrainStillDropsTheSameDelivery() {
        val first = PendingCaptureFile().notice("first", firstAt)!!
        val drained = PendingCaptureFile.decode(first.file.copy(entries = org.json.JSONArray()).encode())
        assertTrue(drained.messages().isEmpty())
        assertFalse(drained.encode().contains(text))
        assertFalse(drained.encode().contains("first"))
        assertNull(drained.notice("first", firstAt))
    }

    @Test
    fun reusedKeyWithNewPostTimeWaitsForReviewEvenAnHourLater() {
        val first = PendingCaptureFile().notice("first", firstAt)!!
        val hourLater = firstAt + 3_600_000L
        val refresh = first.file.notice("first", hourLater)!!
        assertEquals(true, refresh.possibleDuplicate)
        assertEquals(true, refresh.file.messages().last()["possibleDuplicate"])
        assertNull(refresh.file.notice("first", firstAt))
        assertNull(refresh.file.notice("first", hourLater))
        assertNull(refresh.file.notice("first", hourLater + 1000)!!.possibleDuplicate)
    }

    @Test
    fun constantRefreshesAdvanceTheWindowWithoutTakingQueueSpace() {
        var file = PendingCaptureFile().notice("first", firstAt)!!.file
        val interval = 29_000L
        for (i in 1..250) {
            val refresh = file.notice("first", firstAt + i * interval)!!
            assertNull(refresh.possibleDuplicate)
            file = PendingCaptureFile.decode(refresh.file.encode())
        }
        assertEquals(listOf("row-first-$firstAt"), file.messages().map { it["key"] })
        val fiveMinutesLater = firstAt + 250 * interval + 300_000L
        val review = file.notice("first", fiveMinutesLater)!!
        assertEquals(true, review.possibleDuplicate)
        assertEquals(2, review.file.messages().size)
    }

    @Test
    fun identicalSmsWithDifferentTimestampsBothStay() {
        val first = PendingCaptureFile().sms(firstAt)!!
        val second = first.file.sms(secondAt)!!
        assertEquals(2, second.file.messages().size)
        assertEquals(false, second.possibleDuplicate)
    }

    @Test
    fun smsRedeliveryUsesItsOwnTimeAndMissingTimesLeaveNoMark() {
        val first = PendingCaptureFile().sms(firstAt)!!
        assertNull(PendingCaptureFile.decode(first.file.encode()).sms(secondAt, firstAt))
        val untimed = PendingCaptureFile().sms(firstAt, null)!!
        assertTrue(untimed.file.marks.isEmpty())
        assertNotNull(untimed.file.sms(firstAt, null))
    }

    @Test
    fun identicalMailsAtDifferentTimesBothStay() {
        val first = PendingCaptureFile().append("mail-1", "mail", "test.mail", text, firstAt)!!
        assertNull(first.file.append("repeat", "mail", "test.mail", text, firstAt))
        val second = first.file.append("mail-2", "mail", "test.mail", text, secondAt)!!
        assertEquals(listOf("mail-1", "mail-2"), second.file.messages().map { it["key"] })
    }

    @Test
    fun oldQueueLoadsWithoutTheNewFlagAndKeepsExistingMailMarks() {
        val old = """[{"key":"old","source":"sms","sender":"HDFCBK","text":"test payment","receivedAt":1000}]"""
        val file = PendingCaptureFile.decode(old, listOf(MailRepeat.mark(text, firstAt)))
        assertEquals("old", file.messages().single()["key"])
        assertEquals(false, file.messages().single()["possibleDuplicate"])
        assertNull(file.append("mail", "mail", "test.mail", text, firstAt))
        assertEquals(2, file.notice("new", secondAt)!!.file.messages().size)
    }

    @Test
    fun repeatHistoryDropsItsOldestMarksAtTheCap() {
        val file = (1L..(CaptureRepeat.MAX_MARKS + 1L)).fold(PendingCaptureFile()) { file, at ->
            file.sms(at)!!.file
        }
        assertEquals(CaptureRepeat.MAX_MARKS, file.marks.size)
        assertEquals(PendingCaptureFile.MAX_ENTRIES, file.messages().size)
        assertNull(file.sms(2L))
        assertNotNull(file.sms(1L))
    }
}
