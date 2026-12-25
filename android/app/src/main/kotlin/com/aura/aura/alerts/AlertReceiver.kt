package com.aura.aura.alerts

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import com.aura.aura.logFailure
import org.json.JSONObject

/** Alerts that are due, and buttons on their notifications. */
class AlertReceiver : BroadcastReceiver() {

    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == CHECK_RINGING) {
            AlarmRingService.check(context)
        } else {
            runAsync { handle(context, intent) }
        }
    }

    /** Returns whether Dart has something to do. */
    private fun handle(context: Context, intent: Intent): Boolean {
        val scheduler = AlertScheduler(context)
        val planAgain = when (intent.action) {
            FIRE -> {
                scheduler.fire(intent.data?.schemeSpecificPart.orEmpty())
                scheduler.needsNewPlan()
            }
            CHECK -> {
                scheduler.check()
                scheduler.needsNewPlan()
            }
            CHECK_QUIET -> {
                scheduler.checkQuietItems()
                false
            }
            DONE -> {
                val alert = alertIn(intent)
                scheduler.done(alert.itemId!!, alert.dueAt)
                true
            }
            SNOOZE -> {
                scheduler.snooze(alertIn(intent), intent.getIntExtra(EXTRA_MINUTES, 10))
                AlarmRingService.changed()
                true
            }
            RANG -> {
                AlertNotifier(context)
                    .rangWithoutService(alertIn(intent), intent.getLongExtra(EXTRA_STARTED, 0))
                false
            }
            else -> false
        }
        if (planAgain) BackgroundWork.run(context)
        return planAgain
    }

    companion object {
        const val FIRE = "com.aura.aura.FIRE"
        const val DONE = "com.aura.aura.DONE"
        const val SNOOZE = "com.aura.aura.SNOOZE"
        const val RANG = "com.aura.aura.RANG"
        const val CHECK = "com.aura.aura.CHECK"
        const val CHECK_QUIET = "com.aura.aura.CHECK_QUIET"
        const val CHECK_RINGING = "com.aura.aura.CHECK_RINGING"
        const val EXTRA_ALERT = "alert"
        const val EXTRA_MINUTES = "minutes"

        /** When it began to ring, by the clock that nobody can change. */
        const val EXTRA_STARTED = "started"

        fun alertIn(intent: Intent) =
            Alert.fromJson(JSONObject(intent.getStringExtra(EXTRA_ALERT)!!))
    }
}

/** Android ends an app whose receiver takes more than ten seconds. */
private const val RECEIVER_TIME = 7_000L

/**
 * Runs [work] away from the main thread. If it returns true, the receiver stays
 * alive while [BackgroundWork] runs, for as long as Android allows.
 */
fun BroadcastReceiver.runAsync(work: () -> Boolean) {
    val deadline = SystemClock.uptimeMillis() + RECEIVER_TIME
    val pending = goAsync()
    AlertScheduler.worker.execute {
        val planAgain = try {
            work()
        } catch (e: RuntimeException) {
            logFailure("AlertReceiver", "Alert failed", e)
            false
        }
        if (!planAgain) {
            pending.finish()
            return@execute
        }
        val main = Handler(Looper.getMainLooper())
        var open = true
        fun finish() {
            if (open) pending.finish()
            open = false
        }
        main.post { BackgroundWork.whenDone(::finish) }
        main.postAtTime(::finish, deadline)
    }
}
