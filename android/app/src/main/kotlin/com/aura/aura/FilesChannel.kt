package com.aura.aura

import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Handler
import android.os.Looper
import androidx.core.content.FileProvider
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.IOException
import java.util.concurrent.Executors

/** The other end of `files_channel.dart`. */
class FilesChannel(private val activity: AuraActivity, messenger: BinaryMessenger) {

    private val resolver = activity.applicationContext.contentResolver
    private val main = Handler(Looper.getMainLooper())

    init {
        MethodChannel(messenger, "aura/files").setMethodCallHandler { call, result ->
            when (call.method) {
                "saveText" -> save(call.argument("name")!!, call.argument("text")!!, result)
                "openText" -> open(result)
                "view" ->
                    result.success(view(call.argument("fileName")!!, call.argument("mimeType")!!))
                else -> result.notImplemented()
            }
        }
    }

    private fun save(name: String, text: String, result: MethodChannel.Result) {
        val dialog = Intent(Intent.ACTION_CREATE_DOCUMENT)
            .addCategory(Intent.CATEGORY_OPENABLE)
            .setType("application/json")
            .putExtra(Intent.EXTRA_TITLE, name)
        choose(dialog, result, ifCancelled = false) { uri ->
            val file = resolver.openOutputStream(uri, "wt") ?: throw IOException("No access")
            file.bufferedWriter().use { it.write(text) }
            true
        }
    }

    private fun open(result: MethodChannel.Result) {
        val dialog = Intent(Intent.ACTION_OPEN_DOCUMENT)
            .addCategory(Intent.CATEGORY_OPENABLE)
            // Many apps do not know the type of a JSON file.
            .setType("*/*")
        choose(dialog, result, ifCancelled = null) { uri ->
            val file = resolver.openInputStream(uri) ?: throw IOException("No access")
            val bytes = file.use { it.readNBytesCompat(MAX_BYTES + 1) }
            if (bytes.size > MAX_BYTES) throw IOException("The file is too large")
            bytes.toString(Charsets.UTF_8)
        }
    }

    private fun choose(
        dialog: Intent,
        result: MethodChannel.Result,
        ifCancelled: Any?,
        work: (Uri) -> Any?,
    ) {
        val isOpen = activity.openForResult(dialog) { answer ->
            val uri = answer?.data
            if (uri == null) {
                result.success(ifCancelled)
            } else {
                worker.execute {
                    try {
                        val value = work(uri)
                        main.post { result.success(value) }
                    } catch (e: IOException) {
                        main.post { result.error("files", e.message, null) }
                    } catch (e: RuntimeException) {
                        // Whatever another app does wrong must not end this one.
                        main.post { result.error("files", e.message, null) }
                    }
                }
            }
        }
        if (!isOpen) result.error("files", "This phone has no file manager.", null)
    }

    /** Opens a file of `shared_media`. Returns false if no app can show it. */
    private fun view(fileName: String, mimeType: String): Boolean {
        val folder = File(activity.getDir("flutter", Context.MODE_PRIVATE), "shared_media")
        val uri = FileProvider.getUriForFile(
            activity, "${activity.packageName}.files", File(folder, File(fileName).name),
        )
        return try {
            activity.startActivity(
                Intent(Intent.ACTION_VIEW)
                    .setDataAndType(uri, mimeType)
                    .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION),
            )
            true
        } catch (e: ActivityNotFoundException) {
            false
        }
    }

    private companion object {
        /** Thousands of items. More would not fit into the memory of old phones. */
        const val MAX_BYTES = 20 * 1024 * 1024
        val worker = Executors.newSingleThreadExecutor()

        /** Reads at most [limit] bytes. Android has this only since version 13. */
        fun java.io.InputStream.readNBytesCompat(limit: Int): ByteArray {
            val out = java.io.ByteArrayOutputStream()
            val buffer = ByteArray(DEFAULT_BUFFER_SIZE)
            while (out.size() < limit) {
                val count = read(buffer, 0, minOf(buffer.size, limit - out.size()))
                if (count < 0) break
                out.write(buffer, 0, count)
            }
            return out.toByteArray()
        }
    }
}
