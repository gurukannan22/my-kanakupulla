package dev.local.finance_app

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/** "Later" on a payment prompt: hides it and keeps the payment for the inbox. */
class PaymentPromptActionReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != PaymentPrompt.ACTION_LATER) return
        val id = intent.getIntExtra(PaymentPrompt.EXTRA_NOTIFICATION, 0)
        if (id != 0) PaymentPrompt.cancel(context, id)
    }
}
