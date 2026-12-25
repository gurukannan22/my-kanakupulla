package dev.local.finance_app

import android.app.KeyguardManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat

/** One payment prompt: which message raised it and what it offers. */
internal data class Prompt(
    val key: String,
    val id: Int,
    val paise: Long,
    val receivedAt: Long,
    /** The category of a payee the owner knows, for one tap. */
    val suggested: String?,
    /** Shown without sound or a heads-up, because the card shows instead. */
    val quiet: Boolean = false,
) {
    val title get() = "${PaymentPromptText.rupees(paise)} paid"
}

/**
 * Posts the "Payment prompts" notification for a kept payment message. The
 * text on the lock screen hides the amount. Picking the suggested category
 * keeps the choice for the app to save when it next opens; adding details
 * opens the app. Both need the phone to be unlocked.
 */
internal object PaymentPrompt {
    const val CHANNEL = "payment_prompts"
    const val ACTION_DETAILS = "dev.local.finance_app.CAPTURE_DETAILS"
    const val ACTION_LATER = "dev.local.finance_app.CAPTURE_LATER"
    const val ACTION_CHOOSE = "dev.local.finance_app.CAPTURE_CHOOSE"
    const val ACTION_UNDO = "dev.local.finance_app.CAPTURE_UNDO"
    const val EXTRA_KEY = "capture_key"
    const val EXTRA_NOTIFICATION = "capture_notification"
    const val EXTRA_CATEGORY = "capture_category"

    /** The sample from settings. It is never kept as a payment. */
    const val TEST_KEY = "test"
    private const val EXTRA_PAISE = "capture_paise"
    private const val EXTRA_AT = "capture_at"
    private const val EXTRA_SUGGESTED = "capture_suggested"
    private const val GROUP = "dev.local.finance_app.PAYMENTS"
    private const val SUMMARY_ID = 0x4b31
    private const val TEST_ID = 0x4b32
    private const val PREFS = "kanakupulla.capture.prompt"
    private const val UNDO_MS = 10_000L

    /** Shows a prompt when [text] reads as a payment. Never throws. */
    @Synchronized
    fun show(context: Context, key: String, source: String, sender: String, text: String, receivedAt: Long) {
        try {
            val paise = PaymentPromptText.debitPaise(text) ?: return
            val history = history(context)
            val identity = "$source:$sender"
            val same = PromptRepeat.match(history, paise, receivedAt, source, identity)
            val prompt = same?.copy(senders = same.senders + identity, key = same.key ?: key)
                ?: RecentPrompt(
                    paise, receivedAt, newId(context, history.lastOrNull()?.id ?: TEST_ID),
                    setOf(identity), key = key,
                )
            remember(context, PromptRepeat.remember(history, prompt))
            if (prompt.answered) return
            present(context, prompt.key ?: key, prompt.id, paise, prompt.at, text, fresh = same == null)
        } catch (_: Exception) {
            // A prompt is a convenience; the message stays in the pending file.
        }
    }

    /** A sample that behaves like a real prompt and adds nothing. */
    fun showTest(context: Context) {
        try {
            present(context, TEST_KEY, TEST_ID, 100, System.currentTimeMillis(), "", fresh = true)
        } catch (_: Exception) {
            // Nothing to keep.
        }
    }

    private fun present(
        context: Context,
        key: String,
        id: Int,
        paise: Long,
        receivedAt: Long,
        text: String,
        fresh: Boolean,
    ) {
        val hints = CaptureHints.load(context)
        val prompt = Prompt(key, id, paise, receivedAt, hints.suggest(text))
        // A later message for the same payment must not bring the card back.
        val card = !fresh || PaymentOverlay.show(context, prompt, hints.choices(text))
        post(context, prompt.copy(quiet = card))
    }

    private fun post(context: Context, prompt: Prompt) {
        val body = when {
            prompt.key == TEST_KEY -> "This is a test. Nothing is added."
            prompt.suggested != null -> "${prompt.suggested}? Or add a note and account."
            else -> "Add a category, note and account."
        }
        val builder = builder(context, prompt.title, body)
            .setCategory(NotificationCompat.CATEGORY_REMINDER)
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setWhen(prompt.receivedAt)
            .setShowWhen(true)
            .setGroup(GROUP)
            .setOnlyAlertOnce(true)
            .setSilent(prompt.quiet)
            .setContentIntent(details(context, prompt))
            .setDeleteIntent(action(context, prompt, ACTION_LATER))
        if (prompt.suggested != null) {
            builder.addAction(
                NotificationCompat.Action.Builder(
                    0,
                    prompt.suggested,
                    action(context, prompt, ACTION_CHOOSE, prompt.suggested),
                ).setAuthenticationRequired(true).build(),
            )
        }
        builder
            .addAction(0, "Add details", details(context, prompt))
            .addAction(0, "Later", action(context, prompt, ACTION_LATER))
        notify(context, prompt.id, builder)
        notify(
            context,
            SUMMARY_ID,
            NotificationCompat.Builder(context, CHANNEL)
                .setSmallIcon(R.mipmap.ic_launcher)
                .setContentTitle("Payments to add")
                .setVisibility(NotificationCompat.VISIBILITY_PRIVATE)
                .setGroup(GROUP)
                .setGroupSummary(true)
                .setSilent(prompt.quiet)
                .setAutoCancel(true),
        )
    }

    /** Runs a button on a prompt. */
    fun onAction(context: Context, intent: Intent) {
        val prompt = Prompt(
            key = intent.getStringExtra(EXTRA_KEY) ?: return,
            id = intent.getIntExtra(EXTRA_NOTIFICATION, 0),
            paise = intent.getLongExtra(EXTRA_PAISE, 0),
            receivedAt = intent.getLongExtra(EXTRA_AT, 0),
            suggested = intent.getStringExtra(EXTRA_SUGGESTED),
        )
        when (intent.action) {
            ACTION_LATER -> later(context, prompt)
            ACTION_CHOOSE -> {
                val category = intent.getStringExtra(EXTRA_CATEGORY) ?: return
                if (choose(context, prompt, category)) PaymentOverlay.dismiss(prompt.id)
            }
            ACTION_UNDO -> undo(context, prompt)
        }
    }

    /** Keeps the payment for the list and hides the prompt. */
    fun later(context: Context, prompt: Prompt) {
        PaymentOverlay.dismiss(prompt.id)
        cancel(context, prompt.id)
    }

    /**
     * Keeps [category] for the app to save with. Returns false on a locked
     * phone, where nobody may record a payment.
     */
    @Synchronized
    fun choose(context: Context, prompt: Prompt, category: String): Boolean {
        if (isLocked(context)) return false
        if (prompt.key != TEST_KEY) PendingCaptureStore.choose(context, prompt.key, category)
        answered(context, prompt.id)
        try {
            notify(
                context,
                prompt.id,
                builder(context, chosenTitle(prompt, category), chosenBody(prompt))
                    .setSilent(true)
                    .setTimeoutAfter(UNDO_MS)
                    .setContentIntent(details(context, prompt))
                    .addAction(0, "Undo", action(context, prompt, ACTION_UNDO)),
            )
            tidySummary(context, prompt.id)
        } catch (_: Exception) {
            // The choice is kept even when it cannot be shown.
        }
        return true
    }

    @Synchronized
    fun undo(context: Context, prompt: Prompt) {
        PendingCaptureStore.choose(context, prompt.key, null)
        answered(context, prompt.id, false)
        try {
            post(context, prompt.copy(quiet = true))
        } catch (_: Exception) {
            // The payment still waits in the app.
        }
    }

    fun chosenTitle(prompt: Prompt, category: String) =
        "${PaymentPromptText.rupees(prompt.paise)} · $category"

    fun chosenBody(prompt: Prompt) =
        if (prompt.key == TEST_KEY) "This is a test. Nothing is added."
        else "Saves when you next open Kanakupulla."

    fun openDetails(context: Context, prompt: Prompt) {
        context.startActivity(
            detailsIntent(context, prompt).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
        )
    }

    @Synchronized
    fun cancel(context: Context, id: Int) {
        answered(context, id)
        NotificationManagerCompat.from(context).cancel(id)
        tidySummary(context, id)
    }

    /** The app has the payments now, so their prompts have done their work. */
    @Synchronized
    fun cancelAll(context: Context) {
        PaymentOverlay.dismiss()
        val manager = context.getSystemService(NotificationManager::class.java) ?: return
        manager.activeNotifications
            .filter { it.notification.channelId == CHANNEL && it.id != TEST_ID }
            .forEach { manager.cancel(it.id) }
        remember(context, history(context).map { it.copy(answered = true) })
    }

    fun isLocked(context: Context): Boolean =
        context.getSystemService(KeyguardManager::class.java)?.isKeyguardLocked == true

    private fun builder(context: Context, title: String, body: String): NotificationCompat.Builder {
        val hidden = NotificationCompat.Builder(context, CHANNEL)
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle("Payment detected")
            .setContentText("Unlock to add details.")
            .build()
        return NotificationCompat.Builder(context, CHANNEL)
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle(title)
            .setContentText(body)
            .setVisibility(NotificationCompat.VISIBILITY_PRIVATE)
            .setPublicVersion(hidden)
            .setAutoCancel(true)
    }

    private fun notify(context: Context, id: Int, builder: NotificationCompat.Builder) {
        val manager = NotificationManagerCompat.from(context)
        if (!manager.areNotificationsEnabled()) return
        ensureChannel(context)
        try {
            manager.notify(id, builder.build())
        } catch (_: SecurityException) {
            // Notification permission was withdrawn; the inbox still has it.
        }
    }

    /** Hides the group's heading once [gone] was the last prompt under it. */
    private fun tidySummary(context: Context, gone: Int) {
        val manager = context.getSystemService(NotificationManager::class.java) ?: return
        val left = manager.activeNotifications.any {
            it.notification.group == GROUP && it.id != gone && it.id != SUMMARY_ID
        }
        if (!left) manager.cancel(SUMMARY_ID)
    }

    private fun newId(context: Context, previousId: Int): Int {
        val manager = context.getSystemService(NotificationManager::class.java)
        val active = manager?.activeNotifications?.map { it.id }?.toSet().orEmpty()
        var id = (previousId + 1) and Int.MAX_VALUE
        while (id == 0 || id == SUMMARY_ID || id == TEST_ID || id in active) {
            id = (id + 1) and Int.MAX_VALUE
        }
        return id
    }

    private fun prefs(context: Context) =
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    private fun history(context: Context): List<RecentPrompt> {
        val saved = prefs(context)
        return PromptRepeat.decode(saved.getString("history", null), saved.all)
    }

    private fun remember(context: Context, history: List<RecentPrompt>) {
        prefs(context).edit().putString("history", PromptRepeat.encode(history)).apply()
    }

    private fun answered(context: Context, id: Int, value: Boolean = true) {
        val history = history(context)
        if (history.any { it.id == id }) {
            remember(context, PromptRepeat.answer(history, id, value))
        }
    }

    private fun detailsIntent(context: Context, prompt: Prompt) =
        Intent(context, MainActivity::class.java)
            .setAction(ACTION_DETAILS)
            .putExtra(EXTRA_KEY, prompt.key)
            .putExtra(EXTRA_NOTIFICATION, prompt.id)
            .addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)

    private fun details(context: Context, prompt: Prompt): PendingIntent =
        PendingIntent.getActivity(
            context,
            prompt.id,
            detailsIntent(context, prompt),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

    private fun action(
        context: Context,
        prompt: Prompt,
        action: String,
        category: String? = null,
    ): PendingIntent = PendingIntent.getBroadcast(
        context,
        prompt.id,
        Intent(context, PaymentPromptActionReceiver::class.java)
            .setAction(action)
            .putExtra(EXTRA_KEY, prompt.key)
            .putExtra(EXTRA_NOTIFICATION, prompt.id)
            .putExtra(EXTRA_PAISE, prompt.paise)
            .putExtra(EXTRA_AT, prompt.receivedAt)
            .putExtra(EXTRA_SUGGESTED, prompt.suggested)
            .putExtra(EXTRA_CATEGORY, category),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
    )

    private fun ensureChannel(context: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val manager = context.getSystemService(NotificationManager::class.java) ?: return
        if (manager.getNotificationChannel(CHANNEL) != null) return
        manager.createNotificationChannel(
            NotificationChannel(CHANNEL, "Payment prompts", NotificationManager.IMPORTANCE_HIGH).apply {
                description = "Asks for a category after a payment."
                lockscreenVisibility = android.app.Notification.VISIBILITY_PRIVATE
            },
        )
    }
}
