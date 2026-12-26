package com.aura.aura.alerts

import android.content.Context
import android.content.SharedPreferences
import androidx.core.content.edit
import com.aura.aura.logFailure
import org.json.JSONArray
import org.json.JSONException
import org.json.JSONObject

/**
 * What the scheduler has to remember while the app is closed.
 *
 * It is kept in the storage that Android opens before the first unlock, so that
 * an alarm still rings after the phone has restarted during the night.
 */
class AlertStore(context: Context) {

    private val prefs: SharedPreferences = context
        .createDeviceProtectedStorageContext()
        .getSharedPreferences(FILE, Context.MODE_PRIVATE)

    var alerts: List<Alert>
        get() = read(ALERTS, Alert::fromJson)
        set(value) = write(ALERTS, value.map(Alert::toJson))

    var actions: List<AlertAction>
        get() = read(ACTIONS, AlertAction::fromJson)
        set(value) = write(ACTIONS, value.map(AlertAction::toJson))

    /** Items whose reminder came while Do Not Disturb was on. */
    var quietItems: Set<String>
        get() = prefs.getStringSet(QUIET, null).orEmpty().toSet()
        set(value) = prefs.edit(commit = true) { putStringSet(QUIET, value) }

    /** The alarm that rings, in case AURA or the phone goes off meanwhile. */
    var ringing: Ringing?
        get() = try {
            prefs.getString(RINGING, null)?.let { Ringing.fromJson(JSONObject(it)) }
        } catch (e: JSONException) {
            logFailure(TAG, "Unreadable $RINGING", e)
            null
        }
        set(value) = prefs.edit(commit = true) {
            putString(RINGING, value?.toJson()?.toString())
        }

    /** The time zone that the times in the database belong to. */
    var zone: String?
        get() = prefs.getString(ZONE, null)
        set(value) = prefs.edit(commit = true) { putString(ZONE, value) }

    /** When Dart last sent a complete plan. */
    var plannedAt: Long
        get() = prefs.getLong(PLANNED_AT, 0)
        set(value) = prefs.edit(commit = true) { putLong(PLANNED_AT, value) }

    private fun <T> read(key: String, parse: (JSONObject) -> T): List<T> = try {
        val array = JSONArray(prefs.getString(key, null) ?: "[]")
        List(array.length()) { parse(array.getJSONObject(it)) }
    } catch (e: JSONException) {
        // The next plan from Dart writes it again.
        logFailure(TAG, "Unreadable $key", e)
        emptyList()
    }

    private fun write(key: String, values: List<JSONObject>) =
        prefs.edit(commit = true) { putString(key, JSONArray(values).toString()) }

    private companion object {
        const val TAG = "AlertStore"
        const val FILE = "aura_alerts"
        const val ALERTS = "alerts"
        const val ACTIONS = "actions"
        const val QUIET = "quiet"
        const val RINGING = "ringing_alarm"
        const val ZONE = "zone"
        const val PLANNED_AT = "planned_at"
    }
}
