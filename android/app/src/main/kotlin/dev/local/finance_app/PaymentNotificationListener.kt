package dev.local.finance_app

import android.app.Notification
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification

/**
 * Reads payment notifications from allow-listed UPI and bank apps. Every
 * other app's notification is ignored before its text is read.
 */
class PaymentNotificationListener : NotificationListenerService() {
    override fun onNotificationPosted(sbn: StatusBarNotification?) {
        val posted = sbn ?: return
        if (!CaptureAllowList.allowsPackage(posted.packageName)) return
        if (!PendingCaptureStore.isEnabled(this)) return
        val notification = posted.notification ?: return
        if (notification.flags and Notification.FLAG_GROUP_SUMMARY != 0) return
        if (notification.flags and Notification.FLAG_ONGOING_EVENT != 0) return
        val text = notificationText(notification) ?: return
        val receivedAt = posted.postTime.takeIf { it > 0 } ?: System.currentTimeMillis()
        val key = PendingCaptureStore.append(
            this,
            "notification",
            posted.packageName,
            text,
            receivedAt,
        ) ?: return
        PaymentPrompt.show(this, key, "notification", text, receivedAt)
    }

    private fun notificationText(notification: Notification): String? {
        val extras = notification.extras ?: return null
        val title = extras.getCharSequence(Notification.EXTRA_TITLE)?.toString()?.trim()
        val body = (extras.getCharSequence(Notification.EXTRA_BIG_TEXT)
            ?: extras.getCharSequence(Notification.EXTRA_TEXT))?.toString()?.trim()
        val lines = listOfNotNull(title, body).filter { it.isNotEmpty() }.distinct()
        return lines.joinToString("\n").ifEmpty { null }
    }
}
