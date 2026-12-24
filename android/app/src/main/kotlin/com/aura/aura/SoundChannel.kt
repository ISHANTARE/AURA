package com.aura.aura

import android.content.Intent
import android.media.RingtoneManager
import android.net.Uri
import androidx.core.content.IntentCompat
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.IOException

/** The other end of `sound_channel.dart`. */
class SoundChannel(private val activity: AuraActivity, messenger: BinaryMessenger) {

    init {
        MethodChannel(messenger, "aura/sounds").setMethodCallHandler { call, result ->
            when (call.method) {
                "pick" -> pick(call.argument("current"), result)
                "title" -> result.success(title(call.argument("sound")))
                else -> result.notImplemented()
            }
        }
    }

    private fun pick(current: String?, result: MethodChannel.Result) {
        // The address of "Default" stays right when the user changes the default.
        val default = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM)
        val sound = if (current == null) default else current.ifEmpty { null }?.let(Uri::parse)
        val picker = Intent(RingtoneManager.ACTION_RINGTONE_PICKER)
            .putExtra(RingtoneManager.EXTRA_RINGTONE_TYPE, RingtoneManager.TYPE_ALARM)
            .putExtra(RingtoneManager.EXTRA_RINGTONE_SHOW_DEFAULT, true)
            .putExtra(RingtoneManager.EXTRA_RINGTONE_DEFAULT_URI, default)
            .putExtra(RingtoneManager.EXTRA_RINGTONE_SHOW_SILENT, true)
            .putExtra(RingtoneManager.EXTRA_RINGTONE_EXISTING_URI, sound)
        val isOpen = activity.openForResult(picker) { answer ->
            if (answer == null) {
                result.success(null)
            } else {
                val picked = IntentCompat.getParcelableExtra(
                    answer, RingtoneManager.EXTRA_RINGTONE_PICKED_URI, Uri::class.java,
                )
                when {
                    picked == null -> result.success(mapOf("sound" to ""))
                    picked == default -> result.success(mapOf("sound" to null))
                    canRead(picked) ->
                        result.success(mapOf("sound" to picked.toString()))
                    else -> result.error("unreadable", "AURA may not play this sound.", null)
                }
            }
        }
        if (!isOpen) result.error("no_picker", "This phone has no list of sounds.", null)
    }

    /** Some phones offer music that an app without access to files cannot play. */
    private fun canRead(sound: Uri): Boolean = try {
        activity.contentResolver.openAssetFileDescriptor(sound, "r")?.close()
        true
    } catch (e: IOException) {
        false
    } catch (e: RuntimeException) {
        // Not allowed, or an address that this phone does not understand.
        false
    }

    /** The name of a sound, or null if the phone no longer has it. */
    private fun title(sound: String?): String? = try {
        val uri = sound?.let(Uri::parse)
            ?: RingtoneManager.getActualDefaultRingtoneUri(activity, RingtoneManager.TYPE_ALARM)
        RingtoneManager.getRingtone(activity, uri)?.getTitle(activity)
    } catch (e: RuntimeException) {
        null
    }
}
