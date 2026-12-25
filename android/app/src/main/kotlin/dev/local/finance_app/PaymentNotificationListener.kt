package dev.local.finance_app

import android.app.Notification
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification

/**
 * Reads payment notifications from allow-listed UPI and bank apps, and, when
 * the owner turns it on, bank payment mail shown by a mail app. Every other
 * app's notification is ignored before its text is read; for mail, only the
 * sender's name is checked before the rest is dropped.
 */
class PaymentNotificationListener : NotificationListenerService() {
    override fun onNotificationPosted(sbn: StatusBarNotification?) {
        val posted = sbn ?: return
        val mail = CaptureAllowList.allowsMailApp(posted.packageName)
        if (!mail && !CaptureAllowList.allowsPackage(posted.packageName)) return
        if (!PendingCaptureStore.isEnabled(this)) return
        if (mail && !PendingCaptureStore.isMailEnabled(this)) return
        val notification = posted.notification ?: return
        if (notification.flags and Notification.FLAG_GROUP_SUMMARY != 0) return
        if (notification.flags and Notification.FLAG_ONGOING_EVENT != 0) return
        if (mail && !CaptureAllowList.allowsMailSender(
                notification.extras?.getCharSequence(Notification.EXTRA_TITLE)?.toString(),
            )
        ) return
        var text = notificationText(notification) ?: return
        val postedAt = posted.postTime.takeIf { it > 0 } ?: System.currentTimeMillis()
        var receivedAt = postedAt
        if (mail) {
            // A bank also mails offers and statements; keep only money.
            text = PaymentPromptText.withoutAdvice(text)
            if (!PaymentPromptText.isMoneyMail(text)) return
            receivedAt = MailRepeat.mailTime(notification.`when`, postedAt)
        }
        val source = if (mail) "mail" else "notification"
        val appended = PendingCaptureStore.append(
            this,
            source,
            posted.packageName,
            text,
            receivedAt,
            notificationKey = posted.key,
            sourceAt = posted.postTime,
        ) ?: return
        if (!appended.possibleDuplicate) {
            val sender = if (mail) text.substringBefore('\n') else posted.packageName
            PaymentPrompt.show(this, appended.key, source, sender, text, receivedAt)
        }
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
