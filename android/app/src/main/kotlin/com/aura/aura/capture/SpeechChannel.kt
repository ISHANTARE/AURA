package com.aura.aura.capture

import android.content.Context
import android.content.Intent
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.speech.RecognitionListener
import android.speech.RecognizerIntent
import android.speech.SpeechRecognizer
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.util.Locale

/** The other end of `speech_channel.dart`: the phone's own speech service. */
class SpeechChannel(private val context: Context, messenger: BinaryMessenger) {

    private val main = Handler(Looper.getMainLooper())
    private var events: EventChannel.EventSink? = null
    private var recognizer: SpeechRecognizer? = null

    init {
        MethodChannel(messenger, "aura/speech").setMethodCallHandler { call, result ->
            when (call.method) {
                "start" -> if (SpeechRecognizer.isRecognitionAvailable(context)) {
                    start(call.argument<Int>("session")!!, call.argument("locale"))
                    result.success(null)
                } else {
                    result.error("speech", "This phone has no speech service.", null)
                }
                "stop" -> {
                    recognizer?.stopListening()
                    result.success(null)
                }
                "cancel" -> {
                    close()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
        EventChannel(messenger, "aura/speech/events").setStreamHandler(
            object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, sink: EventChannel.EventSink) {
                    events = sink
                }

                override fun onCancel(arguments: Any?) {
                    events = null
                }
            },
        )
    }

    /** Turns the microphone off. */
    fun close() {
        recognizer?.destroy()
        recognizer = null
    }

    private fun start(session: Int, locale: String?) {
        close()
        val new = SpeechRecognizer.createSpeechRecognizer(context)
        recognizer = new
        new.setRecognitionListener(Listener(session, new))
        new.startListening(
            Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH)
                .putExtra(
                    RecognizerIntent.EXTRA_LANGUAGE_MODEL,
                    RecognizerIntent.LANGUAGE_MODEL_FREE_FORM,
                )
                .putExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS, true)
                .putExtra(
                    RecognizerIntent.EXTRA_LANGUAGE,
                    locale ?: Locale.getDefault().toLanguageTag(),
                ),
        )
    }

    /** Every event carries the number of its recording, because it can be late. */
    private inner class Listener(
        private val session: Int,
        private val owner: SpeechRecognizer,
    ) : RecognitionListener {

        private var heard = ""

        private fun send(type: String, vararg values: Pair<String, Any>) {
            if (recognizer === owner) {
                events?.success(mapOf("type" to type, "session" to session, *values))
            }
        }

        private fun Bundle?.text(): String =
            this?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)?.firstOrNull().orEmpty()

        override fun onPartialResults(partialResults: Bundle?) {
            val text = partialResults.text()
            if (text.isEmpty()) return
            heard = text
            send("partial", "text" to text)
        }

        // Some speech services end with nothing although they had words before.
        override fun onResults(results: Bundle?) = end(results.text().ifEmpty { heard })

        override fun onError(error: Int) {
            val problem = when (error) {
                SpeechRecognizer.ERROR_NO_MATCH, SpeechRecognizer.ERROR_SPEECH_TIMEOUT -> {
                    return end(heard)
                }
                SpeechRecognizer.ERROR_INSUFFICIENT_PERMISSIONS -> "noPermission"
                SpeechRecognizer.ERROR_NETWORK,
                SpeechRecognizer.ERROR_NETWORK_TIMEOUT,
                SpeechRecognizer.ERROR_SERVER,
                SpeechRecognizer.ERROR_SERVER_DISCONNECTED -> "noConnection"
                SpeechRecognizer.ERROR_LANGUAGE_NOT_SUPPORTED,
                SpeechRecognizer.ERROR_LANGUAGE_UNAVAILABLE -> "language"
                else -> "other"
            }
            send("error", "problem" to problem)
            release()
        }

        private fun end(text: String) {
            if (text.isEmpty()) {
                send("error", "problem" to "nothingHeard")
            } else {
                send("result", "text" to text)
            }
            release()
        }

        /** Not from inside a call of the recognizer itself. */
        private fun release() {
            main.post { if (recognizer === owner) close() }
        }

        /** From about -2 dB for silence to 10 dB for a loud voice. */
        override fun onRmsChanged(rmsdB: Float) =
            send("level", "level" to ((rmsdB + 2) / 12).coerceIn(0f, 1f).toDouble())

        override fun onReadyForSpeech(params: Bundle?) = Unit
        override fun onBeginningOfSpeech() = Unit
        override fun onEndOfSpeech() = Unit
        override fun onBufferReceived(buffer: ByteArray?) = Unit
        override fun onEvent(eventType: Int, params: Bundle?) = Unit
    }
}
