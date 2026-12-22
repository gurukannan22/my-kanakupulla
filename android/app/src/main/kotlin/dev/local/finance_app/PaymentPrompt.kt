package dev.local.finance_app

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat

/**
 * Posts the "Payment prompts" notification for a kept payment message. The
 * text on the lock screen hides the amount; adding details opens the app,
 * which Android only does after the phone is unlocked.
 */
internal object PaymentPrompt {
    const val CHANNEL = "payment_prompts"
    const val ACTION_DETAILS = "dev.local.finance_app.CAPTURE_DETAILS"
    const val ACTION_LATER = "dev.local.finance_app.CAPTURE_LATER"
    const val EXTRA_KEY = "capture_key"
    const val EXTRA_NOTIFICATION = "capture_notification"
    private const val GROUP = "dev.local.finance_app.PAYMENTS"
    private const val SUMMARY_ID = 0x4b31
    private const val PREFS = "kanakupulla.capture.prompt"
    private const val SAME_PAYMENT_MS = 5 * 60 * 1000L
    private const val SAME_MAIL_MS = 30 * 60 * 1000L

    /** Shows a prompt when [text] reads as a payment. Never throws. */
    fun show(context: Context, key: String, source: String, text: String, receivedAt: Long) {
        try {
            val paise = PaymentPromptText.debitPaise(text) ?: return
            val manager = NotificationManagerCompat.from(context)
            if (!manager.areNotificationsEnabled()) return
            ensureChannel(context)
            val id = notificationId(context, key, paise, receivedAt, source)
            val title = "${PaymentPromptText.rupees(paise)} paid"
            val body = if (source == "sms") "Add a category and note." else "Add a category, note and account."
            val hidden = NotificationCompat.Builder(context, CHANNEL)
                .setSmallIcon(R.mipmap.ic_launcher)
                .setContentTitle("Payment detected")
                .setContentText("Unlock to add details.")
                .build()
            val prompt = NotificationCompat.Builder(context, CHANNEL)
                .setSmallIcon(R.mipmap.ic_launcher)
                .setContentTitle(title)
                .setContentText(body)
                .setCategory(NotificationCompat.CATEGORY_REMINDER)
                .setPriority(NotificationCompat.PRIORITY_HIGH)
                .setVisibility(NotificationCompat.VISIBILITY_PRIVATE)
                .setPublicVersion(hidden)
                .setWhen(receivedAt)
                .setShowWhen(true)
                .setGroup(GROUP)
                .setAutoCancel(true)
                .setOnlyAlertOnce(true)
                .setContentIntent(details(context, key, id))
                .addAction(0, "Add details", details(context, key, id))
                .addAction(0, "Later", later(context, id))
                .build()
            manager.notify(id, prompt)
            manager.notify(
                SUMMARY_ID,
                NotificationCompat.Builder(context, CHANNEL)
                    .setSmallIcon(R.mipmap.ic_launcher)
                    .setContentTitle("Payments to add")
                    .setVisibility(NotificationCompat.VISIBILITY_PRIVATE)
                    .setGroup(GROUP)
                    .setGroupSummary(true)
                    .setAutoCancel(true)
                    .build(),
            )
        } catch (_: SecurityException) {
            // Notification permission was withdrawn; the inbox still has it.
        } catch (_: Exception) {
            // A prompt is a convenience; the message stays in the pending file.
        }
    }

    fun cancel(context: Context, id: Int) {
        NotificationManagerCompat.from(context).cancel(id)
    }

    /**
     * The bank SMS and the app notification for one payment share a prompt:
     * the same amount within five minutes replaces the earlier one. Bank mail
     * arrives later, so it gets thirty.
     */
    private fun notificationId(context: Context, key: String, paise: Long, at: Long, source: String): Int {
        val window = if (source == "mail") SAME_MAIL_MS else SAME_PAYMENT_MS
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val lastPaise = prefs.getLong("paise", -1)
        val lastAt = prefs.getLong("at", 0)
        val lastId = prefs.getInt("id", 0)
        val id = if (lastPaise == paise && kotlin.math.abs(at - lastAt) <= window && lastId != 0) {
            lastId
        } else {
            (key.hashCode() and 0x7fffffff).let { if (it == SUMMARY_ID || it == 0) it + 1 else it }
        }
        prefs.edit().putLong("paise", paise).putLong("at", at).putInt("id", id).apply()
        return id
    }

    private fun details(context: Context, key: String, id: Int): PendingIntent {
        val intent = Intent(context, MainActivity::class.java)
            .setAction(ACTION_DETAILS)
            .putExtra(EXTRA_KEY, key)
            .putExtra(EXTRA_NOTIFICATION, id)
            .addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
        return PendingIntent.getActivity(
            context,
            id,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    private fun later(context: Context, id: Int): PendingIntent {
        val intent = Intent(context, PaymentPromptActionReceiver::class.java)
            .setAction(ACTION_LATER)
            .putExtra(EXTRA_NOTIFICATION, id)
        return PendingIntent.getBroadcast(
            context,
            id,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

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
