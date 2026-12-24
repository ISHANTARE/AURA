package com.aura.aura.alerts

import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.media.MediaPlayer
import android.media.RingtoneManager
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import android.os.SystemClock
import android.os.VibrationEffect
import android.os.Vibrator
import android.provider.Settings
import android.util.Log
import com.aura.aura.R
import org.json.JSONObject
import java.io.IOException

/** Rings and vibrates until the user presses Stop or Snooze. */
class AlarmRingService : Service() {

    private val main = Handler(Looper.getMainLooper())
    private val giveUp = Runnable { missed() }
    private var player: MediaPlayer? = null
    private var wakeLock: PowerManager.WakeLock? = null
    private lateinit var audio: AudioManager
    private lateinit var vibrator: Vibrator
    private var lastStart = 0

    private val attributes = AudioAttributes.Builder()
        .setUsage(AudioAttributes.USAGE_ALARM)
        .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
        .build()
    private val focus =
        AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT)
            .setAudioAttributes(attributes)
            .build()

    override fun onCreate() {
        super.onCreate()
        audio = getSystemService(AudioManager::class.java)
        vibrator = getSystemService(Vibrator::class.java)
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        lastStart = startId
        val alert = intent?.getStringExtra(AlertReceiver.EXTRA_ALERT)
            ?.let { Alert.fromJson(JSONObject(it)) }
        val ringsFor = SystemClock.elapsedRealtime() -
            (intent?.getLongExtra(AlertReceiver.EXTRA_STARTED, 0) ?: 0)
        when (intent?.action) {
            RING -> when {
                alert == null -> Unit
                flags and START_FLAG_REDELIVERY == 0 -> ring(alert)
                // Android ended AURA while it rang. The alarm may have been
                // deleted since then, or be long over.
                AlertStore(this).ringing != alert.itemId -> stopRinging()
                ringsFor > RING_FOR -> {
                    AlertNotifier(this).showMissedAlarm(alert)
                    stopRinging()
                }
                else -> ring(alert)
            }
            SNOOZE -> {
                (alert ?: ringing)?.let { snoozed ->
                    val context = applicationContext
                    AlertScheduler.worker.execute {
                        AlertScheduler(context).snooze(snoozed, SNOOZE_MINUTES)
                        BackgroundWork.run(context)
                    }
                }
                stop(alert)
            }
            else -> stop(alert)
        }
        // If Android ends AURA while it rings, it goes on ringing afterwards.
        return if (ringing == null) START_NOT_STICKY else START_REDELIVER_INTENT
    }

    /** Stops [alert], or whatever rings if it is null. */
    private fun stop(alert: Alert?) {
        // It may be ringing without this service.
        alert?.let(AlertNotifier(this)::dismiss)
        val now = ringing
        if (alert == null || now == null || now.itemId == alert.itemId) stopRinging()
    }

    private fun ring(alert: Alert) {
        // A second alarm takes over, and the first one is not forgotten.
        ringing?.takeIf { it.itemId != alert.itemId }
            ?.let(AlertNotifier(this)::showMissedAlarm)
        silence()
        val notification = AlertNotifier(this).ringing(alert)
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
                startForeground(
                    NOTIFICATION,
                    notification,
                    ServiceInfo.FOREGROUND_SERVICE_TYPE_SYSTEM_EXEMPTED,
                )
            } else {
                startForeground(NOTIFICATION, notification)
            }
        } catch (e: RuntimeException) {
            Log.w(TAG, "Android refused the ringing service", e)
            AlertNotifier(this).ringWithoutService(alert)
            stopRinging()
            return
        }
        // Without a notification there is no button either, only AURA itself.
        val ringFor = if (AlertNotifier(this).canShowAlarms()) RING_FOR else RING_UNSEEN_FOR
        ringing = alert
        AlertStore(this).ringing = alert.itemId
        onChange?.invoke()
        wakeLock = getSystemService(PowerManager::class.java)
            .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "aura:alarm")
            .apply { acquire(ringFor + 10_000) }
        audio.requestAudioFocus(focus)
        if (alert.soundUri != "") play(alert.soundUri)
        vibrate()
        main.postDelayed(giveUp, ringFor)
    }

    /** Tries the chosen sound, then the phone's own ones, then the one of AURA. */
    private fun play(soundUri: String?) {
        val sounds = listOfNotNull(
            soundUri?.let(Uri::parse),
            // The only one that can be read before the first unlock.
            Settings.System.DEFAULT_ALARM_ALERT_URI,
            RingtoneManager.getActualDefaultRingtoneUri(this, RingtoneManager.TYPE_ALARM),
            RingtoneManager.getActualDefaultRingtoneUri(this, RingtoneManager.TYPE_RINGTONE),
            RingtoneManager.getActualDefaultRingtoneUri(this, RingtoneManager.TYPE_NOTIFICATION),
            Uri.parse("android.resource://$packageName/${R.raw.alarm}"),
        )
        for (sound in sounds) {
            val candidate = MediaPlayer()
            try {
                candidate.setAudioAttributes(attributes)
                candidate.setDataSource(this, sound)
                candidate.isLooping = true
                // Quiet during a call, where it would be right at the ear.
                if (audio.mode != AudioManager.MODE_NORMAL) candidate.setVolume(0.1f, 0.1f)
                candidate.prepare()
                candidate.start()
                player = candidate
                return
            } catch (e: IOException) {
                Log.w(TAG, "Cannot play $sound", e)
            } catch (e: RuntimeException) {
                // A sound on an SD card, or one that was deleted.
                Log.w(TAG, "Cannot play $sound", e)
            }
            candidate.release()
        }
    }

    private fun vibrate() {
        val pattern = VibrationEffect.createWaveform(longArrayOf(0, 600, 600), 0)
        // The version for Android 13 and later needs no other permission.
        @Suppress("DEPRECATION")
        vibrator.vibrate(pattern, attributes)
    }

    private fun missed() {
        ringing?.let(AlertNotifier(this)::showMissedAlarm)
        stopRinging()
    }

    private fun silence() {
        main.removeCallbacks(giveUp)
        player?.release()
        player = null
        vibrator.cancel()
        audio.abandonAudioFocusRequest(focus)
        wakeLock?.takeIf { it.isHeld }?.release()
        wakeLock = null
    }

    private fun stopRinging() {
        silence()
        ringing = null
        AlertStore(this).ringing = null
        onChange?.invoke()
        stopForeground(STOP_FOREGROUND_REMOVE)
        // Stays if the next alarm is about to start.
        stopSelfResult(lastStart)
    }

    override fun onDestroy() {
        silence()
        ringing = null
        super.onDestroy()
    }

    companion object {
        private const val TAG = "AlarmRingService"
        private const val RING = "com.aura.aura.RING"
        const val SNOOZE = "com.aura.aura.ALARM_SNOOZE"
        const val STOP = "com.aura.aura.ALARM_STOP"
        const val SNOOZE_MINUTES = 10
        const val RING_FOR = 10 * 60_000L
        private const val RING_UNSEEN_FOR = 60_000L
        private const val START_TIME = 30_000L

        // Two, because 1 is the orb.
        private const val NOTIFICATION = 2

        /** The alarm that rings now. */
        @Volatile
        var ringing: Alert? = null
            private set

        /** Set by [AlarmActivity] while it is open. Called on the main thread. */
        var onChange: (() -> Unit)? = null

        /** Something else than this service rang and has ended. */
        fun changed() {
            Handler(Looper.getMainLooper()).post { onChange?.invoke() }
        }

        fun ring(context: Context, alert: Alert) {
            // The phone must not fall asleep before the service has started.
            context.getSystemService(PowerManager::class.java)
                .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "aura:alarm-start")
                .acquire(START_TIME)
            if (!start(context, alert)) AlertNotifier(context).ringWithoutService(alert)
        }

        private fun start(context: Context, alert: Alert): Boolean {
            // Later versions of Android make an exception for alarms.
            if (Build.VERSION.SDK_INT <= Build.VERSION_CODES.TIRAMISU &&
                isHeldBack(context)
            ) {
                return false
            }
            return try {
                context.startForegroundService(intent(context, RING, alert)) != null
            } catch (e: IllegalStateException) {
                // Not allowed from the background without exact alarms.
                Log.w(TAG, "Android refused to start the ringing service", e)
                false
            }
        }

        fun stopIfRingingFor(context: Context, items: Set<String>) {
            val store = AlertStore(context)
            if (store.ringing in items) store.ringing = null
            if (ringing?.itemId in items) stopAny(context) else changed()
        }

        fun stopAny(context: Context) {
            if (ringing == null) return
            context.startService(Intent(context, AlarmRingService::class.java).setAction(STOP))
        }

        fun pendingIntent(context: Context, action: String, alert: Alert): PendingIntent =
            PendingIntent.getService(
                context,
                0,
                intent(context, action, alert),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )

        private fun intent(context: Context, action: String, alert: Alert) =
            Intent(context, AlarmRingService::class.java)
                .setAction(action)
                // Android tells pending intents apart by action and data.
                .setData(Uri.fromParts("alert", alert.id, null))
                .putExtra(AlertReceiver.EXTRA_ALERT, alert.toJson().toString())
                .putExtra(AlertReceiver.EXTRA_STARTED, SystemClock.elapsedRealtime())
    }
}
