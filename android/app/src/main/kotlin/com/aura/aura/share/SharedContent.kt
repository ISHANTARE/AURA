package com.aura.aura.share

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.provider.OpenableColumns
import androidx.core.content.IntentCompat
import com.aura.aura.logFailure
import java.io.File
import java.io.IOException
import java.util.UUID

/** Reads what another app shared, and copies its files. Not for the main thread. */
class SharedContent(private val context: Context, private val intent: Intent) {

    private val shared = File(context.cacheDir, "shared")
    private val folder = File(shared, UUID.randomUUID().toString())

    /** Copying twice would be slow, and the first copy may be in use. */
    private val map: Map<String, Any> by lazy(::read)

    @Volatile
    private var isCancelled = false

    fun toMap() = map

    /** Ends the copying, which can take long if the file comes from the internet. */
    fun cancel() {
        isCancelled = true
    }

    fun deleteCopies() {
        folder.deleteRecursively()
    }

    private fun read(): Map<String, Any> {
        // Left behind if Android closed AURA in the middle.
        val yesterday = System.currentTimeMillis() - 24 * 60 * 60 * 1000
        shared.listFiles()?.filter { it.lastModified() < yesterday }
            ?.forEach { it.deleteRecursively() }

        val addresses = try {
            addresses()
        } catch (e: RuntimeException) {
            logFailure(TAG, "The share cannot be read", e)
            emptyList()
        }
        val files = addresses.take(MAX_FILES).mapNotNull(::copy)
        return mapOf(
            "text" to text(Intent.EXTRA_TEXT),
            "subject" to text(Intent.EXTRA_SUBJECT),
            "files" to files,
            "skipped" to addresses.size - files.size,
        )
    }

    private fun text(extra: String): String = try {
        intent.getCharSequenceExtra(extra)?.take(MAX_TEXT)?.toString().orEmpty()
    } catch (e: RuntimeException) {
        ""
    }

    private fun addresses(): List<Uri> = when (intent.action) {
        Intent.ACTION_SEND ->
            listOfNotNull(
                IntentCompat.getParcelableExtra(intent, Intent.EXTRA_STREAM, Uri::class.java),
            )
        Intent.ACTION_SEND_MULTIPLE ->
            IntentCompat.getParcelableArrayListExtra(
                intent, Intent.EXTRA_STREAM, Uri::class.java,
            ).orEmpty()
        else -> emptyList()
    }

    /** Returns null if the file is too large or cannot be read. */
    private fun copy(uri: Uri): Map<String, String>? {
        if (isCancelled || !isForeign(uri)) return null
        val name = nameOf(uri)
        val target = File(folder, UUID.randomUUID().toString())
        return try {
            folder.mkdirs()
            val input = context.contentResolver.openInputStream(uri) ?: return null
            input.use {
                target.outputStream().use { output ->
                    val buffer = ByteArray(64 * 1024)
                    var size = 0L
                    while (true) {
                        val count = input.read(buffer)
                        if (count < 0) break
                        size += count
                        if (size > MAX_BYTES) throw IOException("Too large")
                        if (isCancelled) throw IOException("Closed")
                        output.write(buffer, 0, count)
                    }
                }
            }
            mapOf(
                "path" to target.path,
                "name" to name,
                "mimeType" to (
                    context.contentResolver.getType(uri) ?: "application/octet-stream"
                    ),
            )
        } catch (e: IOException) {
            skip(target, e)
        } catch (e: RuntimeException) {
            // The other app can fail in any way it likes.
            skip(target, e)
        }
    }

    private fun skip(target: File, reason: Exception): Map<String, String>? {
        logFailure(TAG, "Not copied", reason)
        target.delete()
        return null
    }

    /**
     * An app could name one of AURA's own private files here and have it copied
     * to where it does not belong.
     */
    private fun isForeign(uri: Uri): Boolean {
        if (uri.scheme != "content") return false
        val authority = uri.authority?.substringAfterLast('@') ?: return false
        val owner = context.packageManager.resolveContentProvider(authority, 0)?.packageName
        return owner != context.packageName
    }

    private fun nameOf(uri: Uri): String {
        val name = try {
            context.contentResolver
                .query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
                ?.use { if (it.moveToFirst()) it.getString(0) else null }
        } catch (e: RuntimeException) {
            null
        }
        return (name ?: uri.lastPathSegment.orEmpty())
            .substringAfterLast('/').trim().takeLast(100).ifEmpty { "File" }
    }

    private companion object {
        const val TAG = "SharedContent"
        const val MAX_FILES = 10
        const val MAX_BYTES = 50L * 1024 * 1024
        const val MAX_TEXT = 100_000
    }
}
