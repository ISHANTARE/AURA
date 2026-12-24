package com.aura.aura

import android.content.ActivityNotFoundException
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.net.Uri
import android.os.Bundle
import android.provider.DocumentsContract
import android.util.Log
import android.widget.Toast
import com.aura.aura.alerts.AlertsChannel
import com.aura.aura.capture.OrbChannel
import com.aura.aura.capture.OrbService
import com.aura.aura.capture.SpeechChannel
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.FlutterShellArgs
import kotlin.concurrent.thread

/**
 * What the three screens written in Dart share: the app, the capture sheet and
 * the share sheet. Each runs in a Flutter engine of its own.
 */
abstract class AuraActivity : FlutterActivity() {

    protected lateinit var alerts: AlertsChannel
        private set
    private var speech: SpeechChannel? = null

    private var requestCode = 0
    private var onResult: ((Intent?) -> Unit)? = null

    /** The request that makes a new, still empty file, or 0. */
    private var newFile = 0

    /** The same of an earlier screen that Android ended while the user chose. */
    private var lostFile = 0

    // Other apps can start some of these screens. What they put into the intent
    // must not decide which Dart code runs.
    override fun getInitialRoute() = "/"
    override fun getCachedEngineId(): String? = null
    override fun getCachedEngineGroupId(): String? = null
    override fun getDartEntrypointArgs(): List<String>? = null
    override fun getFlutterShellArgs(): FlutterShellArgs {
        val isDebug = applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE != 0
        // "flutter run" needs them.
        return if (isDebug) super.getFlutterShellArgs() else FlutterShellArgs(arrayOf())
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        alerts = AlertsChannel(applicationContext, flutterEngine)
        speech = SpeechChannel(this, messenger)
        OrbChannel(applicationContext, messenger)
        SoundChannel(this, messenger)
        FilesChannel(this, messenger)
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        speech?.close()
        speech = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        lostFile = savedInstanceState?.getInt(NEW_FILE) ?: 0
    }

    override fun onSaveInstanceState(outState: Bundle) {
        super.onSaveInstanceState(outState)
        outState.putInt(NEW_FILE, if (onResult == null) lostFile else newFile)
    }

    override fun onStart() {
        super.onStart()
        OrbService.onScreenShown()
    }

    override fun onStop() {
        OrbService.onScreenHidden()
        super.onStop()
    }

    /**
     * Opens a screen of another app and hands its answer to [onResult], or null
     * if the user goes back. Returns false if no app can do it.
     */
    fun openForResult(intent: Intent, onResult: (Intent?) -> Unit): Boolean {
        // Only one can be open. An older one was lost with its screen.
        this.onResult?.invoke(null)
        this.onResult = onResult
        val request = FIRST_REQUEST + ++requestCode
        newFile = if (intent.action == Intent.ACTION_CREATE_DOCUMENT) request else 0
        return try {
            @Suppress("DEPRECATION")
            startActivityForResult(intent, request)
            true
        } catch (e: ActivityNotFoundException) {
            this.onResult = null
            false
        }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        @Suppress("DEPRECATION")
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == lostFile) {
            lostFile = 0
            if (resultCode == RESULT_OK) data?.data?.let(::discard)
            return
        }
        if (requestCode != FIRST_REQUEST + this.requestCode) return
        val answer = onResult ?: return
        onResult = null
        answer(if (resultCode == RESULT_OK) data else null)
    }

    /** An empty file would look like a backup. */
    private fun discard(file: Uri) {
        Toast.makeText(this, R.string.not_saved, Toast.LENGTH_LONG).show()
        val resolver = applicationContext.contentResolver
        thread {
            try {
                DocumentsContract.deleteDocument(resolver, file)
            } catch (e: Exception) {
                // Whatever the app that keeps the file does wrong.
                Log.w("AuraActivity", "The empty file stays", e)
            }
        }
    }

    private companion object {
        const val NEW_FILE = "aura.newFile"

        /** Above the numbers that plugins use. */
        const val FIRST_REQUEST = 5000
    }
}
