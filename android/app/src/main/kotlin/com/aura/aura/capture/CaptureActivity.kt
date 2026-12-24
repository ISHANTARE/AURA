package com.aura.aura.capture

import android.content.Context
import android.content.Intent
import com.aura.aura.AuraActivity
import io.flutter.embedding.android.FlutterActivityLaunchConfigs.BackgroundMode
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * The capture sheet over other apps, opened by the floating button, the tile
 * and the app shortcut.
 *
 * Starting Flutter takes a moment. So while the floating button is on, its
 * engine stays alive between two uses and the sheet opens at once.
 */
class CaptureActivity : AuraActivity() {

    private var channel: MethodChannel? = null

    /** Whether this screen uses the engine that stays alive. */
    private var isShared = false

    override fun getDartEntrypointFunctionName() = "captureMain"

    override fun getBackgroundMode() = BackgroundMode.transparent

    override fun provideFlutterEngine(context: Context): FlutterEngine? {
        // Otherwise a sheet that is closing would take the engine of the next.
        isShared = OrbService.isRunning
        if (!isShared) return null
        return engine ?: FlutterEngine(context.applicationContext).also { engine = it }
    }

    override fun shouldDestroyEngineWithHost() = !isShared || !OrbService.isRunning

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        open = this
        channel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger, "aura/capture",
        ).apply {
            setMethodCallHandler { call, result ->
                if (call.method == "close") {
                    result.success(null)
                    finish()
                } else {
                    result.notImplemented()
                }
            }
            // It still shows what it showed last time.
            if (flutterEngine.dartExecutor.isExecutingDart) invokeMethod("opened", null)
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        channel?.invokeMethod("opened", null)
    }

    override fun onDestroy() {
        super.onDestroy()
        // It was destroyed together with this screen.
        if (isShared && !OrbService.isRunning) engine = null
        if (open === this) open = null
    }

    companion object {
        private var engine: FlutterEngine? = null
        private var open: CaptureActivity? = null

        /** Frees the memory when the floating button goes away. */
        fun releaseEngine() {
            if (open != null) return
            engine?.destroy()
            engine = null
        }

        fun intent(context: Context): Intent =
            Intent(context, CaptureActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
    }
}
