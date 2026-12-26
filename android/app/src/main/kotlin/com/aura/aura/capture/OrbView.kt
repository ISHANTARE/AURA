package com.aura.aura.capture

import android.content.Context
import android.graphics.Color
import android.graphics.drawable.GradientDrawable
import android.view.accessibility.AccessibilityNodeInfo
import android.view.accessibility.AccessibilityNodeInfo.AccessibilityAction
import android.widget.FrameLayout
import android.widget.ImageView
import androidx.core.graphics.ColorUtils
import com.aura.aura.R

/** A round button with a microphone. The space around it is for its shadow. */
class OrbView(context: Context) : FrameLayout(context) {

    private val circle = GradientDrawable().apply { shape = GradientDrawable.OVAL }
    private val button = ImageView(context).apply {
        setImageResource(R.drawable.ic_mic)
        scaleType = ImageView.ScaleType.CENTER
        background = circle
        elevation = resources.getDimension(R.dimen.orb_shadow)
        importantForAccessibility = IMPORTANT_FOR_ACCESSIBILITY_NO
    }

    init {
        contentDescription = context.getString(R.string.orb_label)
        clipToPadding = false
        val space = resources.getDimensionPixelSize(R.dimen.orb_space)
        setPadding(space, space, space, space)
        addView(button, LayoutParams(LayoutParams.MATCH_PARENT, LayoutParams.MATCH_PARENT))
    }

    fun setColor(color: Int) {
        circle.setColor(color)
        val white = ColorUtils.calculateContrast(Color.WHITE, color)
        val black = ColorUtils.calculateContrast(Color.BLACK, color)
        button.setColorFilter(if (white > black) Color.WHITE else Color.BLACK)
    }

    override fun setPressed(pressed: Boolean) {
        super.setPressed(pressed)
        val scale = if (pressed) 0.92f else 1f
        button.animate().scaleX(scale).scaleY(scale).setDuration(100)
    }

    override fun onInitializeAccessibilityNodeInfo(info: AccessibilityNodeInfo) {
        super.onInitializeAccessibilityNodeInfo(info)
        info.className = "android.widget.Button"
        info.addAction(
            AccessibilityAction(
                AccessibilityNodeInfo.ACTION_LONG_CLICK, context.getString(R.string.orb_open_app),
            ),
        )
    }
}
