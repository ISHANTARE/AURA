package com.aura.aura.capture

import android.annotation.SuppressLint
import android.app.PendingIntent
import android.os.Build
import android.service.quicksettings.Tile
import android.service.quicksettings.TileService

/** The tile in the quick settings. It opens the capture sheet. */
class CaptureTileService : TileService() {

    override fun onStartListening() {
        qsTile?.apply {
            // It is a button, not a switch.
            state = Tile.STATE_INACTIVE
            updateTile()
        }
    }

    override fun onClick() = if (isLocked) unlockAndRun(::openSheet) else openSheet()

    @SuppressLint("StartActivityAndCollapseDeprecated")
    private fun openSheet() {
        val intent = CaptureActivity.intent(this)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            startActivityAndCollapse(
                PendingIntent.getActivity(this, 0, intent, PendingIntent.FLAG_IMMUTABLE),
            )
        } else {
            @Suppress("DEPRECATION")
            startActivityAndCollapse(intent)
        }
    }
}
