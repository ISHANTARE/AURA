package com.aura.aura.alerts

import android.app.Activity
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.view.WindowManager
import android.widget.Button
import android.widget.TextView
import com.aura.aura.R

/** The screen of a ringing alarm. It also shows over the lock screen. */
class AlarmActivity : Activity() {

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
            setShowWhenLocked(true)
            setTurnScreenOn(true)
        } else {
            @Suppress("DEPRECATION")
            window.addFlags(
                WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
                    WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON,
            )
        }
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        setContentView(R.layout.activity_alarm)
        findViewById<Button>(R.id.snooze).apply {
            text = getString(R.string.snooze_minutes, AlarmRingService.SNOOZE_MINUTES)
            setOnClickListener { send(AlarmRingService.SNOOZE) }
        }
        findViewById<Button>(R.id.stop).setOnClickListener { send(AlarmRingService.STOP) }
        show()
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        show()
    }

    override fun onStart() {
        super.onStart()
        AlarmRingService.onStopped = ::finishAndRemoveTask
        // It was stopped from the notification while this was opening.
        if (AlarmRingService.ringing == null) finishAndRemoveTask()
    }

    override fun onStop() {
        AlarmRingService.onStopped = null
        super.onStop()
    }

    private fun show() {
        findViewById<TextView>(R.id.title).text =
            AlarmRingService.ringing?.title ?: intent.getStringExtra(EXTRA_TITLE)
    }

    private fun send(action: String) {
        val alert = AlarmRingService.ringing
        if (alert == null) {
            finishAndRemoveTask()
        } else {
            AlarmRingService.pendingIntent(this, action, alert).send()
        }
    }

    companion object {
        private const val EXTRA_TITLE = "title"

        fun pendingIntent(context: Context, alert: Alert): PendingIntent =
            PendingIntent.getActivity(
                context,
                0,
                Intent(context, AlarmActivity::class.java)
                    .putExtra(EXTRA_TITLE, alert.title)
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
    }
}
