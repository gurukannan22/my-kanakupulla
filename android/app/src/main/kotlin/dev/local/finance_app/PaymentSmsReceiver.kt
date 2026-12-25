package dev.local.finance_app

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.provider.Telephony

/**
 * Keeps incoming SMS from allow-listed bank senders for the payment prompt.
 * Anything else is dropped here, in memory.
 */
class PaymentSmsReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != Telephony.Sms.Intents.SMS_RECEIVED_ACTION) return
        if (!PendingCaptureStore.isEnabled(context)) return
        val parts = try {
            Telephony.Sms.Intents.getMessagesFromIntent(intent)
        } catch (_: Exception) {
            return
        } ?: return
        // A long SMS arrives in parts; join them per sender.
        parts.filterNotNull()
            .groupBy { it.originatingAddress ?: it.displayOriginatingAddress }
            .forEach { (sender, messages) ->
                if (!CaptureAllowList.allowsSms(sender)) return@forEach
                val text = messages.joinToString("") { it.messageBody ?: "" }
                val messageAt = messages.minOf { it.timestampMillis }.takeIf { it > 0 }
                val receivedAt = messageAt ?: System.currentTimeMillis()
                val appended = PendingCaptureStore.append(
                    context, "sms", sender!!, text, receivedAt, sourceAt = messageAt,
                ) ?: return@forEach
                PaymentPrompt.show(
                    context, appended.key, "sms", CaptureAllowList.normaliseSmsSender(sender), text, receivedAt,
                )
            }
    }
}
