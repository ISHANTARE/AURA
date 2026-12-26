package com.aura.aura

import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Bundle
import com.aura.aura.alerts.AlarmActivity
import com.aura.aura.alerts.AlarmRingService
import com.aura.aura.alerts.AlertNotifier
import com.aura.aura.alerts.BackgroundWork
import com.aura.aura.capture.OrbService
import io.flutter.embedding.android.FlutterActivityLaunchConfigs.BackgroundMode
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/** The app itself. Notifications and the floating button open it with [openRoute]. */
class MainActivity : AuraActivity() {

    /** A screen that was asked for and that Dart has not opened yet. */
    private var waitingRoute: String? = null
    private var navigation: MethodChannel? = null

    override fun getBackgroundMode() = BackgroundMode.opaque

    override fun onCreate(savedInstanceState: Bundle?) {
        // Android brings an ended screen back with the intent of its first start.
        if (savedInstanceState == null) readRoute(intent)
        super.onCreate(savedInstanceState)
        // So that the user finds them in the settings of the phone.
        AlertNotifier(this)
    }

    override fun onStart() {
        super.onStart()
        AlarmRingService.check(this)
        // The way to stop an alarm if notifications are not allowed.
        AlarmRingService.ringing?.let { startActivity(AlarmActivity.intent(this, it)) }
        OrbService.check(this)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        BackgroundWork.app = alerts.channel
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        navigation = MethodChannel(messenger, "aura/navigation").apply {
            setMethodCallHandler { call, result ->
                if (call.method == "takeRoute") {
                    result.success(waitingRoute)
                    waitingRoute = null
                } else {
                    result.notImplemented()
                }
            }
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        // The next screen may have started already.
        if (BackgroundWork.app === alerts.channel) BackgroundWork.app = null
        navigation = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        readRoute(intent)
        if (waitingRoute != null) navigation?.invokeMethod("routeWaiting", null)
    }

    private fun readRoute(intent: Intent) {
        // Opened from the list of recent apps, with the intent of long ago.
        val isOld = intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0
        if (!isOld) intent.getStringExtra(EXTRA_ROUTE)?.let { waitingRoute = it }
    }

    companion object {
        private const val EXTRA_ROUTE = "aura.route"

        fun intentFor(context: Context, route: String): Intent =
            Intent(context, MainActivity::class.java)
                // Android tells pending intents apart by their action.
                .setAction("open:$route")
                .putExtra(EXTRA_ROUTE, route)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)

        fun openRoute(context: Context, route: String): PendingIntent =
            PendingIntent.getActivity(
                context,
                0,
                intentFor(context, route),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
    }
}
