package com.aura.aura.alerts

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import com.aura.aura.capture.OrbService

/**
 * Android forgets all alarms when the phone restarts. This sets them again,
 * goes on with one that rang, follows changes of the clock, the time zone and
 * the permission, and brings the floating button back.
 */
class SystemEventReceiver : BroadcastReceiver() {

    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action !in EVENTS) return
        if (intent.action in STARTS) OrbService.restore(context)
        AlarmRingService.check(context)
        runAsync {
            AlertScheduler(context).rearmAll()
            BackgroundWork.run(context)
            true
        }
    }

    private companion object {
        /** The settings can be read from here on, and a service may start. */
        val STARTS = setOf(Intent.ACTION_BOOT_COMPLETED, Intent.ACTION_MY_PACKAGE_REPLACED)
        val EVENTS = setOf(
            Intent.ACTION_BOOT_COMPLETED,
            Intent.ACTION_LOCKED_BOOT_COMPLETED,
            Intent.ACTION_MY_PACKAGE_REPLACED,
            Intent.ACTION_TIME_CHANGED,
            Intent.ACTION_TIMEZONE_CHANGED,
            "android.app.action.SCHEDULE_EXACT_ALARM_PERMISSION_STATE_CHANGED",
        )
    }
}
