package com.aura.aura.share

import android.os.Handler
import android.os.Looper
import com.aura.aura.AuraActivity
import io.flutter.embedding.android.FlutterActivityLaunchConfigs.BackgroundMode
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

/**
 * The page behind "Share to AURA", the other end of `share_channel.dart`. Any
 * app can open it, so nothing it is handed can be trusted.
 */
class ShareActivity : AuraActivity() {

    private val main = Handler(Looper.getMainLooper())
    private lateinit var content: SharedContent

    /** Its own, so that a slow file of an earlier share does not hold this one up. */
    private val worker = Executors.newSingleThreadExecutor()

    override fun getDartEntrypointFunctionName() = "shareMain"

    override fun getBackgroundMode() = BackgroundMode.opaque

    override fun shouldDestroyEngineWithHost() = true

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        content = SharedContent(applicationContext, intent)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger, "aura/share",
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "content" -> worker.execute {
                    val map = content.toMap()
                    main.post { result.success(map) }
                }
                "close" -> {
                    result.success(null)
                    finish()
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onDestroy() {
        if (::content.isInitialized) {
            content.cancel()
            worker.execute(content::deleteCopies)
        }
        worker.shutdown()
        super.onDestroy()
    }
}
