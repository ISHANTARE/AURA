package com.aura.aura.capture

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.content.res.Configuration
import android.graphics.PixelFormat
import android.os.Build
import android.os.IBinder
import android.os.UserManager
import android.provider.Settings
import android.view.Gravity
import android.view.MotionEvent
import android.view.View
import android.view.ViewConfiguration
import android.view.WindowManager
import android.view.WindowManager.LayoutParams
import androidx.core.app.NotificationCompat
import androidx.core.app.ServiceCompat
import androidx.core.content.ContextCompat
import com.aura.aura.MainActivity
import com.aura.aura.R
import com.aura.aura.alerts.AlertNotifier
import com.aura.aura.logFailure
import kotlin.math.hypot

/**
 * Keeps the floating button over other apps. A tap opens the capture sheet, a
 * long press opens AURA, and it can be dragged to either side.
 *
 * It runs only if the user switched it on, and hides while AURA is open.
 */
class OrbService : Service() {

    private lateinit var windows: WindowManager
    private lateinit var store: OrbStore
    private var orb: OrbView? = null
    private lateinit var place: LayoutParams

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        windows = getSystemService(WindowManager::class.java)
        store = OrbStore(this)
        try {
            ServiceCompat.startForeground(
                this,
                NOTIFICATION,
                notification(),
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
                    ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE
                } else {
                    0
                },
            )
        } catch (e: RuntimeException) {
            // Android does not allow it at this moment.
            logFailure(TAG, "Not started", e)
            return stopSelf()
        }
        if (!store.isOn || !Settings.canDrawOverlays(this)) return stopSelf()
        running = this
        show()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == TURN_OFF) {
            store.isOn = false
            stopSelf()
        }
        return START_STICKY
    }

    override fun onDestroy() {
        orb?.let(windows::removeView)
        orb = null
        if (running === this) running = null
        CaptureActivity.releaseEngine()
        super.onDestroy()
    }

    override fun onConfigurationChanged(newConfig: Configuration) {
        super.onConfigurationChanged(newConfig)
        orb?.let {
            rest()
            windows.updateViewLayout(it, place)
        }
    }

    private fun show() {
        val view = OrbView(this).apply {
            setColor(store.color)
            setOnClickListener { startActivity(CaptureActivity.intent(context)) }
            setOnLongClickListener {
                startActivity(MainActivity.intentFor(context, "/"))
                true
            }
            setOnTouchListener(Drag())
        }
        val size = resources.getDimensionPixelSize(R.dimen.orb_window)
        place = LayoutParams(
            size,
            size,
            LayoutParams.TYPE_APPLICATION_OVERLAY,
            LayoutParams.FLAG_NOT_FOCUSABLE,
            PixelFormat.TRANSLUCENT,
        ).apply { title = getString(R.string.app_name) }
        rest()
        try {
            windows.addView(view, place)
            orb = view
            updateVisibility()
        } catch (e: RuntimeException) {
            // The permission was taken away a moment ago.
            logFailure(TAG, "Not shown", e)
            stopSelf()
        }
    }

    private fun updateVisibility() {
        orb?.visibility = if (openScreens > 0) View.GONE else View.VISIBLE
    }

    private val screenHeight get() = resources.displayMetrics.heightPixels - place.height
    private val screenWidth get() = resources.displayMetrics.widthPixels - place.width

    /** Puts it at the edge where the user left it. */
    private fun rest() {
        place.gravity = Gravity.TOP or if (store.isRight) Gravity.RIGHT else Gravity.LEFT
        place.x = 0
        place.y = (store.height * screenHeight).toInt()
    }

    private inner class Drag : View.OnTouchListener {
        private val slop = ViewConfiguration.get(this@OrbService).scaledTouchSlop
        private var isDragging = false
        private var touchX = 0f
        private var touchY = 0f
        private var startX = 0
        private var startY = 0

        /** Taps and long presses are left to the view itself. */
        @Suppress("ClickableViewAccessibility")
        override fun onTouch(view: View, event: MotionEvent): Boolean {
            when (event.actionMasked) {
                MotionEvent.ACTION_DOWN -> {
                    isDragging = false
                    touchX = event.rawX
                    touchY = event.rawY
                    startX = if (store.isRight) screenWidth else 0
                    startY = place.y
                }
                MotionEvent.ACTION_MOVE -> {
                    val x = event.rawX - touchX
                    val y = event.rawY - touchY
                    if (!isDragging && hypot(x, y) > slop) {
                        isDragging = true
                        val cancel = MotionEvent.obtain(event)
                        cancel.action = MotionEvent.ACTION_CANCEL
                        view.onTouchEvent(cancel)
                        cancel.recycle()
                    }
                    if (isDragging) {
                        place.gravity = Gravity.TOP or Gravity.LEFT
                        place.x = (startX + x.toInt()).coerceIn(0, screenWidth)
                        place.y = (startY + y.toInt()).coerceIn(0, screenHeight)
                        windows.updateViewLayout(view, place)
                    }
                }
                MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL -> if (isDragging) {
                    isDragging = false
                    store.isRight = place.x > screenWidth / 2
                    store.height = place.y.toFloat() / screenHeight
                    rest()
                    windows.updateViewLayout(view, place)
                    return true
                }
            }
            return isDragging
        }
    }

    private fun notification(): Notification {
        getSystemService(NotificationManager::class.java).createNotificationChannel(
            NotificationChannel(
                AlertNotifier.ORB,
                getString(R.string.channel_orb),
                NotificationManager.IMPORTANCE_MIN,
            ).apply {
                description = getString(R.string.channel_orb_text)
                setShowBadge(false)
            },
        )
        val turnOff = PendingIntent.getService(
            this,
            0,
            Intent(this, OrbService::class.java).setAction(TURN_OFF),
            PendingIntent.FLAG_IMMUTABLE,
        )
        return NotificationCompat.Builder(this, AlertNotifier.ORB)
            .setSmallIcon(R.drawable.ic_notification)
            .setContentTitle(getString(R.string.orb_on))
            .setContentText(getString(R.string.orb_on_text))
            .setContentIntent(MainActivity.openRoute(this, "/settings"))
            .addAction(0, getString(R.string.action_turn_off), turnOff)
            .setPriority(NotificationCompat.PRIORITY_MIN)
            .setOngoing(true)
            .build()
    }

    companion object {
        private const val TAG = "OrbService"
        private const val NOTIFICATION = 1001
        private const val TURN_OFF = "turnOff"

        private var running: OrbService? = null
        private var openScreens = 0

        val isRunning get() = running != null

        /** One of the screens written in Dart is in front. */
        val isAuraOpen get() = openScreens > 0

        /**
         * Android may have ended the button. If the user took away the permission
         * instead, only its notification is left, and that goes too.
         */
        fun check(context: Context) {
            if (!isRunning) {
                restore(context)
            } else if (!Settings.canDrawOverlays(context)) {
                context.stopService(Intent(context, OrbService::class.java))
            }
        }

        /** Shows the button if the user wants it. Returns whether that is allowed. */
        fun restore(context: Context): Boolean {
            // An update may be installed before the first unlock, and until then
            // the settings cannot be read.
            if (!context.getSystemService(UserManager::class.java).isUserUnlocked) return false
            if (!OrbStore(context).isOn || !Settings.canDrawOverlays(context)) return false
            return try {
                ContextCompat.startForegroundService(
                    context, Intent(context, OrbService::class.java),
                )
                true
            } catch (e: RuntimeException) {
                logFailure(TAG, "Not allowed now", e)
                false
            }
        }

        fun onColorChanged() {
            running?.let { it.orb?.setColor(it.store.color) }
        }

        /** AURA has its own microphone button, so this one would be in the way. */
        fun onScreenShown() {
            openScreens++
            running?.updateVisibility()
        }

        fun onScreenHidden() {
            openScreens--
            running?.updateVisibility()
        }
    }
}
