package com.aura.aura.alerts

import android.Manifest
import android.app.AlarmManager
import android.app.AppOpsManager
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Process
import com.aura.aura.MainActivity
import com.aura.aura.logFailure
import java.util.UUID
import java.util.concurrent.Executors

/**
 * Keeps the planned alerts with Android's alarm clock and delivers them.
 *
 * Works without the app: a repeating alert sets its next occurrence itself, and
 * after a restart everything is set again from [AlertStore].
 *
 * Call it on [worker], because it writes to storage.
 */
class AlertScheduler(context: Context) {

    private val context = context.applicationContext
    private val store = AlertStore(this.context)
    private val notifier = AlertNotifier(this.context)
    private val alarms = this.context.getSystemService(AlarmManager::class.java)
    private val notifications =
        this.context.getSystemService(NotificationManager::class.java)

    /** Makes [planned] the complete list. [closed] items need no notification. */
    fun replaceAll(planned: List<Alert>, closed: Set<String>) = synchronized(lock) {
        val now = System.currentTimeMillis()
        val before = store.alerts.associateBy { it.id }
        // Android may deliver a little late. Those must not be lost.
        val due = before.values.filter { it.at <= now && it.itemId !in closed }

        val after = planned.associateBy { it.id }
        (before.keys - after.keys).forEach(::cancel)
        after.values.filter { !armed || before[it.id] != it }.forEach(::arm)
        armed = true
        store.alerts = planned
        store.plannedAt = now

        closed.forEach(notifier::dismiss)
        AlarmRingService.stopIfRingingFor(context, closed)
        due.forEach { deliver(it, now) }
        checkQuietItems()
        armCheck()
    }

    /** Sets everything again, after a restart or a change of the clock. */
    fun rearmAll() = synchronized(lock) {
        // Those that are past come at once.
        store.alerts.forEach(::arm)
        armed = true
        checkQuietItems()
        armCheck()
    }

    /**
     * When the user withdraws the permission for exact alarms, Android removes
     * them all and tells nobody. So a little after the next alert, one that
     * needs no permission looks whether it came.
     */
    fun check() = synchronized(lock) {
        val now = System.currentTimeMillis()
        if (store.alerts.any { it.at <= now }) rearmAll() else armCheck()
    }

    private fun armCheck() {
        val check = broadcast(broadcastIntent(AlertReceiver.CHECK, ""))
        val next = store.alerts.minOfOrNull { it.at }
        if (next == null) {
            alarms.cancel(check)
        } else {
            // Those that are past were set again just now.
            val from = maxOf(next, System.currentTimeMillis())
            alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, from + CHECK_AFTER, check)
        }
    }

    /** Android says that [id] is due. */
    fun fire(id: String) = synchronized(lock) {
        val now = System.currentTimeMillis()
        val alert = store.alerts.find { it.id == id }
        // Removed, or moved to later, while this was on its way.
        if (alert == null || alert.at > now + TOLERANCE) return@synchronized
        val next = alert.nextAfter(now)
        store.alerts = store.alerts.filter { it.id != id } + listOfNotNull(next)
        next?.let(::arm)
        armCheck()
        deliver(alert, now)
    }

    /** "Done" on a notification. Dart saves it later. */
    fun done(itemId: String, dueAt: Long?) = synchronized(lock) {
        record("done", itemId, dueAt = dueAt)
        notifier.dismiss(itemId)
    }

    /** Brings [alert] back once more after [minutes]. */
    fun snooze(alert: Alert, minutes: Int) = synchronized(lock) {
        val until = System.currentTimeMillis() + minutes * 60_000L
        val again = alert.copy(
            id = "${alert.itemId}/snooze",
            at = until,
            repeatDays = 0,
        )
        store.alerts = store.alerts.filter { it.id != again.id } + again
        arm(again)
        armCheck()
        alert.itemId?.let {
            record("snooze", it, dueAt = alert.dueAt, until = until)
            notifier.dismiss(it)
        }
    }

    /** Looks in a minute whether the alarm that rings now still does. */
    fun watchRinging() = setExact(
        System.currentTimeMillis() + CHECK_AFTER,
        broadcast(broadcastIntent(AlertReceiver.CHECK_RINGING, "")),
    )

    /** Forgets everything, when the user deletes all data. */
    fun clear() = synchronized(lock) {
        store.alerts.forEach { cancel(it.id) }
        alarms.cancel(broadcast(broadcastIntent(AlertReceiver.CHECK_QUIET, "")))
        alarms.cancel(broadcast(broadcastIntent(AlertReceiver.CHECK, "")))
        store.alerts = emptyList()
        store.actions = emptyList()
        store.quietItems = emptySet()
        store.ringing = null
        AlarmRingService.stopAny(context)
        notifier.dismissAll()
    }

    fun canBeExact(): Boolean =
        Build.VERSION.SDK_INT < Build.VERSION_CODES.S || alarms.canScheduleExactAlarms()

    /**
     * Whether the user allowed exact alarms. An app with unrestricted battery
     * use may set them without that, but since Android 14 its service may only
     * ring with it.
     */
    fun mayRing(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.UPSIDE_DOWN_CAKE) return canBeExact()
        val permission = Manifest.permission.SCHEDULE_EXACT_ALARM
        val mode = context.getSystemService(AppOpsManager::class.java).checkOpNoThrow(
            AppOpsManager.permissionToOp(permission)!!, Process.myUid(), context.packageName,
        )
        return if (mode == AppOpsManager.MODE_DEFAULT) {
            context.checkSelfPermission(permission) == PackageManager.PERMISSION_GRANTED
        } else {
            mode == AppOpsManager.MODE_ALLOWED
        }
    }

    /** The plan covers a week. If the app stays closed, renew it once a day. */
    fun needsNewPlan(): Boolean =
        System.currentTimeMillis() - store.plannedAt > PLAN_AGE

    /**
     * Android holds back the sound of reminders during Do Not Disturb. When it
     * is over, one notification says what is still waiting.
     */
    fun checkQuietItems() = synchronized(lock) {
        val items = store.quietItems
        if (items.isEmpty()) return@synchronized
        if (isQuiet()) {
            alarms.setAndAllowWhileIdle(
                AlarmManager.RTC_WAKEUP,
                System.currentTimeMillis() + QUIET_CHECK,
                broadcast(broadcastIntent(AlertReceiver.CHECK_QUIET, "")),
            )
            return@synchronized
        }
        store.quietItems = emptySet()
        notifier.showQuietSummary(items)
    }

    private fun deliver(alert: Alert, now: Long) {
        // Without the permission Android takes up to an hour. An alarm that
        // rings late is better than one that does not ring.
        val mayBeLate = alert.kind == AlertKind.ALARM && !canBeExact()
        val isLate = now - alert.at > if (mayBeLate) LATE_INEXACT else LATE
        try {
            when {
                alert.kind == AlertKind.ALARM && isLate -> notifier.showMissedAlarm(alert)
                alert.kind == AlertKind.ALARM -> AlarmRingService.ring(context, alert)
                // Yesterday's summary is of no use.
                alert.kind == AlertKind.BRIEFING && now - alert.at > PLAN_AGE / 2 -> Unit
                else -> notifier.show(alert, isLate)
            }
        } catch (e: RuntimeException) {
            logFailure(TAG, "Could not deliver ${alert.id}", e)
        }
        if (alert.kind == AlertKind.REMINDER && alert.itemId != null && isQuiet()) {
            store.quietItems += alert.itemId
            checkQuietItems()
        }
    }

    private fun isQuiet(): Boolean = notifications.currentInterruptionFilter >
        NotificationManager.INTERRUPTION_FILTER_ALL

    private fun record(
        type: String,
        itemId: String,
        dueAt: Long? = null,
        until: Long? = null,
    ) {
        store.actions += AlertAction(
            id = UUID.randomUUID().toString(),
            type = type,
            itemId = itemId,
            dueAt = dueAt,
            until = until,
        )
    }

    private fun arm(alert: Alert) {
        val fire = broadcast(broadcastIntent(AlertReceiver.FIRE, alert.id))
        if (alert.kind != AlertKind.ALARM) return setExact(alert.at, fire)
        // Shown by Android as the next alarm, and never held back.
        val show = MainActivity.openRoute(context, alert.route)
        setExact(alert.at, fire) {
            alarms.setAlarmClock(AlarmManager.AlarmClockInfo(alert.at, show), fire)
        }
    }

    /** Calls [set] if Android allows exact alarms, else it may come later. */
    private fun setExact(
        at: Long,
        intent: PendingIntent,
        set: () -> Unit = {
            alarms.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, intent)
        },
    ) {
        try {
            if (canBeExact()) return set()
        } catch (e: SecurityException) {
            logFailure(TAG, "The permission was withdrawn a moment ago", e)
        }
        alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, intent)
    }

    private fun cancel(id: String) =
        alarms.cancel(broadcast(broadcastIntent(AlertReceiver.FIRE, id)))

    private fun broadcastIntent(action: String, id: String) =
        Intent(context, AlertReceiver::class.java)
            // Android tells pending intents apart by action and data.
            .setAction(action)
            .setData(Uri.fromParts("alert", id, null))
            .addFlags(Intent.FLAG_RECEIVER_FOREGROUND)

    private fun broadcast(intent: Intent): PendingIntent = PendingIntent.getBroadcast(
        context,
        0,
        intent,
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
    )

    companion object {
        private const val TAG = "AlertScheduler"
        private const val TOLERANCE = 60_000L
        private const val LATE = 10 * 60_000L
        private const val LATE_INEXACT = 75 * 60_000L
        private const val CHECK_AFTER = 60_000L
        private const val PLAN_AGE = 20 * 60 * 60_000L
        private const val QUIET_CHECK = 15 * 60_000L

        private val lock = Any()

        /** Whether this process has set all alerts. A force stop removes them. */
        private var armed = false

        /** One thread, so that changes happen in order. */
        val worker = Executors.newSingleThreadExecutor()!!
    }
}
