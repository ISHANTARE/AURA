package com.aura.aura.alerts

import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.LocalDateTime
import java.time.ZoneId

/** Repeating alerts set themselves again while the app is closed. */
class AlertTest {

    private val india = ZoneId.of("Asia/Kolkata")
    private val berlin = ZoneId.of("Europe/Berlin")

    private fun at(text: String, zone: ZoneId = india): Long =
        LocalDateTime.parse(text).atZone(zone).toInstant().toEpochMilli()

    private fun alert(at: Long, days: Int, dueAt: Long? = at) = Alert(
        id = "a/0",
        at = at,
        kind = AlertKind.ALARM,
        title = "Gym",
        body = "Alarm",
        route = "/alarms",
        itemId = "a",
        dueAt = dueAt,
        repeatDays = days,
        soundUri = null,
    )

    private fun next(from: String, days: Int, now: String = from, zone: ZoneId = india) =
        alert(at(from, zone), days).nextAfter(at(now, zone), zone)?.at

    @Test
    fun `a late reminder says was due only about something that is over`() {
        val meeting = alert(at("2026-12-25T16:00:00"), 0, dueAt = at("2026-12-25T17:00:00"))
        fun late(now: String, alert: Alert = meeting) = alert.lateness(at(now), india)
        assertEquals(Lateness.STILL_RIGHT, late("2026-12-25T16:20:00"))
        assertEquals(Lateness.OVER, late("2026-12-25T17:00:00"))

        // "Due tomorrow" is wrong the next morning.
        val dayBefore = meeting.copy(at = at("2026-12-24T17:00:00"))
        assertEquals(Lateness.STILL_AHEAD, late("2026-12-25T08:00:00", dayBefore))

        val allDay = alert(at("2026-12-25T09:00:00"), 0).copy(isAllDay = true)
        assertEquals(Lateness.STILL_RIGHT, late("2026-12-25T21:00:00", allDay))
        assertEquals(Lateness.OVER, late("2026-12-26T08:00:00", allDay))

        val summary = meeting.copy(dueAt = null)
        assertEquals(Lateness.STILL_RIGHT, late("2026-12-25T16:20:00", summary))
    }

    @Test
    fun `a plan from before an update can still be read`() {
        val json = alert(1000, 0).copy(isAllDay = true).toJson()
        assertTrue(Alert.fromJson(json).isAllDay)
        json.remove("isAllDay")
        assertFalse(Alert.fromJson(json).isAllDay)
    }

    @Test
    fun `an alert without weekdays comes once`() {
        assertNull(next("2026-12-25T07:00:00", 0))
    }

    @Test
    fun `every day means tomorrow`() {
        assertEquals(at("2026-12-26T07:00:00"), next("2026-12-25T07:00:00", 0b1111111))
    }

    @Test
    fun `chosen weekdays skip the others`() {
        // A Friday, with Monday and Friday chosen.
        assertEquals(at("2026-12-28T07:00:00"), next("2026-12-25T07:00:00", 0b0010001))
    }

    @Test
    fun `one weekday means next week`() {
        assertEquals(at("2027-01-01T07:00:00"), next("2026-12-25T07:00:00", 0b0010000))
    }

    @Test
    fun `after a week without power it does not ring for each missed day`() {
        assertEquals(
            at("2027-01-02T07:00:00"),
            next("2026-12-25T07:00:00", 0b1111111, now = "2027-01-01T09:00:00"),
        )
    }

    @Test
    fun `the clock time stays when summer time begins`() {
        assertEquals(
            at("2027-03-28T07:00:00", berlin),
            next("2027-03-27T07:00:00", 0b1111111, zone = berlin),
        )
    }

    @Test
    fun `the occurrence it is about moves along`() {
        val due = at("2026-12-25T09:00:00")
        val reminder = alert(at("2026-12-25T08:30:00"), 0b1111111, dueAt = due)
        assertEquals(
            at("2026-12-26T09:00:00"),
            reminder.nextAfter(at("2026-12-25T08:30:00"), india)?.dueAt,
        )
    }

    @Test
    fun `nothing is lost in storage`() {
        val silent = alert(1, 5).copy(soundUri = "", title = "Zoë “9”")
        for (alert in listOf(silent, alert(2, 0, dueAt = null).copy(itemId = null))) {
            assertEquals(alert, Alert.fromJson(JSONObject(alert.toJson().toString())))
        }
    }

    @Test
    fun `an alarm that was interrupted rings for the rest of its time`() {
        val ringing = Ringing(alert(at("2026-12-25T07:00:00"), 0), since = 1_000_000)

        assertEquals(Ringing.RING_FOR, ringing.timeLeft(1_000_000))
        assertEquals(Ringing.RING_FOR - 60_000, ringing.timeLeft(1_060_000))
        assertTrue(ringing.timeLeft(1_000_000 + Ringing.RING_FOR + 1) <= 0)
        // The clock was set back meanwhile.
        assertEquals(Ringing.RING_FOR, ringing.timeLeft(0))
    }

    @Test
    fun `an alarm that rings survives the storage`() {
        val ringing = Ringing(alert(at("2026-12-25T07:00:00"), 0b1), since = 42)
        assertEquals(ringing, Ringing.fromJson(JSONObject(ringing.toJson().toString())))
    }
}
