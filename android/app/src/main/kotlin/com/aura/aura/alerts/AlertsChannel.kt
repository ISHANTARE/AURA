package com.aura.aura.alerts

import android.app.ActivityManager
import android.app.NotificationManager
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.provider.Settings
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.time.Instant
import java.time.ZoneId

/** The other end of `alerts_channel.dart`. */
class AlertsChannel(private val context: Context, engine: FlutterEngine) {

    val channel = MethodChannel(engine.dartExecutor.binaryMessenger, "aura/alerts")
    var onBackgroundDone: () -> Unit = {}

    private val scheduler = AlertScheduler(context)
    private val store = AlertStore(context)
    private val main = Handler(Looper.getMainLooper())

    init {
        channel.setMethodCallHandler(::onCall)
    }

    private fun onCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "replaceAll" -> onWorker(result) {
                scheduler.replaceAll(
                    call.argument<List<Map<*, *>>>("alerts")!!.map(Alert::fromMap),
                    call.argument<List<String>>("closed")!!.toSet(),
                )
                null
            }
            "pendingActions" -> onWorker(result) { store.actions.map(AlertAction::toMap) }
            "confirmActions" -> onWorker(result) {
                val ids = call.arguments<List<String>>()!!
                store.actions = store.actions.filter { it.id !in ids }
                null
            }
            "followTimeZone" -> onWorker(result) {
                followTimeZone(call.arguments<List<Number>>()!!.map(Number::toLong))
            }
            "confirmTimeZone" -> {
                store.zone = call.arguments()!!
                result.success(null)
            }
            "clear" -> onWorker(result) {
                scheduler.clear()
                null
            }
            "status" -> result.success(status())
            "openSettings" -> result.success(openSettings(call.arguments()!!))
            "backgroundDone" -> {
                result.success(null)
                onBackgroundDone()
            }
            else -> result.notImplemented()
        }
    }

    private fun onWorker(result: MethodChannel.Result, work: () -> Any?) =
        AlertScheduler.worker.execute {
            try {
                val value = work()
                main.post { result.success(value) }
            } catch (e: RuntimeException) {
                main.post { result.error("alerts", e.message, null) }
            }
        }

    private fun status(): Map<String, Boolean> {
        val notifications = context.getSystemService(NotificationManager::class.java)
        val notifier = AlertNotifier(context)
        val power = context.getSystemService(PowerManager::class.java)
        return mapOf(
            "notifications" to (notifier.canShowReminders() && notifier.canShowAlarms()),
            "exactAlarms" to scheduler.canBeExact(),
            "fullScreen" to (
                Build.VERSION.SDK_INT < Build.VERSION_CODES.UPSIDE_DOWN_CAKE ||
                    notifications.canUseFullScreenIntent()
                ),
            "unrestrictedBattery" to
                power.isIgnoringBatteryOptimizations(context.packageName),
            "background" to !isHeldBack(context),
        )
    }

    /** Returns whether a page could be opened. */
    private fun openSettings(page: String): Boolean {
        val app = Uri.fromParts("package", context.packageName, null)
        val intent = when {
            page == "exactAlarms" && Build.VERSION.SDK_INT >= Build.VERSION_CODES.S ->
                Intent(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM, app)
            page == "fullScreen" &&
                Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE ->
                Intent(Settings.ACTION_MANAGE_APP_USE_FULL_SCREEN_INTENT, app)
            page == "app" ->
                Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, app)
            page == "battery" ->
                Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS)
            page == "reminderSound" ->
                Intent(Settings.ACTION_CHANNEL_NOTIFICATION_SETTINGS)
                    .putExtra(Settings.EXTRA_APP_PACKAGE, context.packageName)
                    .putExtra(Settings.EXTRA_CHANNEL_ID, AlertNotifier.REMINDERS)
            else ->
                Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                    .putExtra(Settings.EXTRA_APP_PACKAGE, context.packageName)
        }
        val fallback = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, app)
        return listOf(intent, fallback).any {
            try {
                context.startActivity(it.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                true
            } catch (e: ActivityNotFoundException) {
                false
            }
        }
    }

    /**
     * If the phone is in another time zone than the one that Dart confirmed
     * last, returns it and [times] with the same clock time in it.
     */
    private fun followTimeZone(times: List<Long>): Map<String, Any>? {
        val new = ZoneId.systemDefault()
        val old = store.zone
        if (old == null) store.zone = new.id
        if (old == null || old == new.id) return null
        val moved = times.map {
            Instant.ofEpochMilli(it).atZone(ZoneId.of(old))
                .withZoneSameLocal(new).toInstant().toEpochMilli()
        }
        return mapOf("zone" to new.id, "times" to moved)
    }
}

/**
 * Whether the user chose "Restricted" in the battery settings. Android then
 * holds back every alert except alarms, and refuses services without a word.
 */
fun isHeldBack(context: Context): Boolean =
    Build.VERSION.SDK_INT >= Build.VERSION_CODES.P &&
        context.getSystemService(ActivityManager::class.java).isBackgroundRestricted
