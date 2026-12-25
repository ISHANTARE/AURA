package com.aura.aura.alerts

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.media.RingtoneManager
import android.net.Uri
import android.os.SystemClock
import android.text.format.DateUtils
import androidx.core.app.NotificationCompat
import com.aura.aura.MainActivity
import com.aura.aura.R

/** Builds and shows every notification about an item. */
class AlertNotifier(private val context: Context) {

    private val manager = context.getSystemService(NotificationManager::class.java)

    init {
        // An alert can come before the app was ever opened, after a restore.
        if (!hasChannels) createChannels()
        hasChannels = true
    }

    /** One channel for each kind, so that the user can mute them separately. */
    private fun createChannels() {
        fun channel(id: String, name: Int, description: Int, importance: Int) =
            NotificationChannel(id, context.getString(name), importance).apply {
                this.description = context.getString(description)
            }

        val alarmSound = AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_ALARM)
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
            .build()
        val high = NotificationManager.IMPORTANCE_HIGH
        val normal = NotificationManager.IMPORTANCE_DEFAULT
        manager.createNotificationChannels(
            listOf(
                channel(REMINDERS, R.string.channel_reminders, R.string.channel_reminders_text, high)
                    .apply { enableVibration(true) },
                // AlarmRingService plays the sound.
                channel(ALARMS, R.string.channel_alarms, R.string.channel_alarms_text, high)
                    .apply {
                        setSound(null, null)
                        lockscreenVisibility = Notification.VISIBILITY_PUBLIC
                    },
                channel(
                    ALARMS_BACKUP,
                    R.string.channel_alarms_backup,
                    R.string.channel_alarms_backup_text,
                    high,
                ).apply {
                    setSound(
                        RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM), alarmSound,
                    )
                    enableVibration(true)
                },
                channel(BRIEFING, R.string.channel_briefing, R.string.channel_briefing_text, normal),
                channel(NUDGES, R.string.channel_nudges, R.string.channel_nudges_text, normal),
            ),
        )
        // Left over from versions before 2.2.
        manager.notificationChannels
            .filter { it.id.startsWith("aura_") && it.id != ORB }
            .forEach { manager.deleteNotificationChannel(it.id) }
    }

    fun show(alert: Alert, isLate: Boolean) {
        val channel = when (alert.kind) {
            AlertKind.BRIEFING -> BRIEFING
            AlertKind.NUDGE -> NUDGES
            else -> REMINDERS
        }
        val body = if (isLate) lateText(alert) else alert.body
        val builder = base(channel, alert)
            .setContentText(body)
            .setStyle(NotificationCompat.BigTextStyle().bigText(body))
            .setAutoCancel(true)
        if (alert.kind == AlertKind.REMINDER) {
            builder
                .setCategory(NotificationCompat.CATEGORY_REMINDER)
                .addAction(0, context.getString(R.string.action_done), button(alert, 0))
                .addAction(0, context.getString(R.string.action_10_minutes), button(alert, 10))
                .addAction(0, context.getString(R.string.action_1_hour), button(alert, 60))
        }
        manager.notify(tagOf(alert), ID, builder.build())
    }

    /** The notification of a ringing alarm. On a locked phone it opens full screen. */
    fun ringing(alert: Alert): Notification = ringing(
        alert,
        ALARMS,
        stop = AlarmRingService.pendingIntent(context, AlarmRingService.STOP, alert),
        snooze = AlarmRingService.pendingIntent(context, AlarmRingService.SNOOZE, alert),
    ).build()

    private fun ringing(
        alert: Alert,
        channel: String,
        stop: PendingIntent,
        snooze: PendingIntent,
    ): NotificationCompat.Builder =
        base(channel, alert)
            .setContentText(context.getString(R.string.alarm_ringing))
            .setCategory(NotificationCompat.CATEGORY_ALARM)
            .setPriority(NotificationCompat.PRIORITY_MAX)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setOngoing(true)
            // On Android 14 and later it can be swiped away. That means Stop.
            .setDeleteIntent(stop)
            .setContentIntent(AlarmActivity.pendingIntent(context, alert))
            .setFullScreenIntent(AlarmActivity.pendingIntent(context, alert), true)
            .addAction(0, context.getString(R.string.action_snooze), snooze)
            .addAction(0, context.getString(R.string.action_stop), stop)

    /**
     * If Android refuses the ringing service, the notification itself rings.
     * Android removes it in the end, and then says so like after a swipe. Its
     * buttons do not need the service either.
     */
    fun ringWithoutService(alert: Alert) {
        val isSilent = alert.soundUri == ""
        if (isSilent) {
            manager.createNotificationChannel(
                NotificationChannel(
                    ALARMS_BACKUP_SILENT,
                    context.getString(R.string.channel_alarms_backup_silent),
                    NotificationManager.IMPORTANCE_HIGH,
                ).apply {
                    description = context.getString(R.string.channel_alarms_backup_text)
                    setSound(null, null)
                    enableVibration(true)
                },
            )
        }
        val notification = ringing(
            alert,
            if (isSilent) ALARMS_BACKUP_SILENT else ALARMS_BACKUP,
            stop = broadcast(alert, AlertReceiver.RANG),
            snooze = button(alert, AlarmRingService.SNOOZE_MINUTES),
        ).setTimeoutAfter(Ringing.RING_FOR).build()
        notification.flags = notification.flags or Notification.FLAG_INSISTENT
        manager.notify(tagOf(alert), ID, notification)
    }

    /** Whether [alert] rings through [ringWithoutService] now. */
    fun ringsWithoutService(alert: Alert): Boolean = manager.activeNotifications.any {
        it.tag == tagOf(alert) &&
            it.notification.channelId in setOf(ALARMS_BACKUP, ALARMS_BACKUP_SILENT)
    }

    /** The user stopped [alert], or nobody did for as long as it rings. */
    fun rangWithoutService(alert: Alert, startedAt: Long) {
        if (SystemClock.elapsedRealtime() - startedAt < Ringing.RING_FOR) {
            dismiss(alert)
        } else {
            showMissedAlarm(alert)
        }
        AlarmRingService.changed()
    }

    /** Whether the user would see a ringing alarm, and could stop it. */
    fun canShowAlarms(): Boolean = manager.areNotificationsEnabled() &&
        manager.getNotificationChannel(ALARMS)?.importance !=
        NotificationManager.IMPORTANCE_NONE

    fun canShowReminders(): Boolean = manager.areNotificationsEnabled() &&
        manager.getNotificationChannel(REMINDERS)?.importance !=
        NotificationManager.IMPORTANCE_NONE

    fun showMissedAlarm(alert: Alert) = manager.notify(
        tagOf(alert),
        ID,
        base(REMINDERS, alert)
            .setContentTitle(context.getString(R.string.alarm_missed, alert.title))
            .setContentText(context.getString(R.string.was_due, dateOf(alert.at)))
            .setAutoCancel(true)
            .build(),
    )

    fun showQuietSummary(items: Set<String>) {
        val waiting = manager.activeNotifications
            .filter { it.tag in items }
            .mapNotNull { it.notification.extras.getCharSequence(Notification.EXTRA_TITLE) }
        if (waiting.isEmpty()) return
        val style = NotificationCompat.InboxStyle()
        waiting.forEach(style::addLine)
        manager.notify(
            "quiet",
            ID,
            NotificationCompat.Builder(context, REMINDERS)
                .setSmallIcon(R.drawable.ic_notification)
                .setColor(context.getColor(R.color.aura_primary))
                .setContentTitle(
                    context.resources.getQuantityString(
                        R.plurals.quiet_summary, waiting.size, waiting.size,
                    ),
                )
                .setContentText(waiting.joinToString())
                .setStyle(style)
                .setContentIntent(MainActivity.openRoute(context, "/"))
                .setAutoCancel(true)
                .build(),
        )
    }

    fun dismiss(itemId: String) = manager.cancel(itemId, ID)

    fun dismiss(alert: Alert) = manager.cancel(tagOf(alert), ID)

    /** Notifications of a running service stay until it stops. */
    fun dismissAll() = manager.cancelAll()

    private fun base(channel: String, alert: Alert) =
        NotificationCompat.Builder(context, channel)
            .setSmallIcon(R.drawable.ic_notification)
            .setColor(context.getColor(R.color.aura_primary))
            .setContentTitle(alert.title)
            .setContentIntent(MainActivity.openRoute(context, alert.route))
            .setWhen(alert.at)
            .setShowWhen(true)

    private fun tagOf(alert: Alert) = alert.itemId ?: alert.kind.name

    private fun lateText(alert: Alert): String {
        val dueAt = alert.dueAt ?: return alert.body
        val date = dateOf(dueAt, withTime = !alert.isAllDay)
        return when (alert.lateness(System.currentTimeMillis())) {
            Lateness.STILL_RIGHT -> alert.body
            Lateness.STILL_AHEAD -> date
            Lateness.OVER -> context.getString(R.string.was_due, date)
        }
    }

    private fun dateOf(at: Long, withTime: Boolean = true): String = DateUtils.formatDateTime(
        context,
        at,
        DateUtils.FORMAT_SHOW_DATE or DateUtils.FORMAT_SHOW_WEEKDAY or
            DateUtils.FORMAT_ABBREV_ALL or if (withTime) DateUtils.FORMAT_SHOW_TIME else 0,
    )

    /** "Done" for 0 minutes, else "Snooze". */
    private fun button(alert: Alert, minutes: Int): PendingIntent = broadcast(
        alert,
        if (minutes == 0) AlertReceiver.DONE else AlertReceiver.SNOOZE,
        minutes,
    )

    private fun broadcast(alert: Alert, action: String, minutes: Int = 0): PendingIntent =
        PendingIntent.getBroadcast(
            context,
            minutes,
            Intent(context, AlertReceiver::class.java)
                .setAction(action)
                .setData(Uri.fromParts("alert", alert.id, null))
                .putExtra(AlertReceiver.EXTRA_ALERT, alert.toJson().toString())
                .putExtra(AlertReceiver.EXTRA_MINUTES, minutes)
                .putExtra(AlertReceiver.EXTRA_STARTED, SystemClock.elapsedRealtime())
                .addFlags(Intent.FLAG_RECEIVER_FOREGROUND),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

    companion object {
        const val REMINDERS = "reminders"
        const val ALARMS = "alarms"
        private const val ALARMS_BACKUP = "alarms_backup"
        private const val ALARMS_BACKUP_SILENT = "alarms_backup_silent"
        private const val BRIEFING = "briefing"
        private const val NUDGES = "nudges"
        const val ORB = "aura_overlay_channel"

        /** Notifications of items differ by tag, not by number. */
        const val ID = 1

        /** Creating them again changes nothing, but takes time. */
        @Volatile
        private var hasChannels = false
    }
}
