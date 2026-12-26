package com.aura.aura.capture

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.provider.Settings
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/** The other end of `orb_channel.dart`. */
class OrbChannel(context: Context, messenger: BinaryMessenger) {

    init {
        val store = OrbStore(context)
        MethodChannel(messenger, "aura/orb").setMethodCallHandler { call, result ->
            when (call.method) {
                "isOn" -> result.success(store.isOn)
                "isAllowed" -> result.success(Settings.canDrawOverlays(context))
                "openPermission" -> {
                    context.startActivity(
                        Intent(
                            Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                            Uri.fromParts("package", context.packageName, null),
                        ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
                    )
                    result.success(null)
                }
                "turnOn" -> {
                    store.color = call.arguments<Number>()!!.toInt()
                    store.isOn = Settings.canDrawOverlays(context)
                    result.success(OrbService.restore(context))
                }
                "turnOff" -> {
                    store.isOn = false
                    context.stopService(Intent(context, OrbService::class.java))
                    result.success(null)
                }
                "setColor" -> {
                    store.color = call.arguments<Number>()!!.toInt()
                    OrbService.onColorChanged()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }
}

/** What the floating button has to know when the phone starts, without Dart. */
class OrbStore(context: Context) {

    private val prefs = context.getSharedPreferences("aura_orb_prefs", Context.MODE_PRIVATE)

    var isOn: Boolean
        get() = prefs.getBoolean("orb_enabled", false)
        set(value) = prefs.edit().putBoolean("orb_enabled", value).apply()

    var color: Int
        get() = prefs.getInt("color", 0xFF8276F2.toInt())
        set(value) = prefs.edit().putInt("color", value).apply()

    var isRight: Boolean
        get() = prefs.getBoolean("right", true)
        set(value) = prefs.edit().putBoolean("right", value).apply()

    /** From 0 at the top to 1 at the bottom, so that it fits after a rotation. */
    var height: Float
        get() = prefs.getFloat("height", 0.4f)
        set(value) = prefs.edit().putFloat("height", value).apply()
}
