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
import android.os.VibrationEffect
import android.os.Vibrator
import android.provider.Settings
import com.aura.aura.R
import com.aura.aura.capture.OrbService
import com.aura.aura.logFailure
import java.io.IOException
import org.json.JSONObject

/** Rings and vibrates until the user presses Stop or Snooze. */
class AlarmRingService : Service() {

    private val main = Handler(Looper.getMainLooper())
    private val giveUp = Runnable { missed() }
    private val followCalls = Runnable { setVolume() }
    private var player: MediaPlayer? = null

    /** The sound that was asked for last: null for the usual one, "" for none. */
    private var sound: String? = ""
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
        when (intent?.action) {
            RING -> alert?.let(::ring)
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
        // If Android ends it, [check] goes on, and sooner than Android would.
        return START_NOT_STICKY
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
        val before = ringing?.takeIf { it.itemId != alert.itemId }
        before?.let(AlertNotifier(this)::showMissedAlarm)
        // Taking over without a sound must not mute it.
        if (before == null || alert.soundUri != "") sound = alert.soundUri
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
            logFailure(TAG, "Android refused the ringing service", e)
            AlertNotifier(this).ringWithoutService(alert)
            stopRinging()
            return
        }
        val now = System.currentTimeMillis()
        val store = AlertStore(this)
        // It may be going on after an interruption.
        val state = store.ringing?.takeIf { it.alert == alert && it.timeLeft(now) > 0 }
            ?: Ringing(alert, since = now)
        ringing = alert
        store.ringing = state
        AlertScheduler(this).watchRinging()
        onChange?.invoke()
        // Without a notification there is no button either, only AURA itself.
        val isSeen = AlertNotifier(this).canShowAlarms()
        val ringFor = if (isSeen) state.timeLeft(now) else RING_UNSEEN_FOR
        if (!isSeen && OrbService.isAuraOpen) startActivity(AlarmActivity.intent(this, alert))
        wakeLock = getSystemService(PowerManager::class.java)
            .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "aura:alarm")
            .apply { acquire(ringFor + 10_000) }
        audio.requestAudioFocus(focus)
        if (sound != "") play(sound)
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
        for (uri in sounds) {
            val candidate = MediaPlayer()
            try {
                candidate.setAudioAttributes(attributes)
                candidate.setDataSource(this, uri)
                candidate.isLooping = true
                candidate.prepare()
                player = candidate
                setVolume()
                candidate.start()
                return
            } catch (e: IOException) {
                logFailure(TAG, "Cannot play a sound", e)
            } catch (e: RuntimeException) {
                // A sound on an SD card, or one that was deleted.
                logFailure(TAG, "Cannot play a sound", e)
            }
            player = null
            candidate.release()
        }
    }

    /** Quiet for as long as a call lasts, where it would be right at the ear. */
    private fun setVolume() {
        val volume = if (audio.mode == AudioManager.MODE_NORMAL) 1f else 0.1f
        player?.setVolume(volume, volume)
        main.removeCallbacks(followCalls)
        main.postDelayed(followCalls, 1000)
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
        main.removeCallbacks(followCalls)
        player?.release()
        player = null
        vibrator.cancel()
        audio.abandonAudioFocusRequest(focus)
        wakeLock?.takeIf { it.isHeld }?.release()
        wakeLock = null
    }

    private fun stopRinging() {
        silence()
        // First, or [check] could bring it back.
        AlertStore(this).ringing = null
        ringing = null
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
            if (!start(context, alert)) {
                AlertStore(context).ringing = null
                AlertNotifier(context).ringWithoutService(alert)
            }
        }

        /**
         * Goes on with an alarm that nobody has stopped if AURA was ended or the
         * phone restarted meanwhile. Call it on the main thread, where alarms
         * start and stop.
         */
        fun check(context: Context) {
            val state = AlertStore(context).ringing ?: return
            when {
                ringing != null -> AlertScheduler(context).watchRinging()
                state.timeLeft(System.currentTimeMillis()) > 0 -> ring(context, state.alert)
                else -> {
                    AlertStore(context).ringing = null
                    AlertNotifier(context).showMissedAlarm(state.alert)
                }
            }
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
                logFailure(TAG, "Android refused to start the ringing service", e)
                false
            }
        }

        fun stopIfRingingFor(context: Context, items: Set<String>) {
            val store = AlertStore(context)
            if (store.ringing?.alert?.itemId in items) store.ringing = null
            if (ringing?.itemId in items) stopAny(context) else changed()
        }

        fun stopAny(context: Context) {
            // By name, because another one may take over at this moment.
            ringing?.let { context.startService(intent(context, STOP, it)) }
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
    }
}
