package dev.local.finance_app

import android.annotation.SuppressLint
import android.content.Context
import android.content.res.ColorStateList
import android.content.res.Configuration
import android.graphics.Color
import android.graphics.PixelFormat
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.graphics.drawable.RippleDrawable
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.provider.Settings
import android.view.Gravity
import android.view.MotionEvent
import android.view.View
import android.view.WindowManager
import android.widget.FrameLayout
import android.widget.HorizontalScrollView
import android.widget.LinearLayout
import android.widget.TextView

/**
 * The optional card over the payment app: the amount, up to three categories,
 * Add details and Later. It is off until the owner turns it on and allows
 * "Display over other apps", and it never takes the keyboard. The payment and
 * its notification stay when the card hides by itself.
 */
internal object PaymentOverlay {
    private const val HIDE_MS = 30_000L
    private const val CHOSEN_MS = 5_000L

    private val main = Handler(Looper.getMainLooper())
    private var card: View? = null
    private var shownId = 0
    private val hide = Runnable { remove() }

    fun isAllowed(context: Context): Boolean = Settings.canDrawOverlays(context)

    /** Returns whether the card shows, or will as soon as this call ends. */
    fun show(context: Context, prompt: Prompt, choices: List<String>): Boolean {
        val app = context.applicationContext
        if (!PendingCaptureStore.isOverAppsEnabled(app) || !isAllowed(app)) return false
        if (PaymentPrompt.isLocked(app)) return false
        if (app.getSystemService(PowerManager::class.java)?.isInteractive != true) return false
        onMain { add(app, prompt, choices) }
        return true
    }

    /** Hides the card, or only the one for prompt [id]. */
    fun dismiss(id: Int? = null) = onMain { if (id == null || id == shownId) remove() }

    private fun onMain(run: () -> Unit) {
        if (Looper.myLooper() == Looper.getMainLooper()) run() else main.post(run)
    }

    private fun add(app: Context, prompt: Prompt, choices: List<String>) {
        remove()
        val view = Card(app).apply { ask(prompt, choices) }
        try {
            app.getSystemService(WindowManager::class.java)?.addView(view, layout()) ?: return
            card = view
            shownId = prompt.id
            restartTimer(HIDE_MS)
        } catch (_: Exception) {
            // Android refused the window; the notification still shows.
        }
    }

    private fun remove() {
        main.removeCallbacks(hide)
        val view = card ?: return
        card = null
        shownId = 0
        try {
            view.context.getSystemService(WindowManager::class.java)?.removeView(view)
        } catch (_: Exception) {
            // Already gone.
        }
    }

    private fun restartTimer(delay: Long) {
        main.removeCallbacks(hide)
        main.postDelayed(hide, delay)
    }

    private fun layout() = WindowManager.LayoutParams(
        WindowManager.LayoutParams.MATCH_PARENT,
        WindowManager.LayoutParams.WRAP_CONTENT,
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
        } else {
            @Suppress("DEPRECATION")
            WindowManager.LayoutParams.TYPE_PHONE
        },
        WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
            WindowManager.LayoutParams.FLAG_NOT_TOUCH_MODAL,
        PixelFormat.TRANSLUCENT,
    ).apply {
        gravity = Gravity.BOTTOM
        title = "Kanakupulla payment"
    }

    /** Colours follow the app's theme tokens in `lib/ui/theme.dart`. */
    private class Card(context: Context) : FrameLayout(context) {
        private val night = resources.configuration.uiMode and
            Configuration.UI_MODE_NIGHT_MASK == Configuration.UI_MODE_NIGHT_YES
        private val surface = if (night) 0xff18202a.toInt() else Color.WHITE
        private val ink = if (night) 0xffeef2f7.toInt() else 0xff17202b.toInt()
        private val muted = if (night) 0xffa3afbd.toInt() else 0xff5a6675.toInt()
        private val soft = if (night) 0xff2a3440.toInt() else 0xffeff3f8.toInt()
        private val edge = if (night) 0xff2a3440.toInt() else 0xffe3e8ee.toInt()
        private val tint = 0xff5767b8.toInt()
        private val column = LinearLayout(context).apply {
            orientation = LinearLayout.VERTICAL
            background = shape(surface, 28f).apply { setStroke(dp(1f), edge) }
            elevation = dp(8f).toFloat()
            setPadding(dp(20f), dp(16f), dp(12f), dp(8f))
        }

        init {
            setPadding(dp(12f), dp(12f), dp(12f), dp(12f))
            clipToPadding = false
            addView(column, LayoutParams(LayoutParams.MATCH_PARENT, LayoutParams.WRAP_CONTENT))
        }

        @SuppressLint("ClickableViewAccessibility")
        override fun dispatchTouchEvent(event: MotionEvent): Boolean {
            restartTimer(HIDE_MS)
            return super.dispatchTouchEvent(event)
        }

        fun ask(prompt: Prompt, choices: List<String>) {
            column.removeAllViews()
            text(prompt.title, 20f, ink, bold = true)
            text(
                when {
                    prompt.key == PaymentPrompt.TEST_KEY -> "This is a test. Nothing is added."
                    choices.isEmpty() -> "Add a category in Kanakupulla."
                    else -> "What was it for?"
                },
                14f,
                muted,
            )
            if (choices.isNotEmpty()) {
                val row = row()
                for (category in choices) {
                    val best = category == prompt.suggested
                    row.addView(
                        button(category, if (best) tint else soft, if (best) Color.WHITE else ink) {
                            if (PaymentPrompt.choose(context, prompt, category)) chosen(prompt, category)
                        }.apply {
                            contentDescription =
                                if (best) "Category $category, suggested" else "Category $category"
                        },
                    )
                }
                column.addView(scroller(row))
            }
            val actions = row()
            actions.addView(
                button("Add details", if (choices.isEmpty()) tint else surface, if (choices.isEmpty()) Color.WHITE else ink) {
                    remove()
                    PaymentPrompt.openDetails(context, prompt)
                },
            )
            actions.addView(button("Later", surface, muted) { PaymentPrompt.later(context, prompt) })
            column.addView(scroller(actions))
        }

        /** Shows the answer for a moment, with Undo. */
        private fun chosen(prompt: Prompt, category: String) {
            column.removeAllViews()
            text(PaymentPrompt.chosenTitle(prompt, category), 18f, ink, bold = true)
            text(PaymentPrompt.chosenBody(prompt), 14f, muted)
            column.addView(
                button("Undo", surface, ink) {
                    remove()
                    PaymentPrompt.undo(context, prompt)
                },
                LinearLayout.LayoutParams(
                    LinearLayout.LayoutParams.WRAP_CONTENT,
                    LinearLayout.LayoutParams.WRAP_CONTENT,
                ),
            )
            announceForAccessibility(PaymentPrompt.chosenTitle(prompt, category))
            restartTimer(CHOSEN_MS)
        }

        private fun text(value: String, size: Float, color: Int, bold: Boolean = false) {
            column.addView(
                TextView(context).apply {
                    text = value
                    textSize = size
                    setTextColor(color)
                    if (bold) typeface = Typeface.DEFAULT_BOLD
                },
            )
        }

        private fun row() = LinearLayout(context).apply { orientation = LinearLayout.HORIZONTAL }

        /** Buttons stay on one line and scroll when large text needs more room. */
        private fun scroller(child: View) = HorizontalScrollView(context).apply {
            isHorizontalScrollBarEnabled = false
            addView(child)
            layoutParams = LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT,
            ).apply { topMargin = dp(8f) }
        }

        private fun button(label: String, fill: Int, color: Int, tap: () -> Unit) =
            TextView(context).apply {
                text = label
                textSize = 15f
                typeface = Typeface.DEFAULT_BOLD
                gravity = Gravity.CENTER
                setTextColor(color)
                minimumHeight = dp(48f)
                minimumWidth = dp(48f)
                setPadding(dp(16f), dp(8f), dp(16f), dp(8f))
                background = RippleDrawable(
                    ColorStateList.valueOf(color and 0x33ffffff),
                    shape(fill, 24f),
                    null,
                )
                isClickable = true
                isFocusable = true
                accessibilityDelegate = asButton
                setOnClickListener { tap() }
                layoutParams = LinearLayout.LayoutParams(
                    LinearLayout.LayoutParams.WRAP_CONTENT,
                    LinearLayout.LayoutParams.WRAP_CONTENT,
                ).apply { marginEnd = dp(8f) }
            }

        private fun shape(fill: Int, radius: Float) = GradientDrawable().apply {
            setColor(fill)
            cornerRadius = dp(radius).toFloat()
        }

        private fun dp(value: Float) = (value * resources.displayMetrics.density + .5f).toInt()

        private companion object {
            val asButton = object : View.AccessibilityDelegate() {
                override fun onInitializeAccessibilityNodeInfo(
                    host: View,
                    info: android.view.accessibility.AccessibilityNodeInfo,
                ) {
                    super.onInitializeAccessibilityNodeInfo(host, info)
                    info.className = "android.widget.Button"
                }
            }
        }
    }
}
