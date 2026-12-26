package com.aura.aura.alerts

import org.json.JSONObject
import java.time.Instant
import java.time.ZoneId

/** The names match `AlertKind` in Dart. */
enum class AlertKind { ALARM, REMINDER, BRIEFING, NUDGE }

/** What an alert that comes late can still say. */
enum class Lateness {
    /** What was planned is still true. */
    STILL_RIGHT,

    /** Another day has begun, so "tomorrow" is wrong. What it is about is ahead. */
    STILL_AHEAD,

    /** What it is about has passed. */
    OVER,
}

/** One notification that is due at a moment, planned by `alert_planner.dart`. */
data class Alert(
    val id: String,
    /** Milliseconds since 1970. */
    val at: Long,
    val kind: AlertKind,
    val title: String,
    val body: String,
    /** The screen that a tap opens. */
    val route: String,
    val itemId: String?,
    /** The occurrence it is about, so that "Done" completes the right one. */
    val dueAt: Long?,
    /** Weekdays on which it repeats. Bit 0 is Monday, 0 means once. */
    val repeatDays: Int,
    /** Null for the phone's alarm sound, empty for silence. */
    val soundUri: String?,
    /** Only the day of [dueAt] counts. */
    val isAllDay: Boolean = false,
) {
    /** What it can say if it comes at [now] instead of [at]. */
    fun lateness(now: Long, zone: ZoneId = ZoneId.systemDefault()): Lateness {
        fun day(ms: Long) = Instant.ofEpochMilli(ms).atZone(zone).toLocalDate()
        return when {
            dueAt == null -> Lateness.STILL_RIGHT
            if (isAllDay) day(dueAt) < day(now) else dueAt <= now -> Lateness.OVER
            day(at) == day(now) -> Lateness.STILL_RIGHT
            else -> Lateness.STILL_AHEAD
        }
    }

    /** The next time a repeating alert is due after [now], at the same time of day. */
    fun nextAfter(now: Long, zone: ZoneId = ZoneId.systemDefault()): Alert? {
        if (repeatDays and 0x7F == 0) return null
        var next = Instant.ofEpochMilli(at).atZone(zone)
        do {
            next = next.plusDays(1)
        } while (
            next.toInstant().toEpochMilli() <= now ||
            repeatDays and (1 shl (next.dayOfWeek.value - 1)) == 0
        )
        val nextAt = next.toInstant().toEpochMilli()
        val lead = dueAt?.minus(at)
        return copy(at = nextAt, dueAt = lead?.plus(nextAt))
    }

    fun toJson(): JSONObject = JSONObject()
        .put("id", id)
        .put("at", at)
        .put("kind", kind.name)
        .put("title", title)
        .put("body", body)
        .put("route", route)
        .put("itemId", itemId)
        .put("dueAt", dueAt)
        .put("repeatDays", repeatDays)
        .put("soundUri", soundUri)
        .put("isAllDay", isAllDay)

    companion object {
        fun fromJson(json: JSONObject) = Alert(
            id = json.getString("id"),
            at = json.getLong("at"),
            kind = AlertKind.valueOf(json.getString("kind")),
            title = json.getString("title"),
            body = json.getString("body"),
            route = json.getString("route"),
            itemId = if (json.has("itemId")) json.getString("itemId") else null,
            dueAt = if (json.has("dueAt")) json.getLong("dueAt") else null,
            repeatDays = json.getInt("repeatDays"),
            soundUri = if (json.has("soundUri")) json.getString("soundUri") else null,
            isAllDay = json.optBoolean("isAllDay"),
        )

        /** Reads what `Alert.toMap` in Dart writes. */
        fun fromMap(map: Map<*, *>) = Alert(
            id = map["id"] as String,
            at = (map["at"] as Number).toLong(),
            kind = AlertKind.valueOf((map["kind"] as String).uppercase()),
            title = map["title"] as String,
            body = map["body"] as String,
            route = map["route"] as String,
            itemId = map["itemId"] as String?,
            dueAt = (map["dueAt"] as Number?)?.toLong(),
            repeatDays = (map["repeatDays"] as Number).toInt(),
            soundUri = map["soundUri"] as String?,
            isAllDay = map["isAllDay"] == true,
        )
    }
}

/** An alarm that rings since [since] and that nobody has stopped yet. */
data class Ringing(val alert: Alert, val since: Long) {
    /** How long it may still ring at [now], even if the clock was set back. */
    fun timeLeft(now: Long): Long = (since + RING_FOR - now).coerceAtMost(RING_FOR)

    fun toJson(): JSONObject = JSONObject()
        .put("alert", alert.toJson())
        .put("since", since)

    companion object {
        const val RING_FOR = 10 * 60_000L

        fun fromJson(json: JSONObject) = Ringing(
            alert = Alert.fromJson(json.getJSONObject("alert")),
            since = json.getLong("since"),
        )
    }
}

/** A button pressed on a notification, waiting to be saved by Dart. */
data class AlertAction(
    val id: String,
    /** "done" or "snooze". */
    val type: String,
    val itemId: String,
    val dueAt: Long?,
    val until: Long?,
) {
    fun toMap(): Map<String, Any?> = mapOf(
        "id" to id,
        "type" to type,
        "itemId" to itemId,
        "dueAt" to dueAt,
        "until" to until,
    )

    fun toJson(): JSONObject = JSONObject(toMap().filterValues { it != null })

    companion object {
        fun fromJson(json: JSONObject) = AlertAction(
            id = json.getString("id"),
            type = json.getString("type"),
            itemId = json.getString("itemId"),
            dueAt = if (json.has("dueAt")) json.getLong("dueAt") else null,
            until = if (json.has("until")) json.getLong("until") else null,
        )
    }
}
