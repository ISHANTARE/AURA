package com.aura.aura.alerts

import android.app.Activity
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.media.AudioManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.view.WindowManager
import android.widget.Button
import android.widget.TextView
import com.aura.aura.R

/** The screen of a ringing alarm. It also shows over the lock screen. */
class AlarmActivity : Activity() {

    private lateinit var alert: Alert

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
        volumeControlStream = AudioManager.STREAM_ALARM
        alert = AlertReceiver.alertIn(intent)
        show()
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        alert = AlertReceiver.alertIn(intent)
        show()
    }

    override fun onStart() {
        super.onStart()
        AlarmRingService.onChange = ::show
        show()
    }

    override fun onStop() {
        AlarmRingService.onChange = null
        super.onStop()
    }

    /** Shows the alarm that rings, or closes if none does any more. */
    private fun show() {
        val ringing = AlarmRingService.ringing
        if (ringing != null) {
            alert = ringing
        } else if (!AlertNotifier(this).ringsWithoutService(alert)) {
            return finishAndRemoveTask()
        }
        findViewById<TextView>(R.id.title).text = alert.title
    }

    private fun send(action: String) {
        AlarmRingService.pendingIntent(this, action, alert).send()
        finishAndRemoveTask()
    }

    companion object {
        fun intent(context: Context, alert: Alert): Intent =
            Intent(context, AlarmActivity::class.java)
                // Android tells pending intents apart by their data.
                .setData(Uri.fromParts("alert", alert.id, null))
                .putExtra(AlertReceiver.EXTRA_ALERT, alert.toJson().toString())
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)

        fun pendingIntent(context: Context, alert: Alert): PendingIntent =
            PendingIntent.getActivity(
                context,
                0,
                intent(context, alert),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
    }
}
