package com.aura.aura.alerts

import android.content.Context
import android.os.Handler
import android.os.Looper
import android.os.UserManager
import android.util.Log
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel

/**
 * Lets Dart save notification buttons and plan the alerts again.
 *
 * If the app is open, it does the work. Otherwise a second Flutter engine
 * without a screen runs `backgroundMain` in `main.dart` and closes again.
 */
object BackgroundWork {

    /** The channel of the running app, set while its engine is alive. */
    var app: MethodChannel? = null

    private const val TAG = "BackgroundWork"
    private const val TIMEOUT = 30_000L

    private val main = Handler(Looper.getMainLooper())
    private val waiting = mutableListOf<() -> Unit>()
    private var engine: FlutterEngine? = null
    private var isRunning = false
    private var runAgain = false
    private val timeout = Runnable { finish() }

    /** Can be called on any thread. */
    fun run(context: Context) {
        val appContext = context.applicationContext
        // The database is locked until the phone was unlocked once.
        if (!appContext.getSystemService(UserManager::class.java).isUserUnlocked) return
        main.post { start(appContext) }
    }

    /** Calls [action] when the running work is done, or at once. Main thread only. */
    fun whenDone(action: () -> Unit) {
        if (isRunning) waiting += action else action()
    }

    private fun start(context: Context) {
        if (isRunning) {
            runAgain = true
            return
        }
        isRunning = true
        main.postDelayed(timeout, TIMEOUT)
        val app = app ?: return startEngine(context)
        app.invokeMethod(
            "sync",
            null,
            object : MethodChannel.Result {
                override fun success(result: Any?) = finished(context)
                override fun error(code: String, message: String?, details: Any?) =
                    finished(context)

                // The app has not finished starting.
                override fun notImplemented() = startEngine(context)
            },
        )
    }

    private fun startEngine(context: Context) {
        val loader = FlutterInjector.instance().flutterLoader()
        loader.startInitialization(context)
        loader.ensureInitializationCompleteAsync(context, null, main) {
            if (!isRunning) return@ensureInitializationCompleteAsync
            engine = FlutterEngine(context).also {
                AlertsChannel(context, it).onBackgroundDone = { finished(context) }
                it.dartExecutor.executeDartEntrypoint(
                    DartExecutor.DartEntrypoint(loader.findAppBundlePath(), "backgroundMain"),
                )
            }
        }
    }

    private fun finished(context: Context) {
        val again = runAgain
        if (again) {
            close()
            start(context)
        } else {
            finish()
        }
    }

    private fun finish() {
        close()
        waiting.toList().also { waiting.clear() }.forEach { it() }
    }

    private fun close() {
        main.removeCallbacks(timeout)
        isRunning = false
        runAgain = false
        val old = engine ?: return
        engine = null
        // Not from inside a message of the engine itself.
        main.post {
            old.destroy()
            Log.d(TAG, "Background work finished")
        }
    }
}
